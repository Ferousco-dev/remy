package gemini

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

const key = "AIza-test-do-not-leak"

var models = map[string]llm.Capabilities{"gemini-x": {ToolCalls: true, Streaming: true}}

type capture struct {
	header http.Header
	body   map[string]any
	raw    string
	url    string
}

func serve(t *testing.T, got *capture, status int, reply string) *Provider {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		if got != nil {
			got.header, got.raw, got.url = r.Header.Clone(), string(b), r.URL.String()
			got.body = nil
			json.Unmarshal(b, &got.body)
		}
		w.WriteHeader(status)
		io.WriteString(w, reply)
	}))
	t.Cleanup(srv.Close)
	p, err := New(Config{Name: "google", BaseURL: srv.URL, APIKey: key, Models: models})
	if err != nil {
		t.Fatal(err)
	}
	return p
}

func sse(chunks ...string) string {
	var b strings.Builder
	for _, c := range chunks {
		fmt.Fprintf(&b, "data: %s\n\n", c)
	}
	return b.String()
}

func TestTextReplyAndRequestShape(t *testing.T) {
	var got capture
	p := serve(t, &got, 200, sse(
		`{"candidates":[{"content":{"role":"model","parts":[{"text":"planning","thought":true}]}}]}`,
		`{"candidates":[{"content":{"role":"model","parts":[{"text":"Hel"}]}}]}`,
		`{"candidates":[{"content":{"role":"model","parts":[{"text":"lo"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":9,"candidatesTokenCount":2}}`))

	var streamed []string
	resp, err := p.Generate(context.Background(), llm.Request{
		Model:     "gemini-x",
		MaxTokens: 40,
		Messages: []llm.Message{
			{Role: llm.RoleSystem, Content: "You are Remy."},
			{Role: llm.RoleUser, Content: "hi"},
			{Role: llm.RoleAssistant, ToolCalls: []llm.ToolCall{
				{ID: "remy_call_0", Name: "cal.today", Arguments: json.RawMessage(`{"d":1}`)},
				{ID: "real-id", Name: "notes.find", Arguments: json.RawMessage(`"broken`)},
			}},
			{Role: llm.RoleTool, ToolCallID: "remy_call_0", Content: "Dentist"},
			{Role: llm.RoleTool, ToolCallID: "real-id", Content: "nothing"},
		},
		Tools: []llm.ToolSpec{{Name: "github.list_prs", Description: "List PRs", InputSchema: json.RawMessage(`{"type":"object","additionalProperties":false}`)}},
	}, func(s string) { streamed = append(streamed, s) })
	if err != nil {
		t.Fatal(err)
	}
	if resp.Message.Content != "Hello" || strings.Join(streamed, "|") != "Hel|lo" {
		t.Errorf("thought text must stay hidden: %q %v", resp.Message.Content, streamed)
	}
	if resp.Usage != (llm.Usage{InputTokens: 9, OutputTokens: 2}) {
		t.Errorf("usage %+v", resp.Usage)
	}

	if got.url != "/v1beta/models/gemini-x:streamGenerateContent?alt=sse" || got.header.Get("x-goog-api-key") != key {
		t.Errorf("url %s headers %v", got.url, got.header)
	}
	if strings.Contains(got.url, key) || strings.Contains(got.raw, key) {
		t.Error("the key must only travel in a header, never the address or body")
	}
	sys := got.body["systemInstruction"].(map[string]any)["parts"].([]any)[0].(map[string]any)["text"]
	max := got.body["generationConfig"].(map[string]any)["maxOutputTokens"]
	if sys != "You are Remy." || max != float64(40) {
		t.Errorf("system %v max %v", sys, max)
	}
	contents := got.body["contents"].([]any)
	if len(contents) != 3 {
		t.Fatalf("want user, model, user: %s", got.raw)
	}
	model := contents[1].(map[string]any)
	calls := model["parts"].([]any)
	first := calls[0].(map[string]any)["functionCall"].(map[string]any)
	second := calls[1].(map[string]any)["functionCall"].(map[string]any)
	if model["role"] != "model" || first["name"] != "cal-today" || first["id"] != nil || second["id"] != "real-id" || fmt.Sprint(second["args"]) != "map[]" {
		t.Errorf("model turn %v", model)
	}
	results := contents[2].(map[string]any)["parts"].([]any)
	r0 := results[0].(map[string]any)["functionResponse"].(map[string]any)
	r1 := results[1].(map[string]any)["functionResponse"].(map[string]any)
	if r0["name"] != "cal-today" || r0["id"] != nil || r0["response"].(map[string]any)["result"] != "Dentist" || r1["id"] != "real-id" || r1["name"] != "notes-find" {
		t.Errorf("tool results %v", results)
	}
	decl := got.body["tools"].([]any)[0].(map[string]any)["functionDeclarations"].([]any)[0].(map[string]any)
	if decl["name"] != "github-list_prs" || decl["parametersJsonSchema"] == nil {
		t.Errorf("declaration %v", decl)
	}
}

