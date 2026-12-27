// Package tool defines the contract every action must have before the model can ask for it.
package tool

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"sort"
	"sync"
	"time"
)

type Access int

const (
	Read Access = iota
	Write
)

func (a Access) String() string {
	if a == Write {
		return "write"
	}
	return "read"
}

type Spec struct {
	Name        string
	Description string
	InputSchema json.RawMessage
	Access      Access
	// Sensitive tools ask the person every time, whatever has been granted.
	Sensitive bool
	// External tools return text from outside the device (web, files, MCP servers).
	External bool
	Timeout  time.Duration
}

type Result struct{ Content string }

type Handler func(ctx context.Context, args json.RawMessage) (Result, error)

type Tool struct {
	Spec
	Handler Handler
	schema  *Schema
}

func (t *Tool) Validate(args json.RawMessage) error { return t.schema.Validate(args) }

var (
	ErrDuplicate = errors.New("tool: name already registered")
	ErrBadSpec   = errors.New("tool: bad spec")
	nameRule     = regexp.MustCompile(`^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$`)
)

type Registry struct {
	mu    sync.RWMutex
	tools map[string]*Tool
}

func NewRegistry() *Registry { return &Registry{tools: map[string]*Tool{}} }

func (r *Registry) Register(spec Spec, h Handler) error {
	if !nameRule.MatchString(spec.Name) || len(spec.Name) > 64 {
		return fmt.Errorf("%w: name %q", ErrBadSpec, spec.Name)
	}
	if h == nil || spec.Description == "" {
		return fmt.Errorf("%w: %s needs a handler and a description", ErrBadSpec, spec.Name)
	}
	if spec.Access != Read && spec.Access != Write {
		return fmt.Errorf("%w: %s has an unknown access", ErrBadSpec, spec.Name)
	}
	schema, err := Compile(spec.InputSchema)
	if err != nil {
		return fmt.Errorf("%s: %w", spec.Name, err)
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, ok := r.tools[spec.Name]; ok {
		return fmt.Errorf("%w: %s", ErrDuplicate, spec.Name)
	}
	r.tools[spec.Name] = &Tool{Spec: spec, Handler: h, schema: schema}
	return nil
}

// Unregister removes every tool whose name is prefix or starts with prefix and a dot.
func (r *Registry) Unregister(prefix string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	for name := range r.tools {
		if Under(name, prefix) {
			delete(r.tools, name)
		}
	}
}

func (r *Registry) Get(name string) (*Tool, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	t, ok := r.tools[name]
	return t, ok
}

func (r *Registry) List() []Spec {
	r.mu.RLock()
	defer r.mu.RUnlock()
	specs := make([]Spec, 0, len(r.tools))
	for _, t := range r.tools {
		specs = append(specs, t.Spec)
	}
	sort.Slice(specs, func(i, j int) bool { return specs[i].Name < specs[j].Name })
	return specs
}

// Under reports whether name is prefix itself or sits below it ("github" covers "github.list_prs").
func Under(name, prefix string) bool {
	return name == prefix || (len(name) > len(prefix) && name[:len(prefix)] == prefix && name[len(prefix)] == '.')
}
