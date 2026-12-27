// Package openaicompat talks to any server that speaks the OpenAI chat
// completions format: OpenAI, OpenRouter, a custom endpoint, or a local server.
package openaicompat

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"sort"
	"strings"

	"remy/core/llm"
	"remy/core/provider"
)

type Config struct {
	Name    string
	BaseURL string
	// APIKey stays inside the provider. It is sent as a header and nowhere else.
	APIKey string
	Models map[string]llm.Capabilities
	// Headers are extra fixed headers some providers ask for.
	Headers map[string]string
	// NewTokenField is for servers that want max_completion_tokens instead of max_tokens.
	NewTokenField bool
	Client        *http.Client
}

type Provider struct {
	cfg      Config
	endpoint string
	client   *http.Client
}

func New(cfg Config) (*Provider, error) {
	if err := provider.Name(cfg.Name); err != nil {
		return nil, err
	}
	base, err := provider.BaseURL(cfg.BaseURL)
	if err != nil {
		return nil, err
	}
	if err := provider.Headers(cfg.Headers, "Authorization"); err != nil {
		return nil, err
	}
	return &Provider{cfg: cfg, endpoint: base + "/chat/completions", client: provider.Client(cfg.Client)}, nil
}

func (p *Provider) Name() string { return p.cfg.Name }

func (p *Provider) Capabilities(model string) (llm.Capabilities, bool) {
	c, ok := p.cfg.Models[model]
	return c, ok
}

// String keeps the key out of logs and error text if a Provider is ever printed.
func (p *Provider) String() string { return "openaicompat(" + p.cfg.Name + ")" }

type wireFunction struct {
	Name        string          `json:"name"`
	Description string          `json:"description,omitempty"`
	Parameters  json.RawMessage `json:"parameters,omitempty"`
	Arguments   *string         `json:"arguments,omitempty"`
}

type wireToolCall struct {
	Index    int          `json:"index,omitempty"`
	ID       string       `json:"id,omitempty"`
	Type     string       `json:"type,omitempty"`
	Function wireFunction `json:"function"`
}

type wireMessage struct {
	Role       string         `json:"role"`
	Content    *string        `json:"content"`
	ToolCalls  []wireToolCall `json:"tool_calls,omitempty"`
	ToolCallID string         `json:"tool_call_id,omitempty"`
}

type wireTool struct {
	Type     string       `json:"type"`
	Function wireFunction `json:"function"`
}

type wireRequest struct {
	Model               string         `json:"model"`
	Messages            []wireMessage  `json:"messages"`
	Tools               []wireTool     `json:"tools,omitempty"`
	Stream              bool           `json:"stream"`
	StreamOptions       map[string]any `json:"stream_options,omitempty"`
	MaxTokens           int            `json:"max_tokens,omitempty"`
	MaxCompletionTokens int            `json:"max_completion_tokens,omitempty"`
}

type wireChunk struct {
	Choices []struct {
		Delta struct {
			Content   string         `json:"content"`
			ToolCalls []wireToolCall `json:"tool_calls"`
		} `json:"delta"`
	} `json:"choices"`
	Usage *struct {
		PromptTokens     int `json:"prompt_tokens"`
		CompletionTokens int `json:"completion_tokens"`
	} `json:"usage"`
}

func (p *Provider) body(req llm.Request) ([]byte, error) {
	out := wireRequest{Model: req.Model, Stream: true, StreamOptions: map[string]any{"include_usage": true}}
	if p.cfg.NewTokenField {
		out.MaxCompletionTokens = req.MaxTokens
	} else {
		out.MaxTokens = req.MaxTokens
	}
	for _, m := range req.Messages {
		content := m.Content
		wm := wireMessage{Role: string(m.Role), Content: &content, ToolCallID: m.ToolCallID}
		for _, tc := range m.ToolCalls {
			args := string(tc.Arguments)
			wm.ToolCalls = append(wm.ToolCalls, wireToolCall{ID: tc.ID, Type: "function", Function: wireFunction{Name: provider.WireToolName(tc.Name), Arguments: &args}})
		}
		if len(wm.ToolCalls) > 0 && content == "" {
			wm.Content = nil
		}
		out.Messages = append(out.Messages, wm)
	}
	for _, t := range req.Tools {
		out.Tools = append(out.Tools, wireTool{Type: "function", Function: wireFunction{Name: provider.WireToolName(t.Name), Description: t.Description, Parameters: t.InputSchema}})
	}
	return json.Marshal(out)
}

