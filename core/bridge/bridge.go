// Package bridge is the one door between the app and the core. The app sends a
// JSON request and gets a JSON reply; nothing else crosses.
package bridge

import (
	"encoding/json"
	"runtime"
)

const (
	Version         = "0.1.0"
	MaxRequestBytes = 1 << 20
)

type request struct {
	Method string          `json:"method"`
	Params json.RawMessage `json:"params"`
}

// Reply follows the project's error shape: a machine code and a plain sentence.
type Reply struct {
	OK      bool   `json:"ok"`
	Result  any    `json:"result,omitempty"`
	Error   string `json:"error,omitempty"`
	Message string `json:"message,omitempty"`
}

type Info struct {
	Version  string `json:"version"`
	Platform string `json:"platform"`
}

func fail(code, message string) Reply { return Reply{Error: code, Message: message} }

var methods = map[string]func(json.RawMessage) Reply{
	"core.info": func(json.RawMessage) Reply {
		return Reply{OK: true, Result: Info{Version: Version, Platform: runtime.GOOS + "/" + runtime.GOARCH}}
	},
}

// Handle never panics and never returns a raw error to the app.
func Handle(raw []byte) (out []byte) {
	defer func() {
		if recover() != nil {
			out = encode(fail("internal", "Something went wrong inside Remy. Please try again."))
		}
	}()
	if len(raw) > MaxRequestBytes {
		return encode(fail("too_large", "That request was too big to handle."))
	}
	var req request
	if err := json.Unmarshal(raw, &req); err != nil {
		return encode(fail("bad_request", "The request could not be read."))
	}
	method, ok := methods[req.Method]
	if !ok {
		return encode(fail("unknown_method", "This version of Remy does not know how to do that."))
	}
	return encode(method(req.Params))
}

func encode(r Reply) []byte {
	b, err := json.Marshal(r)
	if err != nil {
		return []byte(`{"ok":false,"error":"internal","message":"Something went wrong inside Remy. Please try again."}`)
	}
	return b
}
