package openaicompat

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
	"time"

	"remy/core/llm"
	"remy/core/provider"
)

const key = "sk-test-do-not-leak"

var models = map[string]llm.Capabilities{"m1": {ToolCalls: true, Streaming: true}}

type capture struct {
	header http.Header
	body   map[string]any
	raw    string
}

func serve(t *testing.T, got *capture, status int, reply string) *Provider {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		if got != nil {
			got.header, got.raw = r.Header.Clone(), string(b)
			json.Unmarshal(b, &got.body)
		}
		if r.URL.Path != "/v1/chat/completions" || r.Method != http.MethodPost {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		w.WriteHeader(status)
		io.WriteString(w, reply)
	}))
	t.Cleanup(srv.Close)
	p, err := New(Config{Name: "custom", BaseURL: srv.URL + "/v1/", APIKey: key, Models: models, Headers: map[string]string{"X-Title": "Remy"}})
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

func TestStreamsTextAndSendsTheRightRequest(t *testing.T) {
	var got capture
	p := serve(t, &got, 200, sse(
		`{"choices":[{"delta":{"role":"assistant","content":"Hel"}}]}`,
		`{"choices":[{"delta":{"content":"lo"}}]}`,
		`{"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":2}}`,
		`[DONE]`))

	var streamed []string
	req := llm.Request{
		Model:     "m1",
		MaxTokens: 50,
		Messages: []llm.Message{
			{Role: llm.RoleSystem, Content: "You are Remy."},
			{Role: llm.RoleUser, Content: "hi"},
			{Role: llm.RoleAssistant, ToolCalls: []llm.ToolCall{{ID: "c1", Name: "cal.today", Arguments: json.RawMessage(`{"d":1}`)}}},
			{Role: llm.RoleTool, ToolCallID: "c1", Content: "Dentist"},
		},
		Tools: []llm.ToolSpec{{Name: "github.list_prs", Description: "List PRs", InputSchema: json.RawMessage(`{"type":"object"}`)}},
	}
	resp, err := p.Generate(context.Background(), req, func(s string) { streamed = append(streamed, s) })
	if err != nil {
		t.Fatal(err)
	}
	if resp.Message.Content != "Hello" || resp.Message.Role != llm.RoleAssistant || strings.Join(streamed, "|") != "Hel|lo" {
		t.Errorf("content %q streamed %v", resp.Message.Content, streamed)
	}
	if resp.Usage != (llm.Usage{InputTokens: 12, OutputTokens: 2}) {
		t.Errorf("usage %+v", resp.Usage)
	}

	if got.header.Get("Authorization") != "Bearer "+key || got.header.Get("X-Title") != "Remy" {
		t.Errorf("headers %v", got.header)
	}
	if strings.Contains(got.raw, key) {
		t.Error("the key was put in the request body, where a model could see it")
	}
	if got.body["model"] != "m1" || got.body["stream"] != true || got.body["max_tokens"] != float64(50) {
		t.Errorf("body %s", got.raw)
	}
	msgs := got.body["messages"].([]any)
	asst := msgs[2].(map[string]any)
	fn := asst["tool_calls"].([]any)[0].(map[string]any)["function"].(map[string]any)
	if asst["content"] != nil || fn["name"] != "cal-today" || fn["arguments"] != `{"d":1}` {
		t.Errorf("assistant message %v", asst)
	}
	if tm := msgs[3].(map[string]any); tm["role"] != "tool" || tm["tool_call_id"] != "c1" || tm["content"] != "Dentist" {
		t.Errorf("tool message %v", tm)
	}
	tool := got.body["tools"].([]any)[0].(map[string]any)
	if tool["type"] != "function" || tool["function"].(map[string]any)["name"] != "github-list_prs" {
		t.Errorf("tool %v", tool)
	}
}

