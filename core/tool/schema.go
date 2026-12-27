package tool

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"sort"
	"unicode/utf8"
)

const (
	MaxArgBytes = 64 << 10
	maxDepth    = 16
)

var ErrSchema = errors.New("tool: schema not supported")

// Schema is the part of JSON Schema that tool inputs may use. Anything outside
// it is refused when the tool is registered, so a rule is never silently skipped.
type Schema struct {
	typ        string
	properties map[string]*Schema
	required   []string
	closed     bool
	items      *Schema
	enum       []string
	minLength  *int
	maxLength  *int
	minimum    *float64
	maximum    *float64
}

var annotations = map[string]bool{"description": true, "title": true, "default": true, "examples": true, "$schema": true}

func Compile(raw json.RawMessage) (*Schema, error) {
	s, err := compile(raw, 0)
	if err != nil {
		return nil, err
	}
	if s.typ != "object" {
		return nil, fmt.Errorf("%w: input must be an object", ErrSchema)
	}
	return s, nil
}

func compile(raw json.RawMessage, depth int) (*Schema, error) {
	if depth > maxDepth {
		return nil, fmt.Errorf("%w: nested too deep", ErrSchema)
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		return nil, fmt.Errorf("%w: not a JSON object", ErrSchema)
	}
	s := &Schema{}
	for key, val := range fields {
		var err error
		switch key {
		case "type":
			err = json.Unmarshal(val, &s.typ)
		case "properties":
			var props map[string]json.RawMessage
			if err = json.Unmarshal(val, &props); err == nil {
				s.properties = make(map[string]*Schema, len(props))
				for name, p := range props {
					if s.properties[name], err = compile(p, depth+1); err != nil {
						return nil, err
					}
				}
			}
		case "required":
			err = json.Unmarshal(val, &s.required)
		case "additionalProperties":
			var open bool
			if err = json.Unmarshal(val, &open); err == nil {
				s.closed = !open
			}
		case "items":
			s.items, err = compile(val, depth+1)
		case "enum":
			err = json.Unmarshal(val, &s.enum)
		case "minLength":
			err = json.Unmarshal(val, &s.minLength)
		case "maxLength":
			err = json.Unmarshal(val, &s.maxLength)
		case "minimum":
			err = json.Unmarshal(val, &s.minimum)
		case "maximum":
			err = json.Unmarshal(val, &s.maximum)
		default:
			if !annotations[key] {
				return nil, fmt.Errorf("%w: keyword %q", ErrSchema, key)
			}
		}
		if err != nil {
			if errors.Is(err, ErrSchema) {
				return nil, err
			}
			return nil, fmt.Errorf("%w: bad value for %q", ErrSchema, key)
		}
	}
	switch s.typ {
	case "object", "array", "string", "number", "integer", "boolean":
	default:
		return nil, fmt.Errorf("%w: type %q", ErrSchema, s.typ)
	}
	for _, name := range s.required {
		if _, ok := s.properties[name]; !ok {
			return nil, fmt.Errorf("%w: required %q is not a property", ErrSchema, name)
		}
	}
	sort.Strings(s.required)
	return s, nil
}

// InputError describes what is wrong with a model's arguments. Its text is
// safe to show the model so it can try again.
type InputError struct{ Path, Problem string }

func (e *InputError) Error() string {
	if e.Path == "" {
		return e.Problem
	}
	return e.Path + ": " + e.Problem
}

func (s *Schema) Validate(args json.RawMessage) error {
	if len(args) > MaxArgBytes {
		return &InputError{Problem: "arguments are too large"}
	}
	dec := json.NewDecoder(bytes.NewReader(args))
	dec.UseNumber()
	var v any
	if err := dec.Decode(&v); err != nil {
		return &InputError{Problem: "arguments are not valid JSON"}
	}
	if _, err := dec.Token(); err != io.EOF {
		return &InputError{Problem: "arguments have extra text after the JSON"}
	}
	return s.check(v, "")
}

func (s *Schema) check(v any, path string) error {
	bad := func(problem string) error { return &InputError{Path: path, Problem: problem} }
	switch s.typ {
	case "object":
		obj, ok := v.(map[string]any)
		if !ok {
			return bad("must be an object")
		}
		for _, name := range s.required {
			if _, ok := obj[name]; !ok {
				return &InputError{Path: join(path, name), Problem: "is required"}
			}
		}
		names := make([]string, 0, len(obj))
		for name := range obj {
			names = append(names, name)
		}
		sort.Strings(names)
		for _, name := range names {
			prop, ok := s.properties[name]
			if !ok {
				if s.closed {
					return &InputError{Path: join(path, name), Problem: "is not an allowed field"}
				}
				continue
			}
			if err := prop.check(obj[name], join(path, name)); err != nil {
				return err
			}
		}
	case "array":
		arr, ok := v.([]any)
		if !ok {
			return bad("must be a list")
		}
		if s.items != nil {
			for i, item := range arr {
				if err := s.items.check(item, fmt.Sprintf("%s[%d]", path, i)); err != nil {
					return err
				}
			}
		}
	case "string":
		str, ok := v.(string)
		if !ok {
			return bad("must be text")
		}
		n := utf8.RuneCountInString(str)
		if s.minLength != nil && n < *s.minLength {
			return bad("is too short")
		}
		if s.maxLength != nil && n > *s.maxLength {
			return bad("is too long")
		}
		if s.enum != nil {
			for _, allowed := range s.enum {
				if str == allowed {
					return nil
				}
			}
			return bad("is not one of the allowed values")
		}
	case "number", "integer":
		num, ok := v.(json.Number)
		if !ok {
			return bad("must be a number")
		}
		if s.typ == "integer" {
			if _, err := num.Int64(); err != nil {
				return bad("must be a whole number")
			}
		}
		f, err := num.Float64()
		if err != nil {
			return bad("must be a number")
		}
		if s.minimum != nil && f < *s.minimum {
			return bad("is too small")
		}
		if s.maximum != nil && f > *s.maximum {
			return bad("is too large")
		}
	case "boolean":
		if _, ok := v.(bool); !ok {
			return bad("must be true or false")
		}
	}
	return nil
}

func join(path, name string) string {
	if path == "" {
		return name
	}
	return path + "." + name
}
