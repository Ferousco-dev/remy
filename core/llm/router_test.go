package llm_test

import (
	"context"
	"encoding/json"
	"errors"
	"testing"

	"remy/core/llm"
	"remy/core/llm/llmtest"
)

func TestRouter(t *testing.T) {
	r := llm.NewRouter()
	if _, _, _, err := r.Resolve("chat"); !errors.Is(err, llm.ErrNoModel) {
		t.Fatalf("empty router: %v", err)
	}
	local := llmtest.New("local")
	local.Models["tiny"] = llm.Capabilities{Local: true}
	cloud := llmtest.New("cloud")
	r.Connect(local)
	r.Connect(cloud)

	if err := r.SetDefault("nobody/test"); !errors.Is(err, llm.ErrUnknownProvider) {
		t.Errorf("unknown provider: %v", err)
	}
	if err := r.SetDefault("local/missing"); !errors.Is(err, llm.ErrUnknownModel) {
		t.Errorf("unknown model: %v", err)
	}
	if err := r.SetDefault("local"); !errors.Is(err, llm.ErrNoModel) {
		t.Errorf("bad ref: %v", err)
	}
	if err := r.SetDefault("local/test"); err != nil {
		t.Fatal(err)
	}
	if err := r.SetForPurpose("summary", "cloud/test"); err != nil {
		t.Fatal(err)
	}

	if p, _, _, _ := r.Resolve("chat"); p.Name() != "local" {
		t.Errorf("chat should use the default, got %s", p.Name())
	}
	if p, _, _, _ := r.Resolve("summary"); p.Name() != "cloud" {
		t.Errorf("summary should use cloud, got %s", p.Name())
	}

	r.Disconnect("cloud")
	if p, _, _, _ := r.Resolve("summary"); p.Name() != "local" {
		t.Errorf("after disconnect summary should fall back, got %s", p.Name())
	}
	r.Disconnect("local")
	if _, _, _, err := r.Resolve("chat"); !errors.Is(err, llm.ErrNoModel) {
		t.Errorf("after disconnecting the default: %v", err)
	}
}

func TestRouterHidesToolsFromModelsThatCannotCallThem(t *testing.T) {
	r := llm.NewRouter()
	f := llmtest.New("local").Script(llm.Message{Content: "a"}, llm.Message{Content: "b"})
	f.Models["tiny"] = llm.Capabilities{Local: true}
	r.Connect(f)
	tools := []llm.ToolSpec{{Name: "x", InputSchema: json.RawMessage(`{}`)}}

	r.SetDefault("local/tiny")
	r.Generate(context.Background(), "chat", llm.Request{Tools: tools}, nil)
	r.SetDefault("local/test")
	r.Generate(context.Background(), "chat", llm.Request{Tools: tools}, nil)

	if len(f.Requests[0].Tools) != 0 || f.Requests[0].Model != "tiny" {
		t.Errorf("tiny got tools: %+v", f.Requests[0])
	}
	if len(f.Requests[1].Tools) != 1 {
		t.Errorf("capable model lost its tools")
	}
}
