// Package llm defines what the core needs from any model, local or remote.
package llm

import (
	"context"
	"encoding/json"
)

type Role string

const (
	RoleSystem    Role = "system"
	RoleUser      Role = "user"
	RoleAssistant Role = "assistant"
	RoleTool      Role = "tool"
)

type ToolCall struct {
	ID        string          `json:"id"`
	Name      string          `json:"name"`
	Arguments json.RawMessage `json:"arguments"`
}

// Opaque is a reply kept exactly as one provider sent it. Some providers
// refuse a conversation unless their own earlier replies come back unchanged
// (signed reasoning, for example). Only the provider that made it reads it.
type Opaque struct {
	Provider string          `json:"provider"`
	Data     json.RawMessage `json:"data"`
}

type Message struct {
	Role       Role       `json:"role"`
	Content    string     `json:"content,omitempty"`
	ToolCalls  []ToolCall `json:"tool_calls,omitempty"`
	ToolCallID string     `json:"tool_call_id,omitempty"`
	Opaque     *Opaque    `json:"opaque,omitempty"`
}

type ToolSpec struct {
	Name        string          `json:"name"`
	Description string          `json:"description"`
	InputSchema json.RawMessage `json:"input_schema"`
}

type Request struct {
	Model     string
	Messages  []Message
	Tools     []ToolSpec
	MaxTokens int
}

type Usage struct {
	InputTokens  int
	OutputTokens int
}

type Response struct {
	Message Message
	Usage   Usage
}

// Capabilities is what a model is known to do well. Nothing is assumed:
// a model without ToolCalls never receives tools.
type Capabilities struct {
	ToolCalls     bool
	Streaming     bool
	ContextTokens int
	Local         bool
}

type Provider interface {
	Name() string
	Capabilities(model string) (Capabilities, bool)
	// Generate calls onText with each piece of text as it arrives. onText may be nil.
	Generate(ctx context.Context, req Request, onText func(string)) (Response, error)
}