func (p *Provider) Generate(ctx context.Context, req llm.Request, onText func(string)) (llm.Response, error) {
	body, err := p.body(req)
	if err != nil {
		return llm.Response{}, provider.ErrRejected
	}
	hreq, err := http.NewRequestWithContext(ctx, http.MethodPost, p.endpoint, bytes.NewReader(body))
	if err != nil {
		return llm.Response{}, provider.ErrConfig
	}
	for k, v := range p.cfg.Headers {
		hreq.Header.Set(k, v)
	}
	hreq.Header.Set("Content-Type", "application/json")
	hreq.Header.Set("Accept", "text/event-stream")
	if p.cfg.APIKey != "" {
		hreq.Header.Set("Authorization", "Bearer "+p.cfg.APIKey)
	}

	resp, err := p.client.Do(hreq)
	if err != nil {
		if ctx.Err() != nil {
			return llm.Response{}, ctx.Err()
		}
		return llm.Response{}, provider.ErrUnavailable
	}
	defer resp.Body.Close()
	if err := provider.StatusError(resp.StatusCode); err != nil {
		return llm.Response{}, err
	}

	msg, usage, err := readStream(resp.Body, onText)
	if err != nil {
		if ctx.Err() != nil {
			return llm.Response{}, ctx.Err()
		}
		return llm.Response{}, err
	}
	return llm.Response{Message: msg, Usage: usage}, nil
}

func readStream(r io.Reader, onText func(string)) (llm.Message, llm.Usage, error) {
	var (
		text  strings.Builder
		usage llm.Usage
		calls = map[int]*llm.ToolCall{}
		args  = map[int]*strings.Builder{}
	)
	err := provider.Events(r, func(data string) (bool, error) {
		if data == "[DONE]" {
			return true, nil
		}
		var chunk wireChunk
		if err := json.Unmarshal([]byte(data), &chunk); err != nil {
			return false, provider.ErrBadReply
		}
		if chunk.Usage != nil {
			usage = llm.Usage{InputTokens: chunk.Usage.PromptTokens, OutputTokens: chunk.Usage.CompletionTokens}
		}
		if len(chunk.Choices) == 0 {
			return false, nil
		}
		delta := chunk.Choices[0].Delta
		if delta.Content != "" {
			text.WriteString(delta.Content)
			if onText != nil {
				onText(delta.Content)
			}
		}
		for _, tc := range delta.ToolCalls {
			call, ok := calls[tc.Index]
			if !ok {
				call = &llm.ToolCall{}
				calls[tc.Index], args[tc.Index] = call, &strings.Builder{}
			}
			if tc.ID != "" {
				call.ID = tc.ID
			}
			if tc.Function.Name != "" {
				call.Name = provider.LocalToolName(tc.Function.Name)
			}
			if tc.Function.Arguments != nil {
				args[tc.Index].WriteString(*tc.Function.Arguments)
			}
		}
		return false, nil
	})
	if err != nil {
		return llm.Message{}, usage, err
	}

	msg := llm.Message{Role: llm.RoleAssistant, Content: text.String()}
	order := make([]int, 0, len(calls))
	for i := range calls {
		order = append(order, i)
	}
	sort.Ints(order)
	for _, i := range order {
		call := calls[i]
		if call.Name == "" {
			return llm.Message{}, usage, provider.ErrBadReply
		}
		if call.ID == "" {
			call.ID = fmt.Sprintf("call_%d", i)
		}
		call.Arguments = provider.Arguments(args[i].String())
		msg.ToolCalls = append(msg.ToolCalls, *call)
	}
	return msg, usage, nil
}
