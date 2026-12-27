package bridge

import (
	"context"
	"encoding/json"
	"errors"
	"net"
	"net/url"
	"strings"
	"time"

	"remy/core/llm"
	"remy/core/provider"
	"remy/core/provider/anthropic"
)

const (
	claudeModel     = "claude-opus-5-6"
	chatTimeout     = 3 * time.Minute
	maxChatMessages = 400
)

type chatMessage struct {
	From string `json:"from"`
	Text string `json:"text"`
}

type chatParams struct {
	Provider string        `json:"provider"`
	Key      string        `json:"key"`
	System   string        `json:"system"`
	Messages []chatMessage `json:"messages"`
	// Address lets a test server on this device stand in for Claude. Any
	// address that is not on this device is refused, so a key cannot be
	// pointed at another machine.
	Address string `json:"address"`
}

type ChatResult struct {
	Text string `json:"text"`
}

func init() { methods["chat.send"] = chatSend }

// chatSend sends one chat to a cloud model and waits for the whole reply.
// The key goes to the provider as a header and nowhere else: it is never
// logged, stored or put in a reply.
func chatSend(raw json.RawMessage) Reply {
	var p chatParams
	if err := json.Unmarshal(raw, &p); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	if p.Provider != "claude" {
		return fail("not_ready", "Remy can only talk to Claude for now.")
	}
	if strings.TrimSpace(p.Key) == "" {
		return fail("no_key", "Add your Claude key in Settings first.")
	}
	if p.Address != "" && !onThisDevice(p.Address) {
		return fail("bad_request", "The request could not be read.")
	}
	if len(p.Messages) == 0 || len(p.Messages) > maxChatMessages {
		return fail("bad_request", "The request could not be read.")
	}
	req := llm.Request{Model: claudeModel}
	if s := strings.TrimSpace(p.System); s != "" {
		req.Messages = append(req.Messages, llm.Message{Role: llm.RoleSystem, Content: s})
	}
	for _, m := range p.Messages {
		role := llm.RoleUser
		switch m.From {
		case "user":
		case "remy":
			role = llm.RoleAssistant
		default:
			return fail("bad_request", "The request could not be read.")
		}
		if strings.TrimSpace(m.Text) == "" {
			return fail("bad_request", "The request could not be read.")
		}
		req.Messages = append(req.Messages, llm.Message{Role: role, Content: m.Text})
	}
	if p.Messages[len(p.Messages)-1].From != "user" {
		return fail("bad_request", "The request could not be read.")
	}

	claude, err := anthropic.New(anthropic.Config{
		Name:    "claude",
		BaseURL: p.Address,
		APIKey:  strings.TrimSpace(p.Key),
		Models:  map[string]llm.Capabilities{claudeModel: {Streaming: true}},
	})
	if err != nil {
		return fail("internal", "Something went wrong inside Remy. Please try again.")
	}
	ctx, cancel := context.WithTimeout(context.Background(), chatTimeout)
	defer cancel()
	out, err := claude.Generate(ctx, req, nil)
	if err != nil {
		return chatFailure(err)
	}
	text := strings.TrimSpace(out.Message.Content)
	if text == "" {
		return fail("bad_reply", "Claude sent back nothing. Please try again.")
	}
	return Reply{OK: true, Result: ChatResult{Text: text}}
}

// chatFailure turns a provider error into a code and a plain sentence. The
// provider's own words never reach the app.
func chatFailure(err error) Reply {
	switch {
	case errors.Is(err, provider.ErrAuth):
		return fail("bad_key", "Claude did not accept that key. Check it in Settings.")
	case errors.Is(err, provider.ErrRateLimited):
		return fail("slow_down", "Claude asked us to slow down. Try again in a moment.")
	case errors.Is(err, provider.ErrRefused):
		return fail("refused", "Claude declined to answer that.")
	case errors.Is(err, context.DeadlineExceeded):
		return fail("timeout", "Claude took too long to answer. Please try again.")
	case errors.Is(err, provider.ErrUnavailable):
		return fail("offline", "Could not reach Claude. Check your connection and try again.")
	case errors.Is(err, provider.ErrRejected):
		return fail("rejected", "Claude did not accept the request.")
	default:
		return fail("bad_reply", "Claude's reply could not be read. Please try again.")
	}
}

func onThisDevice(address string) bool {
	u, err := url.Parse(address)
	if err != nil || u.Scheme != "http" {
		return false
	}
	ip := net.ParseIP(u.Hostname())
	return ip != nil && ip.IsLoopback()
}