func TestToolCallsArriveInPieces(t *testing.T) {
	p := serve(t, nil, 200, sse(
		`{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"a","type":"function","function":{"name":"github-list_prs","arguments":"{\"re"}}]}}]}`,
		`{"choices":[{"delta":{"tool_calls":[{"index":1,"id":"b","function":{"name":"cal-today","arguments":""}}]}}]}`,
		`{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"po\":\"x\"}"}}]}}]}`,
		`{"choices":[{"delta":{"tool_calls":[{"index":2,"function":{"name":"notes-add","arguments":"{broken"}}]}}]}`,
		`[DONE]`))
	resp, err := p.Generate(context.Background(), llm.Request{Model: "m1"}, nil)
	if err != nil {
		t.Fatal(err)
	}
	calls := resp.Message.ToolCalls
	if len(calls) != 3 {
		t.Fatalf("calls %+v", calls)
	}
	if calls[0].ID != "a" || calls[0].Name != "github.list_prs" || string(calls[0].Arguments) != `{"repo":"x"}` {
		t.Errorf("first %+v", calls[0])
	}
	if calls[1].Name != "cal.today" || string(calls[1].Arguments) != `{}` {
		t.Errorf("second %+v", calls[1])
	}
	if calls[2].ID != "call_2" || !json.Valid(calls[2].Arguments) || string(calls[2].Arguments) == `{broken` {
		t.Errorf("broken arguments must still be storable: %s", calls[2].Arguments)
	}
	if _, err := json.Marshal(resp.Message); err != nil {
		t.Errorf("message cannot be saved: %v", err)
	}
}

func TestErrorsNeverCarryTheServersWords(t *testing.T) {
	leak := `{"error":{"message":"Incorrect API key provided: ` + key + `"}}`
	cases := []struct {
		status int
		reply  string
		want   error
	}{
		{401, leak, provider.ErrAuth},
		{403, leak, provider.ErrAuth},
		{429, leak, provider.ErrRateLimited},
		{500, leak, provider.ErrUnavailable},
		{400, leak, provider.ErrRejected},
		{404, leak, provider.ErrRejected},
		{200, "data: {not json}\n\n", provider.ErrBadReply},
		{200, sse(`{"choices":[{"delta":{"content":"cut off"}}]}`), provider.ErrBadReply},
		{200, sse(`{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{}"}}]}}]}`, `[DONE]`), provider.ErrBadReply},
		{200, sse(`{"choices":[{"delta":{"content":"`+strings.Repeat("x", provider.MaxLineBytes)+`"}}]}`, `[DONE]`), provider.ErrBadReply},
	}
	for _, c := range cases {
		p := serve(t, nil, c.status, c.reply)
		_, err := p.Generate(context.Background(), llm.Request{Model: "m1"}, nil)
		if !errors.Is(err, c.want) {
			t.Errorf("%d %.30q: got %v want %v", c.status, c.reply, err, c.want)
		}
		if err != nil && strings.Contains(err.Error(), "sk-") {
			t.Errorf("%d: the error text leaks the key: %v", c.status, err)
		}
	}
	p := serve(t, nil, 200, "")
	if text := fmt.Sprintf("%v %+v %s", p, p, p); strings.Contains(text, key) {
		t.Errorf("printing the provider leaks the key: %s", text)
	}
}

func TestTheKeyDoesNotFollowARedirect(t *testing.T) {
	var elsewhere capture
	other := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		elsewhere.header = r.Header.Clone()
		io.WriteString(w, sse(`[DONE]`))
	}))
	defer other.Close()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, other.URL+"/v1/chat/completions", http.StatusTemporaryRedirect)
	}))
	defer srv.Close()

	for _, client := range []*http.Client{nil, {}} {
		p, err := New(Config{Name: "c", BaseURL: srv.URL + "/v1", APIKey: key, Models: models, Client: client})
		if err != nil {
			t.Fatal(err)
		}
		if _, err := p.Generate(context.Background(), llm.Request{Model: "m1"}, nil); !errors.Is(err, provider.ErrUnavailable) {
			t.Errorf("redirect: got %v", err)
		}
		if elsewhere.header != nil {
			t.Fatalf("the request followed a redirect and sent: %v", elsewhere.header.Get("Authorization"))
		}
	}
}

