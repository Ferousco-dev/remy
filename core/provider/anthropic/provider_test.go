package anthropic

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"remy/core/llm"
	"remy/core/provider"
)

const key = "sk-test-do-not-leak"

var models = map[string]llm.Capabilities{"claude-opus-5-6": {ToolCalls: true, Streaming: true}}

type capture struct {
	header http.Header
	body   map[string]any
	raw    string
	path   string
}

func serve(t *testing.T, got *capture, status int, reply string) *Provider {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		if got != nil {
			got.header, got.raw, got.path = r.Header.Clone(), string(b), r.URL.Path
			got.body = nil
			json.Unmarshal(b, &got.body)
		}
		w.WriteHeader(status)
		io.WriteString(w, reply)
	}))
	t.Cleanup(srv.Close)
	p, err := New(Config{Name: "claude", BaseURL: srv.URL, APIKey: key, Models: models})
	if err != nil {
		t.Fatal(err)
	}
	return p
}

func sse(events ...string) string {
	var b strings.Builder
	for _, e := range events {
		var probe struct{ Type string }
		json.Unmarshal([]byte(e), &probe)
		fmt.Fprintf(&b, "event: %s\ndata: %s\n\n", probe.Type, e)
	}
	return b.String()
}

const (
	start    = `{"type":"message_start","message":{"id":"msg_1","usage":{"input_tokens":10,"cache_read_input_tokens":5,"output_tokens":1}}}`
	stopMsg  = `{"type":"message_stop"}`
	endTurn  = `{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":7}}`
	toolTurn = `{"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":20}}`
)

func toolReply(stopEvent string) string {
	return sse(start,
		`{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}`,
		`{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hm"}}`,
		`{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"SIG=="}}`,
		`{"type":"content_block_stop","index":0}`,
		`{"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}`,
		`{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Checking."}}`,
		`{"type":"content_block_stop","index":1}`,
		`{"type":"ping"}`,
		`{"type":"content_block_start","index":2,"content_block":{"type":"tool_use","id":"toolu_1","name":"github-list_prs","input":{}}}`,
		`{"type":"content_block_delta","index":2,"delta":{"type":"input_json_delta","partial_json":"{\"repo\":"}}`,
		`{"type":"content_block_delta","index":2,"delta":{"type":"input_json_delta","partial_json":"\"x\"}"}}`,
		`{"type":"content_block_stop","index":2}`,
		`{"type":"content_block_start","index":3,"content_block":{"type":"tool_use","id":"toolu_2","name":"cal-today","input":{}}}`,
		`{"type":"content_block_stop","index":3}`,
		stopEvent, stopMsg)
}

func TestTextReplyAndRequestShape(t *testing.T) {
	var got capture
	p := serve(t, &got, 200, sse(start,
		`{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}`,
		`{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}`,
		`{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"lo"}}`,
		`{"type":"content_block_stop","index":0}`, endTurn, stopMsg))

	var streamed []string
	resp, err := p.Generate(context.Background(), llm.Request{
		Model: "claude-opus-5-6",
		Messages: []llm.Message{
			{Role: llm.RoleSystem, Content: "You are Remy."},
			{Role: llm.RoleUser, Content: "hi"},
			{Role: llm.RoleAssistant, Content: "On it.", ToolCalls: []llm.ToolCall{
				{ID: "t1", Name: "cal.today", Arguments: json.RawMessage(`{"d":1}`)},
				{ID: "t2", Name: "notes.find", Arguments: json.RawMessage(`"broken`)},
			}},
			{Role: llm.RoleTool, ToolCallID: "t1", Content: "Dentist"},
			{Role: llm.RoleTool, ToolCallID: "t2", Content: "The arguments were not accepted"},
			{Role: llm.RoleUser, Content: "thanks"},
		},
		Tools: []llm.ToolSpec{{Name: "github.list_prs", Description: "List PRs", InputSchema: json.RawMessage(`{"type":"object"}`)}},
	}, func(s string) { streamed = append(streamed, s) })
	if err != nil {
		t.Fatal(err)
	}
	if resp.Message.Content != "Hello" || strings.Join(streamed, "|") != "Hel|lo" || len(resp.Message.ToolCalls) != 0 {
		t.Errorf("reply %+v streamed %v", resp.Message, streamed)
	}
	if resp.Usage != (llm.Usage{InputTokens: 15, OutputTokens: 7}) {
		t.Errorf("usage %+v", resp.Usage)
	}

	if got.path != "/v1/messages" || got.header.Get("x-api-key") != key || got.header.Get("anthropic-version") != DefaultVersion {
		t.Errorf("path %s headers %v", got.path, got.header)
	}
	if got.header.Get("Authorization") != "" || strings.Contains(got.raw, key) {
		t.Error("the key must only travel in the x-api-key header")
	}
	if got.body["system"] != "You are Remy." || got.body["max_tokens"] != float64(defaultMaxTokens) || got.body["stream"] != true {
		t.Errorf("body %s", got.raw)
	}
	for _, banned := range []string{"temperature", "top_p", "top_k", "thinking", "tool_choice"} {
		if _, ok := got.body[banned]; ok {
			t.Errorf("%s must not be sent: current models refuse it", banned)
		}
	}
	msgs := got.body["messages"].([]any)
	if len(msgs) != 3 {
		t.Fatalf("want user, assistant, user (tool results joined); got %s", got.raw)
	}
	asst := msgs[1].(map[string]any)["content"].([]any)
	second := asst[2].(map[string]any)
	if asst[1].(map[string]any)["name"] != "cal-today" || fmt.Sprint(second["input"]) != "map[]" {
		t.Errorf("assistant blocks %v", asst)
	}
	last := msgs[2].(map[string]any)
	results := last["content"].([]any)
	if last["role"] != "user" || len(results) != 3 || results[0].(map[string]any)["tool_use_id"] != "t1" || results[1].(map[string]any)["type"] != "tool_result" || results[2].(map[string]any)["text"] != "thanks" {
		t.Errorf("tool results must share one user message: %v", last)
	}
	tool := got.body["tools"].([]any)[0].(map[string]any)
	if tool["name"] != "github-list_prs" || tool["input_schema"] == nil {
		t.Errorf("tool %v", tool)
	}
}