func TestToolCallsAndUnchangedReplay(t *testing.T) {
	var got capture
	reply := sse(
		`{"candidates":[{"content":{"parts":[{"functionCall":{"name":"github-list_prs","args":{"repo":"x"}},"thoughtSignature":"SIG=="}]}}]}`,
		`{"candidates":[{"content":{"parts":[{"functionCall":{"id":"g2","name":"cal-today"}}]},"finishReason":"STOP"}]}`)
	p := serve(t, &got, 200, reply)
	resp, err := p.Generate(context.Background(), llm.Request{Model: "gemini-x"}, nil)
	if err != nil {
		t.Fatal(err)
	}
	m := resp.Message
	if len(m.ToolCalls) != 2 || m.ToolCalls[0].ID != "remy_call_0" || m.ToolCalls[0].Name != "github.list_prs" || string(m.ToolCalls[0].Arguments) != `{"repo":"x"}` {
		t.Fatalf("calls %+v", m.ToolCalls)
	}
	if m.ToolCalls[1].ID != "g2" || string(m.ToolCalls[1].Arguments) != `{}` || m.Opaque == nil {
		t.Errorf("second call %+v opaque %v", m.ToolCalls[1], m.Opaque)
	}
	if _, ok := got.body["generationConfig"]; ok {
		t.Error("no token limit was asked for")
	}

	history := []llm.Message{{Role: llm.RoleUser, Content: "check"}, m,
		{Role: llm.RoleTool, ToolCallID: "remy_call_0", Content: "2 PRs"}, {Role: llm.RoleTool, ToolCallID: "g2", Content: "free"}}
	p.Generate(context.Background(), llm.Request{Model: "gemini-x", Messages: history}, nil)
	sent := got.body["contents"].([]any)[1].(map[string]any)["parts"].([]any)
	if len(sent) != 2 || sent[0].(map[string]any)["thoughtSignature"] != "SIG==" {
		t.Errorf("the signed part was changed or dropped: %v", sent)
	}

	other, _ := New(Config{Name: "second", BaseURL: "http://127.0.0.1:1"})
	b, _ := other.body(llm.Request{Messages: history})
	if strings.Contains(string(b), "SIG==") || !strings.Contains(string(b), "functionCall") {
		t.Errorf("another connection must rebuild the turn: %s", b)
	}
	if _, err := other.body(llm.Request{Messages: history[2:]}); !errors.Is(err, provider.ErrRejected) {
		t.Errorf("a tool result with no matching call: %v", err)
	}
}

