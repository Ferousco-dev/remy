// Package anthropic talks to the Claude Messages API over plain HTTPS.
package anthropic

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"sort"
	"strings"

	"remy/core/llm"
	"remy/core/provider"
)

const (
	DefaultBaseURL   = "https://api.anthropic.com"
	DefaultVersion   = "2026-10-21"
	defaultMaxTokens = 16000
)

type Config struct {
	Name    string
	BaseURL string
	// APIKey stays inside the provider. It is sent as a header and nowhere else.
	APIKey  string
	Models  map[string]llm.Capabilities
	Headers map[string]string
	Version string
	// MaxTokens is used when a request does not set its own limit.
	MaxTokens int
	Client    *http.Client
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
	if cfg.BaseURL == "" {
		cfg.BaseURL = DefaultBaseURL
	}
	base, err := provider.BaseURL(cfg.BaseURL)
	if err != nil {
		return nil, err
	}
	if err := provider.Headers(cfg.Headers, "x-api-key", "anthropic-version", "Authorization"); err != nil {
		return nil, err
	}
	if cfg.Version == "" {
		cfg.Version = DefaultVersion
	}
	if cfg.MaxTokens <= 0 {
		cfg.MaxTokens = defaultMaxTokens
	}
	return &Provider{cfg: cfg, endpoint: base + "/v1/messages", client: provider.Client(cfg.Client)}, nil
}

func (p *Provider) Name() string { return p.cfg.Name }

func (p *Provider) Capabilities(model string) (llm.Capabilities, bool) {
	c, ok := p.cfg.Models[model]
	return c, ok
}

func (p *Provider) String() string { return "anthropic(" + p.cfg.Name + ")" }

type wireMessage struct {
	Role    string            `json:"role"`
	Content []json.RawMessage `json:"content"`
}

type wireTool struct {
	Name        string          `json:"name"`
	Description string          `json:"description,omitempty"`
	InputSchema json.RawMessage `json:"input_schema"`
}

type wireRequest struct {
	Model     string        `json:"model"`
	MaxTokens int           `json:"max_tokens"`
	System    string        `json:"system,omitempty"`
	Messages  []wireMessage `json:"messages"`
	Tools     []wireTool    `json:"tools,omitempty"`
	Stream    bool          `json:"stream"`
}

func block(v map[string]any) json.RawMessage {
	b, _ := json.Marshal(v)
	return b
}