func TestToolCallsAndUnchangedReplay(t *testing.T) {
	var got capture
	p := serve(t, &got, 200, toolReply(toolTurn))
	resp, err := p.Generate(context.Background(), llm.Request{Model: "claude-opus-5-6", MaxTokens: 99}, nil)
	if err != nil {
		t.Fatal(err)
	}
	m := resp.Message
	if got.body["max_tokens"] != float64(99) {
		t.Errorf("max_tokens %v", got.body["max_tokens"])
	}
	if m.Content != "Checking." || len(m.ToolCalls) != 2 {
		t.Fatalf("message %+v", m)
	}
	if c := m.ToolCalls[0]; c.ID != "toolu_1" || c.Name != "github.list_prs" || string(c.Arguments) != `{"repo":"x"}` {
		t.Errorf("first call %+v", c)
	}
	if c := m.ToolCalls[1]; c.Name != "cal.today" || string(c.Arguments) != `{}` {
		t.Errorf("second call %+v", c)
	}
	if m.Opaque == nil || m.Opaque.Provider != "claude" {
		t.Fatal("the reply must be kept as sent")
	}
	if _, err := json.Marshal(m); err != nil {
		t.Fatalf("message cannot be saved: %v", err)
	}

	history := []llm.Message{{Role: llm.RoleUser, Content: "check"}, m,
		{Role: llm.RoleTool, ToolCallID: "toolu_1", Content: "2 PRs"}, {Role: llm.RoleTool, ToolCallID: "toolu_2", Content: "free"}}
	p.Generate(context.Background(), llm.Request{Model: "claude-opus-5-6", Messages: history}, nil)
	sent := got.body["messages"].([]any)[1].(map[string]any)["content"].([]any)
	if len(sent) != 4 {
		t.Fatalf("replayed blocks %v", sent)
	}
	think := sent[0].(map[string]any)
	if think["type"] != "thinking" || think["thinking"] != "hm" || think["signature"] != "SIG==" {
		t.Errorf("the signed reasoning block was changed or dropped: %v", think)
	}
	if use := sent[2].(map[string]any); use["name"] != "github-list_prs" || fmt.Sprint(use["input"]) != "map[repo:x]" {
		t.Errorf("tool_use block %v", use)
	}

	other, _ := New(Config{Name: "second-account", BaseURL: "http://127.0.0.1:1", Models: models})
	b, _ := other.body(llm.Request{Messages: history})
	if strings.Contains(string(b), "SIG==") || !strings.Contains(string(b), `"tool_use"`) {
		t.Errorf("another connection must rebuild the turn without the kept blocks: %s", b)
	}
}

