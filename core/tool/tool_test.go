package tool

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"testing"
)

const noteSchema = `{"type":"object","additionalProperties":false,"required":["title"],"properties":{
	"title":{"type":"string","minLength":1,"maxLength":10},
	"count":{"type":"integer","minimum":1,"maximum":5},
	"kind":{"type":"string","enum":["a","b"]},
	"tags":{"type":"array","items":{"type":"string"}},
	"done":{"type":"boolean"}}}`

func TestValidate(t *testing.T) {
	s, err := Compile(json.RawMessage(noteSchema))
	if err != nil {
		t.Fatal(err)
	}
	cases := []struct {
		args string
		ok   bool
	}{
		{`{"title":"hi"}`, true},
		{`{"title":"hi","count":3,"kind":"a","tags":["x"],"done":true}`, true},
		{`{}`, false},
		{`{"title":""}`, false},
		{`{"title":"this is far too long"}`, false},
		{`{"title":"hi","extra":1}`, false},
		{`{"title":5}`, false},
		{`{"title":"hi","count":1.5}`, false},
		{`{"title":"hi","count":9}`, false},
		{`{"title":"hi","kind":"c"}`, false},
		{`{"title":"hi","tags":[1]}`, false},
		{`{"title":"hi","done":"yes"}`, false},
		{`{"title":"hi"} {"title":"again"}`, false},
		{`[]`, false},
		{`not json`, false},
		{`{"title":"` + strings.Repeat("x", MaxArgBytes) + `"}`, false},
	}
	for _, c := range cases {
		err := s.Validate(json.RawMessage(c.args))
		if (err == nil) != c.ok {
			t.Errorf("%.40s: ok=%v, got %v", c.args, c.ok, err)
		}
		var ie *InputError
		if err != nil && !errors.As(err, &ie) {
			t.Errorf("%.40s: want InputError, got %T", c.args, err)
		}
	}
}

func TestCompileRefusesWhatItCannotCheck(t *testing.T) {
	for _, raw := range []string{
		`{"type":"object","properties":{"a":{"type":"string","pattern":"^x"}}}`,
		`{"type":"object","anyOf":[]}`,
		`{"type":"object","properties":{"a":{"$ref":"#/x"}}}`,
		`{"type":"string"}`,
		`{"type":"object","required":["missing"]}`,
		`{"type":"thing"}`,
		`nope`,
	} {
		if _, err := Compile(json.RawMessage(raw)); !errors.Is(err, ErrSchema) {
			t.Errorf("%s: want ErrSchema, got %v", raw, err)
		}
	}
}

func TestRegistry(t *testing.T) {
	r := NewRegistry()
	h := func(context.Context, json.RawMessage) (Result, error) { return Result{}, nil }
	obj := json.RawMessage(`{"type":"object"}`)
	good := Spec{Name: "github.list_prs", Description: "List pull requests", InputSchema: obj}

	if err := r.Register(good, h); err != nil {
		t.Fatal(err)
	}
	if err := r.Register(good, h); !errors.Is(err, ErrDuplicate) {
		t.Errorf("duplicate: got %v", err)
	}
	for _, bad := range []Spec{
		{Name: "Bad Name", Description: "x", InputSchema: obj},
		{Name: "rm -rf", Description: "x", InputSchema: obj},
		{Name: "no_description", InputSchema: obj},
		{Name: "odd_access", Description: "x", InputSchema: obj, Access: 7},
	} {
		if err := r.Register(bad, h); !errors.Is(err, ErrBadSpec) {
			t.Errorf("%q: want ErrBadSpec, got %v", bad.Name, err)
		}
	}
	if err := r.Register(Spec{Name: "nil_handler", Description: "x", InputSchema: obj}, nil); !errors.Is(err, ErrBadSpec) {
		t.Errorf("nil handler: got %v", err)
	}

	r.Register(Spec{Name: "github.merge", Description: "Merge", InputSchema: obj, Access: Write}, h)
	r.Register(Spec{Name: "githubby.thing", Description: "Other", InputSchema: obj}, h)
	r.Unregister("github")
	if got := r.List(); len(got) != 1 || got[0].Name != "githubby.thing" {
		t.Errorf("after unregister: %+v", got)
	}
}
