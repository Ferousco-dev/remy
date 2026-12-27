package llm

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync"
)

var (
	ErrNoModel         = errors.New("llm: no model is set")
	ErrUnknownProvider = errors.New("llm: provider is not connected")
	ErrUnknownModel    = errors.New("llm: provider does not have this model")
)

// Ref names a model as "provider/model".
type Ref string

func (r Ref) Split() (provider, model string, ok bool) {
	provider, model, ok = strings.Cut(string(r), "/")
	return provider, model, ok && provider != "" && model != ""
}

// Router picks the provider and model for a purpose, such as "chat" or "summary".
type Router struct {
	mu        sync.RWMutex
	providers map[string]Provider
	def       Ref
	byPurpose map[string]Ref
}

func NewRouter() *Router {
	return &Router{providers: map[string]Provider{}, byPurpose: map[string]Ref{}}
}

func (r *Router) Connect(p Provider) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.providers[p.Name()] = p
}

// Disconnect removes a provider and every choice that pointed at it.
func (r *Router) Disconnect(name string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.providers, name)
	if p, _, _ := r.def.Split(); p == name {
		r.def = ""
	}
	for purpose, ref := range r.byPurpose {
		if p, _, _ := ref.Split(); p == name {
			delete(r.byPurpose, purpose)
		}
	}
}

func (r *Router) SetDefault(ref Ref) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, _, _, err := r.lookup(ref); err != nil {
		return err
	}
	r.def = ref
	return nil
}

func (r *Router) SetForPurpose(purpose string, ref Ref) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, _, _, err := r.lookup(ref); err != nil {
		return err
	}
	r.byPurpose[purpose] = ref
	return nil
}

func (r *Router) lookup(ref Ref) (Provider, string, Capabilities, error) {
	name, model, ok := ref.Split()
	if !ok {
		return nil, "", Capabilities{}, fmt.Errorf("%w: %q", ErrNoModel, ref)
	}
	p, ok := r.providers[name]
	if !ok {
		return nil, "", Capabilities{}, fmt.Errorf("%w: %s", ErrUnknownProvider, name)
	}
	caps, ok := p.Capabilities(model)
	if !ok {
		return nil, "", Capabilities{}, fmt.Errorf("%w: %s", ErrUnknownModel, ref)
	}
	return p, model, caps, nil
}

// Resolve returns the model for a purpose, falling back to the default.
func (r *Router) Resolve(purpose string) (Provider, string, Capabilities, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	ref, ok := r.byPurpose[purpose]
	if !ok {
		ref = r.def
	}
	if ref == "" {
		return nil, "", Capabilities{}, ErrNoModel
	}
	return r.lookup(ref)
}

// Generate sends the request to the model chosen for the purpose.
// Tools are dropped for models that are not known to call tools reliably.
func (r *Router) Generate(ctx context.Context, purpose string, req Request, onText func(string)) (Response, error) {
	p, model, caps, err := r.Resolve(purpose)
	if err != nil {
		return Response{}, err
	}
	req.Model = model
	if !caps.ToolCalls {
		req.Tools = nil
	}
	return p.Generate(ctx, req, onText)
}
