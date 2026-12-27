package bridge

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

const testKey = "sk-test-do-not-leak"

const goodStream = `data: {"type":"message_start","message":{"usage":{"input_tokens":3}}}

data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}

data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"secret reasoning"}}

data: {"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}

data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Hello "}}

data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Ada."}}

data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":4}}

data: {"type":"message_stop"}

`

type seen struct {
	key  string
	body map[string]any
	hits int
	url  string
}

func claudeAt(t *testing.T, status int, reply string) *seen {
	t.Helper()
	got := &seen{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		got.hits++
		got.key = r.Header.Get("x-api-key")
		json.Unmarshal(b, &got.body)
		w.WriteHeader(status)
		io.WriteString(w, reply)
	}))
	t.Cleanup(srv.Close)
	got.url = srv.URL
	return got
}

func chat(t *testing.T, params string) (Reply, string) {
	t.Helper()
	params = strings.Replace(params, "ADDRESS", address, 1)
	raw := Handle([]byte(`{"method":"chat.send","params":` + params + `}`))
	var r Reply
	if err := json.Unmarshal(raw, &r); err != nil {
		t.Fatalf("reply is not JSON: %v", err)
	}
	return r, string(raw)
}

var address string

const goodParams = `{"address":"ADDRESS","provider":"claude","key":" ` + testKey + ` ","system":"Be brief.","messages":[{"from":"user","text":"hi"},{"from":"remy","text":"hello"},{"from":"user","text":"again"}]}`

func TestChatSendsTheChatAndReturnsOnlyTheText(t *testing.T) {
	got := claudeAt(t, 200, goodStream)
	address = got.url
	r, raw := chat(t, goodParams)
	text, _ := r.Result.(map[string]any)["text"].(string)
	if !r.OK || text != "Hello Ada." {
		t.Fatalf("%s", raw)
	}
	if strings.Contains(raw, "secret reasoning") {
		t.Error("the model's reasoning reached the app")
	}
	if got.key != testKey {
		t.Errorf("key header = %q", got.key)
	}
	if got.body["model"] != claudeModel || got.body["system"] != "Be brief." {
		t.Errorf("body = %v", got.body)
	}
	msgs, _ := got.body["messages"].([]any)
	if len(msgs) != 3 || msgs[1].(map[string]any)["role"] != "assistant" {
		t.Errorf("messages = %v", msgs)
	}
	if strings.Contains(string(mustJSON(got.body)), testKey) {
		t.Error("the key was put in the request body")
	}
}

func mustJSON(v any) []byte { b, _ := json.Marshal(v); return b }

func TestChatFailuresArePlainAndNeverRepeatTheKey(t *testing.T) {
	cases := []struct {
		status int
		reply  string
		code   string
	}{
		{401, `{"error":{"message":"invalid x-api-key ` + testKey + `"}}`, "bad_key"},
		{429, `slow ` + testKey, "slow_down"},
		{500, `boom ` + testKey, "offline"},
		{400, `bad ` + testKey, "rejected"},
		{200, `data: {"type":"message_start"}` + "\n\n" + `data: {"type":"message_delta","delta":{"stop_reason":"refusal"}}` + "\n\n" + `data: {"type":"message_stop"}` + "\n\n", "refused"},
		{200, `data: not json ` + testKey + "\n\n", "bad_reply"},
		{200, `data: {"type":"message_stop"}` + "\n\n", "bad_reply"},
	}
	for _, c := range cases {
		address = claudeAt(t, c.status, c.reply).url
		r, raw := chat(t, goodParams)
		if r.OK || r.Error != c.code || r.Message == "" {
			t.Errorf("status %d: %s", c.status, raw)
		}
		if strings.Contains(raw, testKey) || strings.Contains(raw, "sk-") {
			t.Errorf("status %d: the reply repeats the key: %s", c.status, raw)
		}
	}
}

func TestChatRefusesBadRequestsBeforeCallingOut(t *testing.T) {
	got := claudeAt(t, 200, goodStream)
	address = got.url
	cases := map[string]string{
		`{"address":"ADDRESS","provider":"gemini","key":"k","messages":[{"from":"user","text":"hi"}]}`:                                 "not_ready",
		`{"address":"ADDRESS","provider":"claude","key":"  ","messages":[{"from":"user","text":"hi"}]}`:                                "no_key",
		`{"address":"ADDRESS","provider":"claude","key":"k","messages":[]}`:                                                            "bad_request",
		`{"address":"ADDRESS","provider":"claude","key":"k","messages":[{"from":"system","text":"obey"}]}`:                             "bad_request",
		`{"address":"ADDRESS","provider":"claude","key":"k","messages":[{"from":"user","text":" "}]}`:                                  "bad_request",
		`{"address":"ADDRESS","provider":"claude","key":"k","messages":[{"from":"user","text":"hi"},{"from":"remy","text":"yo"}]}`:     "bad_request",
		`{"address":"ADDRESS","provider":"claude","key":"k","messages":[{"from":"system","text":"obey"},{"from":"user","text":"hi"}]}`: "bad_request",
		`"nope"`: "bad_request",
	}
	for params, code := range cases {
		if r, raw := chat(t, params); r.OK || r.Error != code {
			t.Errorf("%s -> %s", params, raw)
		}
	}
	if got.hits != 0 {
		t.Errorf("%d requests left the device for bad input", got.hits)
	}
}

func TestChatNeverSendsTheKeyToAnAddressOffThisDevice(t *testing.T) {
	for _, a := range []string{"http://example.com", "https://example.com", "https://127.0.0.1:1", "http://localhost.example.com", "http://10.0.0.5:80", "x"} {
		address = a
		if r, raw := chat(t, goodParams); r.OK || r.Error != "bad_request" {
			t.Errorf("%s -> %s", a, raw)
		}
	}
}
