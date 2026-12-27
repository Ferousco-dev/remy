package bridge

import (
	"encoding/json"
	"strings"
	"testing"
)

func call(t *testing.T, raw string) Reply {
	t.Helper()
	var r Reply
	if err := json.Unmarshal(Handle([]byte(raw)), &r); err != nil {
		t.Fatalf("reply is not JSON: %v", err)
	}
	return r
}

func TestInfo(t *testing.T) {
	r := call(t, `{"method":"core.info"}`)
	info, _ := r.Result.(map[string]any)
	if !r.OK || info["version"] != Version || !strings.Contains(info["platform"].(string), "/") {
		t.Errorf("%+v", r)
	}
}

func TestBadRequestsGetPlainErrors(t *testing.T) {
	cases := map[string]string{
		`not json`:                "bad_request",
		``:                        "bad_request",
		`{"method":"shell.exec"}`: "unknown_method",
		`{"method":""}`:           "unknown_method",
		`{"method":"` + strings.Repeat("x", MaxRequestBytes) + `"}`: "too_large",
	}
	for raw, want := range cases {
		r := call(t, raw)
		if r.OK || r.Error != want || r.Message == "" || strings.ContainsAny(r.Message, "{}/\\") {
			t.Errorf("%.30q: got %+v, want %s with a plain message", raw, r, want)
		}
	}
}

func TestAPanicIsMasked(t *testing.T) {
	methods["test.panic"] = func(json.RawMessage) Reply { panic("secret detail /data/remy.db") }
	defer delete(methods, "test.panic")
	r := call(t, `{"method":"test.panic"}`)
	if r.OK || r.Error != "internal" || strings.Contains(r.Message, "secret") {
		t.Errorf("%+v", r)
	}
}
