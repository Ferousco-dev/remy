// Package llmtest is a scripted model for tests. It never touches the network.
package llmtest

import (
	"context"
	"errors"
	"sync"

	"remy/core/llm"
)

type Fake struct {
	ProviderName string
	Models       map[string]llm.Capabilities

	mu       sync.Mutex
	replies  []llm.Message
	Requests []llm.Request
}

func New(name string) *Fake {
	return &Fake{
		ProviderName: name,
		Models:       map[string]llm.Capabilities{"test": {ToolCalls: true, Streaming: true, ContextTokens: 4096, Local: true}},
	}
}

// Script queues the replies the model gives, one per Generate call.
func (f *Fake) Script(replies ...llm.Message) *Fake {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.replies = append(f.replies, replies...)
	return f
}

func (f *Fake) Name() string { return f.ProviderName }

func (f *Fake) Capabilities(model string) (llm.Capabilities, bool) {
	c, ok := f.Models[model]
	return c, ok
}

func (f *Fake) Generate(ctx context.Context, req llm.Request, onText func(string)) (llm.Response, error) {
	if err := ctx.Err(); err != nil {
		return llm.Response{}, err
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	f.Requests = append(f.Requests, req)
	if len(f.replies) == 0 {
		return llm.Response{}, errors.New("llmtest: script is empty")
	}
	m := f.replies[0]
	f.replies = f.replies[1:]
	m.Role = llm.RoleAssistant
	if onText != nil && m.Content != "" {
		onText(m.Content)
	}
	return llm.Response{Message: m}, nil
}