func TestStopsAndErrors(t *testing.T) {
	call := `{"candidates":[{"content":{"parts":[{"text":"so far"},{"functionCall":{"name":"cal-today"}}]},"finishReason":"%s"}]}`
	p := serve(t, nil, 200, sse(fmt.Sprintf(call, "MAX_TOKENS")))
	resp, err := p.Generate(context.Background(), llm.Request{Model: "gemini-x"}, nil)
	if err != nil || len(resp.Message.ToolCalls) != 0 || resp.Message.Opaque != nil || resp.Message.Content != "so far" {
		t.Errorf("a reply cut short must not run tools: %+v %v", resp.Message, err)
	}

	leak := `{"error":{"code":400,"message":"bad ` + key + `","status":"INVALID_ARGUMENT"}}`
	cases := []struct {
		status int
		reply  string
		want   error
	}{
		{200, sse(fmt.Sprintf(call, "SAFETY")), provider.ErrRefused},
		{200, sse(fmt.Sprintf(call, "PROHIBITED_CONTENT")), provider.ErrRefused},
		{200, sse(`{"promptFeedback":{"blockReason":"SAFETY"}}`), provider.ErrRefused},
		{200, sse(fmt.Sprintf(call, "MALFORMED_FUNCTION_CALL")), provider.ErrBadReply},
		{200, sse(`{"candidates":[{"content":{"parts":[{"functionCall":{"args":{}}}]},"finishReason":"STOP"}]}`), provider.ErrBadReply},
		{200, sse(`{"candidates":[{"content":{"parts":[{"text":"cut"}]}}]}`), provider.ErrBadReply},
		{200, "data: {broken\n\n", provider.ErrBadReply},
		{400, leak, provider.ErrRejected},
		{400, `{"error":{"details":[{"reason":"API_KEY_INVALID"}],"message":"` + key + `"}}`, provider.ErrAuth},
		{403, leak, provider.ErrAuth},
		{429, leak, provider.ErrRateLimited},
		{503, leak, provider.ErrUnavailable},
	}
	for i, c := range cases {
		p := serve(t, nil, c.status, c.reply)
		_, err := p.Generate(context.Background(), llm.Request{Model: "gemini-x"}, nil)
		if !errors.Is(err, c.want) {
			t.Errorf("case %d (%d): got %v want %v", i, c.status, err, c.want)
		}
		if err != nil && strings.Contains(err.Error(), "AIza") {
			t.Errorf("case %d: error text leaks the key", i)
		}
	}
	if s := fmt.Sprintf("%v %+v %s", p, p, p); strings.Contains(s, key) {
		t.Errorf("printing leaks the key: %s", s)
	}
}

func TestSettings(t *testing.T) {
	var got capture
	p := serve(t, &got, 200, sse(`{"candidates":[{"content":{"parts":[{"text":"x"}]},"finishReason":"STOP"}]}`))
	for _, model := range []string{"../../v1/other", "m?key=1", "a/b", "", "m x", ".hidden"} {
		got.url = ""
		if _, err := p.Generate(context.Background(), llm.Request{Model: model}, nil); !errors.Is(err, provider.ErrRejected) || got.url != "" {
			t.Errorf("model name %q must be refused before any request: %v %q", model, err, got.url)
		}
	}

	if d, err := New(Config{Name: "g"}); err != nil || d.base != DefaultBaseURL {
		t.Errorf("default address: %v", err)
	}
	for _, h := range []string{"X-Goog-Api-Key", "authorization", "host"} {
		if _, err := New(Config{Name: "g", Headers: map[string]string{h: "x"}}); !errors.Is(err, provider.ErrConfig) {
			t.Errorf("header %s must be refused", h)
		}
	}
	if _, err := New(Config{Name: "g", BaseURL: "http://example.com"}); !errors.Is(err, provider.ErrConfig) {
		t.Error("plain http must be refused")
	}

	var elsewhere http.Header
	other := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { elsewhere = r.Header.Clone() }))
	defer other.Close()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, other.URL, http.StatusTemporaryRedirect)
	}))
	defer srv.Close()
	r, _ := New(Config{Name: "g", BaseURL: srv.URL, APIKey: key, Models: models})
	if _, err := r.Generate(context.Background(), llm.Request{Model: "gemini-x"}, nil); !errors.Is(err, provider.ErrUnavailable) || elsewhere != nil {
		t.Errorf("the key followed a redirect: %v %v", err, elsewhere)
	}
}