func TestAddressRules(t *testing.T) {
	ok := []string{"https://api.openai.com/v1", "https://openrouter.ai/api/v1/", "http://localhost:8080/v1", "http://127.0.0.1:1234", "http://[::1]:8080/v1"}
	bad := []string{"http://api.example.com/v1", "http://192.168.1.5:8080/v1", "ftp://x/v1", "https://user:pw@x.com/v1", "https://x.com/v1?key=abc", "", "not a url", "https:///v1"}
	for _, u := range ok {
		if _, err := New(Config{Name: "p", BaseURL: u}); err != nil {
			t.Errorf("%s should be accepted: %v", u, err)
		}
	}
	for _, u := range bad {
		if _, err := New(Config{Name: "p", BaseURL: u}); !errors.Is(err, provider.ErrConfig) {
			t.Errorf("%q should be refused, got %v", u, err)
		}
	}
	if _, err := New(Config{Name: "a/b", BaseURL: ok[0]}); !errors.Is(err, provider.ErrConfig) {
		t.Error("a name with a slash would break model references")
	}
	if _, err := New(Config{Name: "p", BaseURL: ok[0], Headers: map[string]string{"authorization": "x"}}); !errors.Is(err, provider.ErrConfig) {
		t.Error("extra headers must not replace the key header")
	}
}

func TestCancelAndUnreachable(t *testing.T) {
	block := make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(200)
		io.WriteString(w, sse(`{"choices":[{"delta":{"content":"a"}}]}`))
		w.(http.Flusher).Flush()
		select {
		case <-block:
		case <-r.Context().Done():
		}
	}))
	defer srv.Close()
	defer close(block)
	p, _ := New(Config{Name: "c", BaseURL: srv.URL, Models: models})
	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(50*time.Millisecond, cancel)
	if _, err := p.Generate(ctx, llm.Request{Model: "m1"}, nil); !errors.Is(err, context.Canceled) {
		t.Errorf("cancel: %v", err)
	}

	dead, _ := New(Config{Name: "c", BaseURL: "http://127.0.0.1:1", Models: models})
	if _, err := dead.Generate(context.Background(), llm.Request{Model: "m1"}, nil); !errors.Is(err, provider.ErrUnavailable) {
		t.Errorf("unreachable: %v", err)
	}
}

func TestWorksThroughTheRouter(t *testing.T) {
	var got capture
	p := serve(t, &got, 200, sse(`{"choices":[{"delta":{"content":"ok"}}]}`, `[DONE]`))
	r := llm.NewRouter()
	r.Connect(p)
	if err := r.SetDefault("custom/m1"); err != nil {
		t.Fatal(err)
	}
	if err := r.SetDefault("custom/unknown"); !errors.Is(err, llm.ErrUnknownModel) {
		t.Errorf("unknown model: %v", err)
	}
	resp, err := r.Generate(context.Background(), "chat", llm.Request{Messages: []llm.Message{{Role: llm.RoleUser, Content: "hi"}}}, nil)
	if err != nil || resp.Message.Content != "ok" || got.body["model"] != "m1" {
		t.Errorf("%v %q %v", err, resp.Message.Content, got.body["model"])
	}

	p2, _ := New(Config{Name: "new", BaseURL: "http://localhost:1", NewTokenField: true})
	b, _ := p2.body(llm.Request{Model: "x", MaxTokens: 9})
	if !strings.Contains(string(b), `"max_completion_tokens":9`) || strings.Contains(string(b), `"max_tokens"`) {
		t.Errorf("token field: %s", b)
	}
}