func TestHalfFinishedToolCallsNeverRun(t *testing.T) {
	for _, reason := range []string{"max_tokens", "schema_enforcement_failed", "pause_turn", "something_new"} {
		cut := `{"type":"message_delta","delta":{"stop_reason":"` + reason + `"},"usage":{"output_tokens":3}}`
		p := serve(t, nil, 200, toolReply(cut))
		resp, err := p.Generate(context.Background(), llm.Request{Model: "claude-opus-5-6"}, nil)
		if err != nil {
			t.Fatalf("%s: %v", reason, err)
		}
		if len(resp.Message.ToolCalls) != 0 || resp.Message.Opaque != nil || resp.Message.Content != "Checking." {
			t.Errorf("%s: tools must not run on a reply that did not finish: %+v", reason, resp.Message)
		}
	}
	refusal := `{"type":"message_delta","delta":{"stop_reason":"refusal"},"usage":{"output_tokens":0}}`
	p := serve(t, nil, 200, toolReply(refusal))
	if _, err := p.Generate(context.Background(), llm.Request{Model: "claude-opus-5-6"}, nil); !errors.Is(err, provider.ErrRefused) {
		t.Errorf("refusal: %v", err)
	}
}

func TestErrors(t *testing.T) {
	leak := `{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key ` + key + `"}}`
	cases := []struct {
		status int
		reply  string
		want   error
	}{
		{401, leak, provider.ErrAuth},
		{403, leak, provider.ErrAuth},
		{429, leak, provider.ErrRateLimited},
		{529, leak, provider.ErrUnavailable},
		{400, leak, provider.ErrRejected},
		{413, leak, provider.ErrRejected},
		{200, sse(start, `{"type":"error","error":{"type":"overloaded_error","message":"`+key+`"}}`), provider.ErrUnavailable},
		{200, sse(start, `{"type":"content_block_delta","index":4,"delta":{"type":"text_delta","text":"x"}}`), provider.ErrBadReply},
		{200, sse(start, endTurn), provider.ErrBadReply},
		{200, "data: {broken\n\n", provider.ErrBadReply},
		{200, sse(start, `{"type":"content_block_start","index":0,"content_block":{"type":"tool_use","name":"x","input":{}}}`, toolTurn, stopMsg), provider.ErrBadReply},
	}
	for i, c := range cases {
		p := serve(t, nil, c.status, c.reply)
		_, err := p.Generate(context.Background(), llm.Request{Model: "claude-opus-5-6"}, nil)
		if !errors.Is(err, c.want) {
			t.Errorf("case %d (%d): got %v want %v", i, c.status, err, c.want)
		}
		if err != nil && strings.Contains(err.Error(), "sk-") {
			t.Errorf("case %d: error text leaks the key", i)
		}
	}
	p := serve(t, nil, 200, "")
	if s := fmt.Sprintf("%v %+v %s", p, p, p); strings.Contains(s, key) {
		t.Errorf("printing leaks the key: %s", s)
	}
}

func TestSettings(t *testing.T) {
	p, err := New(Config{Name: "claude", APIKey: key})
	if err != nil || p.endpoint != "https://api.anthropic.com/v1/messages" {
		t.Fatalf("default address: %v %v", p, err)
	}
	for _, h := range []string{"X-Api-Key", "anthropic-version", "authorization", "host"} {
		if _, err := New(Config{Name: "c", Headers: map[string]string{h: "x"}}); !errors.Is(err, provider.ErrConfig) {
			t.Errorf("header %s must be refused", h)
		}
	}
	if _, err := New(Config{Name: "c", BaseURL: "http://api.example.com"}); !errors.Is(err, provider.ErrConfig) {
		t.Error("plain http must be refused")
	}
	if _, err := New(Config{Name: "a/b"}); !errors.Is(err, provider.ErrConfig) {
		t.Error("slash in name must be refused")
	}

	var elsewhere http.Header
	other := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { elsewhere = r.Header.Clone() }))
	defer other.Close()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, other.URL, http.StatusTemporaryRedirect)
	}))
	defer srv.Close()
	p, _ = New(Config{Name: "c", BaseURL: srv.URL, APIKey: key, Models: models})
	if _, err := p.Generate(context.Background(), llm.Request{Model: "claude-opus-5-6"}, nil); !errors.Is(err, provider.ErrUnavailable) || elsewhere != nil {
		t.Errorf("the key followed a redirect: %v %v", err, elsewhere)
	}

	r := llm.NewRouter()
	r.Connect(p)
	if err := r.SetDefault("c/claude-opus-5-6"); err != nil {
		t.Error(err)
	}
}
