// Package gemini talks to the Google Gemini API over plain HTTPS.
package gemini

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"regexp"
	"strings"

	"remy/core/llm"
	"remy/core/provider"
)

const (
	DefaultBaseURL = "https://generativelanguage.googleapis.com"
	// madeUpID marks a call id we invented because the model sent none. It is
	// never sent back to the provider.
	madeUpID = "remy_call_"
)

var modelRule = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._-]*$`)

type Config struct {
	Name    string
	BaseURL string
	// APIKey stays inside the provider. It is sent as a header, never in the address.
	APIKey  string
	Models  map[string]llm.Capabilities
	Headers map[string]string
	Client  *http.Client
}

type Provider struct {
	cfg    Config
	base   string
	client *http.Client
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
	if err := provider.Headers(cfg.Headers, "x-goog-api-key", "Authorization"); err != nil {
		return nil, err
	}
	return &Provider{cfg: cfg, base: base, client: provider.Client(cfg.Client)}, nil
}

func (p *Provider) Name() string { return p.cfg.Name }

func (p *Provider) Capabilities(model string) (llm.Capabilities, bool) {
	c, ok := p.cfg.Models[model]
	return c, ok
}

func (p *Provider) String() string { return "gemini(" + p.cfg.Name + ")" }

type functionCall struct {
	ID   string          `json:"id,omitempty"`
	Name string          `json:"name"`
	Args json.RawMessage `json:"args,omitempty"`
}

type functionResponse struct {
	ID       string            `json:"id,omitempty"`
	Name     string            `json:"name"`
	Response map[string]string `json:"response"`
}

type part struct {
	Text             string            `json:"text,omitempty"`
	Thought          bool              `json:"thought,omitempty"`
	FunctionCall     *functionCall     `json:"functionCall,omitempty"`
	FunctionResponse *functionResponse `json:"functionResponse,omitempty"`
}

type content struct {
	Role  string            `json:"role,omitempty"`
	Parts []json.RawMessage `json:"parts"`
}

type declaration struct {
	Name        string          `json:"name"`
	Description string          `json:"description,omitempty"`
	Schema      json.RawMessage `json:"parametersJsonSchema"`
}

type wireRequest struct {
	System   *content  `json:"systemInstruction,omitempty"`
	Contents []content `json:"contents"`
	Tools    []struct {
		Declarations []declaration `json:"functionDeclarations"`
	} `json:"tools,omitempty"`
	Config *struct {
		MaxOutputTokens int `json:"maxOutputTokens"`
	} `json:"generationConfig,omitempty"`
}

func raw(p part) json.RawMessage {
	b, _ := json.Marshal(p)
	return b
}

func (p *Provider) body(req llm.Request) ([]byte, error) {
	var out wireRequest
	var system []json.RawMessage
	// The name a tool result belongs to is looked up from the call before it.
	names := map[string]string{}
	add := func(role string, parts ...json.RawMessage) {
		if len(parts) == 0 {
			return
		}
		if n := len(out.Contents); n > 0 && out.Contents[n-1].Role == role {
			out.Contents[n-1].Parts = append(out.Contents[n-1].Parts, parts...)
			return
		}
		out.Contents = append(out.Contents, content{Role: role, Parts: parts})
	}
	for _, m := range req.Messages {
		switch m.Role {
		case llm.RoleSystem:
			if m.Content != "" {
				system = append(system, raw(part{Text: m.Content}))
			}
		case llm.RoleUser:
			if m.Content != "" {
				add("user", raw(part{Text: m.Content}))
			}
		case llm.RoleTool:
			name, ok := names[m.ToolCallID]
			if !ok {
				return nil, provider.ErrRejected
			}
			fr := &functionResponse{Name: provider.WireToolName(name), Response: map[string]string{"result": m.Content}}
			if !strings.HasPrefix(m.ToolCallID, madeUpID) {
				fr.ID = m.ToolCallID
			}
			add("user", raw(part{FunctionResponse: fr}))
		case llm.RoleAssistant:
			for _, tc := range m.ToolCalls {
				names[tc.ID] = tc.Name
			}
			if m.Opaque != nil && m.Opaque.Provider == p.cfg.Name {
				var kept []json.RawMessage
				if json.Unmarshal(m.Opaque.Data, &kept) == nil && len(kept) > 0 {
					add("model", kept...)
					continue
				}
			}
			var parts []json.RawMessage
			if m.Content != "" {
				parts = append(parts, raw(part{Text: m.Content}))
			}
			for _, tc := range m.ToolCalls {
				fc := &functionCall{Name: provider.WireToolName(tc.Name), Args: provider.ObjectOrEmpty(tc.Arguments)}
				if !strings.HasPrefix(tc.ID, madeUpID) {
					fc.ID = tc.ID
				}
				parts = append(parts, raw(part{FunctionCall: fc}))
			}
			add("model", parts...)
		}
	}
	if len(system) > 0 {
		out.System = &content{Parts: system}
	}
	if len(req.Tools) > 0 {
		out.Tools = make([]struct {
			Declarations []declaration `json:"functionDeclarations"`
		}, 1)
		for _, t := range req.Tools {
			out.Tools[0].Declarations = append(out.Tools[0].Declarations, declaration{Name: provider.WireToolName(t.Name), Description: t.Description, Schema: t.InputSchema})
		}
	}
	if req.MaxTokens > 0 {
		out.Config = &struct {
			MaxOutputTokens int `json:"maxOutputTokens"`
		}{req.MaxTokens}
	}
	return json.Marshal(out)
}

func (p *Provider) Generate(ctx context.Context, req llm.Request, onText func(string)) (llm.Response, error) {
	if !modelRule.MatchString(req.Model) {
		return llm.Response{}, provider.ErrRejected
	}
	body, err := p.body(req)
	if err != nil {
		return llm.Response{}, provider.ErrRejected
	}
	endpoint := p.base + "/v1beta/models/" + req.Model + ":streamGenerateContent?alt=sse"
	hreq, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return llm.Response{}, provider.ErrConfig
	}
	for k, v := range p.cfg.Headers {
		hreq.Header.Set(k, v)
	}
	hreq.Header.Set("Content-Type", "application/json")
	hreq.Header.Set("x-goog-api-key", p.cfg.APIKey)

	resp, err := p.client.Do(hreq)
	if err != nil {
		if ctx.Err() != nil {
			return llm.Response{}, ctx.Err()
		}
		return llm.Response{}, provider.ErrUnavailable
	}
	defer resp.Body.Close()
	if err := statusError(resp); err != nil {
		return llm.Response{}, err
	}
	out, err := p.read(resp.Body, onText)
	if err != nil && ctx.Err() != nil {
		return llm.Response{}, ctx.Err()
	}
	return out, err
}

// This API answers a bad key with 400, not 401. The reason code is read so the
// person is told the right thing; the body itself is never passed on.
func statusError(resp *http.Response) error {
	err := provider.StatusError(resp.StatusCode)
	if resp.StatusCode == http.StatusBadRequest {
		head, _ := io.ReadAll(io.LimitReader(resp.Body, 16<<10))
		if bytes.Contains(head, []byte("API_KEY_INVALID")) {
			return provider.ErrAuth
		}
	}
	return err
}

type chunk struct {
	Candidates []struct {
		Content struct {
			Parts []json.RawMessage `json:"parts"`
		} `json:"content"`
		FinishReason string `json:"finishReason"`
	} `json:"candidates"`
	PromptFeedback struct {
		BlockReason string `json:"blockReason"`
	} `json:"promptFeedback"`
	Usage *struct {
		Prompt     int `json:"promptTokenCount"`
		Candidates int `json:"candidatesTokenCount"`
	} `json:"usageMetadata"`
}

var refusals = map[string]bool{
	"SAFETY": true, "RECITATION": true, "BLOCKLIST": true, "PROHIBITED_CONTENT": true, "SPII": true, "IMAGE_SAFETY": true, "LANGUAGE": true,
}

func (p *Provider) read(body io.Reader, onText func(string)) (llm.Response, error) {
	var (
		kept   []json.RawMessage
		text   strings.Builder
		calls  []llm.ToolCall
		use    llm.Usage
		finish string
	)
	err := provider.Events(body, func(data string) (bool, error) {
		var c chunk
		if err := json.Unmarshal([]byte(data), &c); err != nil {
			return false, provider.ErrBadReply
		}
		if c.Usage != nil {
			use = llm.Usage{InputTokens: c.Usage.Prompt, OutputTokens: c.Usage.Candidates}
		}
		if c.PromptFeedback.BlockReason != "" {
			return false, provider.ErrRefused
		}
		if len(c.Candidates) == 0 {
			return false, nil
		}
		for _, rawPart := range c.Candidates[0].Content.Parts {
			var pt part
			if err := json.Unmarshal(rawPart, &pt); err != nil {
				return false, provider.ErrBadReply
			}
			kept = append(kept, rawPart)
			switch {
			case pt.FunctionCall != nil:
				if pt.FunctionCall.Name == "" {
					return false, provider.ErrBadReply
				}
				id := pt.FunctionCall.ID
				if id == "" {
					id = fmt.Sprintf("%s%d", madeUpID, len(calls))
				}
				calls = append(calls, llm.ToolCall{ID: id, Name: provider.LocalToolName(pt.FunctionCall.Name), Arguments: provider.Arguments(string(pt.FunctionCall.Args))})
			case pt.Text != "" && !pt.Thought:
				text.WriteString(pt.Text)
				if onText != nil {
					onText(pt.Text)
				}
			}
		}
		finish = c.Candidates[0].FinishReason
		return finish != "", nil
	})
	if err != nil {
		return llm.Response{}, err
	}
	if refusals[finish] {
		return llm.Response{}, provider.ErrRefused
	}
	msg := llm.Message{Role: llm.RoleAssistant, Content: text.String()}
	// Only a reply that finished normally may run tools or be replayed as sent.
	if finish == "STOP" {
		msg.ToolCalls = calls
		if data, err := json.Marshal(kept); err == nil && len(kept) > 0 {
			msg.Opaque = &llm.Opaque{Provider: p.cfg.Name, Data: data}
		}
	} else if finish != "MAX_TOKENS" {
		return llm.Response{}, provider.ErrBadReply
	}
	return llm.Response{Message: msg, Usage: use}, nil
}
