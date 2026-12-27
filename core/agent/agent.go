// Package agent runs one turn of conversation: ask the model, run the tools it
// asks for through the runner, and repeat until it answers.
package agent

import (
	"context"
	"errors"

	"remy/core/llm"
	"remy/core/permission"
	"remy/core/runner"
	"remy/core/tool"
)

var ErrTooManySteps = errors.New("agent: the turn took too many steps")

const (
	defaultMaxSteps = 12
	maxSameCall     = 2
	msgRepeat       = "You already made this exact call. Use the earlier result or try something different."
)

type Session struct {
	Messages []llm.Message
	// Tainted stays set once text from outside the device has entered the conversation.
	Tainted bool
}

type Agent struct {
	Router   *llm.Router
	Runner   *runner.Runner
	Tools    *tool.Registry
	Perms    *permission.Manager
	System   string
	Purpose  string
	MaxSteps int
}

// Turn adds the person's message and returns the model's final answer.
func (a *Agent) Turn(ctx context.Context, s *Session, text string, onText func(string)) (string, error) {
	s.Messages = append(s.Messages, llm.Message{Role: llm.RoleUser, Content: text})
	maxSteps := a.MaxSteps
	if maxSteps <= 0 {
		maxSteps = defaultMaxSteps
	}
	seen := map[string]int{}

	for step := 0; step < maxSteps; step++ {
		req := llm.Request{Messages: a.context(s), Tools: a.visibleTools()}
		resp, err := a.Router.Generate(ctx, a.Purpose, req, onText)
		if err != nil {
			return "", err
		}
		s.Messages = append(s.Messages, resp.Message)
		if len(resp.Message.ToolCalls) == 0 {
			return resp.Message.Content, nil
		}
		for _, call := range resp.Message.ToolCalls {
			if err := ctx.Err(); err != nil {
				return "", err
			}
			content := msgRepeat
			key := call.Name + "\x00" + string(call.Arguments)
			if seen[key]++; seen[key] <= maxSameCall {
				res := a.Runner.Run(ctx, runner.Call{Name: call.Name, Args: call.Arguments, Tainted: s.Tainted})
				if res.External {
					s.Tainted = true
				}
				content = res.Content
			}
			s.Messages = append(s.Messages, llm.Message{Role: llm.RoleTool, ToolCallID: call.ID, Content: content})
		}
	}
	return "", ErrTooManySteps
}

func (a *Agent) context(s *Session) []llm.Message {
	msgs := make([]llm.Message, 0, len(s.Messages)+1)
	if a.System != "" {
		msgs = append(msgs, llm.Message{Role: llm.RoleSystem, Content: a.System})
	}
	return append(msgs, s.Messages...)
}

// visibleTools lists only what the person has allowed, read fresh each step so
// a tool connected or revoked mid-turn is picked up.
func (a *Agent) visibleTools() []llm.ToolSpec {
	var specs []llm.ToolSpec
	for _, spec := range a.Tools.List() {
		if a.Perms.Usable(spec) {
			specs = append(specs, llm.ToolSpec{Name: spec.Name, Description: spec.Description, InputSchema: spec.InputSchema})
		}
	}
	return specs
}