func (p *Provider) body(req llm.Request) ([]byte, error) {
	out := wireRequest{Model: req.Model, MaxTokens: req.MaxTokens, Stream: true}
	if out.MaxTokens <= 0 {
		out.MaxTokens = p.cfg.MaxTokens
	}
	var system []string
	// Tool results for one turn must travel together, so blocks for the same
	// role in a row are joined into one message.
	add := func(role string, blocks ...json.RawMessage) {
		if len(blocks) == 0 {
			return
		}
		if n := len(out.Messages); n > 0 && out.Messages[n-1].Role == role {
			out.Messages[n-1].Content = append(out.Messages[n-1].Content, blocks...)
			return
		}
		out.Messages = append(out.Messages, wireMessage{Role: role, Content: blocks})
	}
	for _, m := range req.Messages {
		switch m.Role {
		case llm.RoleSystem:
			if m.Content != "" {
				system = append(system, m.Content)
			}
		case llm.RoleUser:
			if m.Content != "" {
				add("user", block(map[string]any{"type": "text", "text": m.Content}))
			}
		case llm.RoleTool:
			add("user", block(map[string]any{"type": "tool_result", "tool_use_id": m.ToolCallID, "content": m.Content}))
		case llm.RoleAssistant:
			if m.Opaque != nil && m.Opaque.Provider == p.cfg.Name {
				var kept []json.RawMessage
				if json.Unmarshal(m.Opaque.Data, &kept) == nil && len(kept) > 0 {
					add("assistant", kept...)
					continue
				}
			}
			var blocks []json.RawMessage
			if m.Content != "" {
				blocks = append(blocks, block(map[string]any{"type": "text", "text": m.Content}))
			}
			for _, tc := range m.ToolCalls {
				blocks = append(blocks, block(map[string]any{
					"type": "tool_use", "id": tc.ID, "name": provider.WireToolName(tc.Name), "input": provider.ObjectOrEmpty(tc.Arguments),
				}))
			}
			add("assistant", blocks...)
		}
	}
	out.System = strings.Join(system, "\n\n")
	for _, t := range req.Tools {
		out.Tools = append(out.Tools, wireTool{Name: provider.WireToolName(t.Name), Description: t.Description, InputSchema: t.InputSchema})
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
	hreq.Header.Set("anthropic-version", p.cfg.Version)
	hreq.Header.Set("x-api-key", p.cfg.APIKey)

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
	out, err := p.read(resp, onText)
	if err != nil && ctx.Err() != nil {
		return llm.Response{}, ctx.Err()
	}
	return out, err
}

type event struct {
	Type    string `json:"type"`
	Index   int    `json:"index"`
	Message struct {
		Usage usage `json:"usage"`
	} `json:"message"`
	ContentBlock json.RawMessage `json:"content_block"`
	Delta        struct {
		Type        string `json:"type"`
		Text        string `json:"text"`
		Thinking    string `json:"thinking"`
		Signature   string `json:"signature"`
		PartialJSON string `json:"partial_json"`
		StopReason  string `json:"stop_reason"`
	} `json:"delta"`
	Usage usage `json:"usage"`
}

type usage struct {
	InputTokens         int `json:"input_tokens"`
	CacheReadTokens     int `json:"cache_read_input_tokens"`
	CacheCreationTokens int `json:"cache_creation_input_tokens"`
	OutputTokens        int `json:"output_tokens"`
}

func (p *Provider) read(resp *http.Response, onText func(string)) (llm.Response, error) {
	var (
		blocks = map[int]map[string]any{}
		inputs = map[int]*strings.Builder{}
		use    llm.Usage
		stop   string
	)
	text := func(b map[string]any, key, more string) {
		prev, _ := b[key].(string)
		b[key] = prev + more
	}
	err := provider.Events(resp.Body, func(data string) (bool, error) {
		var ev event
		if err := json.Unmarshal([]byte(data), &ev); err != nil {
			return false, provider.ErrBadReply
		}
		switch ev.Type {
		case "message_start":
			u := ev.Message.Usage
			use.InputTokens = u.InputTokens + u.CacheReadTokens + u.CacheCreationTokens
		case "content_block_start":
			dec := json.NewDecoder(bytes.NewReader(ev.ContentBlock))
			dec.UseNumber()
			var b map[string]any
			if dec.Decode(&b) != nil || b == nil {
				return false, provider.ErrBadReply
			}
			blocks[ev.Index], inputs[ev.Index] = b, &strings.Builder{}
		case "content_block_delta":
			b, ok := blocks[ev.Index]
			if !ok {
				return false, provider.ErrBadReply
			}
			switch ev.Delta.Type {
			case "text_delta":
				text(b, "text", ev.Delta.Text)
				if onText != nil && ev.Delta.Text != "" {
					onText(ev.Delta.Text)
				}
			case "thinking_delta":
				text(b, "thinking", ev.Delta.Thinking)
			case "signature_delta":
				b["signature"] = ev.Delta.Signature
			case "input_json_delta":
				inputs[ev.Index].WriteString(ev.Delta.PartialJSON)
			}
		case "message_delta":
			if ev.Delta.StopReason != "" {
				stop = ev.Delta.StopReason
			}
			use.OutputTokens = ev.Usage.OutputTokens
		case "message_stop":
			return true, nil
		case "error":
			return false, provider.ErrUnavailable
		}
		return false, nil
	})
	if err != nil {
		return llm.Response{}, err
	}
	if stop == "refusal" {
		return llm.Response{}, provider.ErrRefused
	}

	order := make([]int, 0, len(blocks))
	for i := range blocks {
		order = append(order, i)
	}
	sort.Ints(order)

	msg := llm.Message{Role: llm.RoleAssistant}
	// Tools run only when the model finished asking for them. A reply cut
	// short can hold half a call that still looks complete.
	runTools := stop == "tool_use"
	var kept []json.RawMessage
	var content strings.Builder
	for _, i := range order {
		b := blocks[i]
		switch b["type"] {
		case "text":
			s, _ := b["text"].(string)
			content.WriteString(s)
		case "tool_use":
			if !runTools {
				continue
			}
			id, _ := b["id"].(string)
			name, _ := b["name"].(string)
			if id == "" || name == "" {
				return llm.Response{}, provider.ErrBadReply
			}
			args := provider.Arguments(inputs[i].String())
			b["input"] = provider.ObjectOrEmpty(args)
			msg.ToolCalls = append(msg.ToolCalls, llm.ToolCall{ID: id, Name: provider.LocalToolName(name), Arguments: args})
		}
		kept = append(kept, block(b))
	}
	msg.Content = content.String()
	if stop == "tool_use" || stop == "end_turn" || stop == "stop_sequence" {
		if data, err := json.Marshal(kept); err == nil && len(kept) > 0 {
			msg.Opaque = &llm.Opaque{Provider: p.cfg.Name, Data: data}
		}
	}
	return llm.Response{Message: msg, Usage: use}, nil
}
