package task

import (
	"context"
	"encoding/json"
	"errors"
	"testing"

	"remy/core/permission"
	"remy/core/runner"
	"remy/core/tool"
)

type bench struct {
	*Engine
	store  *MemoryStore
	ran    map[string]int
	fail   map[string]bool
	onRun  func(name string)
	asked  int
	answer bool
}

func (b *bench) Confirm(context.Context, runner.ConfirmRequest) (bool, error) {
	b.asked++
	return b.answer, nil
}

func newBench(t *testing.T) *bench {
	t.Helper()
	b := &bench{store: NewMemoryStore(), ran: map[string]int{}, fail: map[string]bool{}, answer: true}
	tools := tool.NewRegistry()
	perms := permission.NewManager(permission.NewMemoryStore())
	run := runner.New(tools, perms)
	run.ReadRetries = 0
	run.Confirm = b
	b.Engine = NewEngine(run, tools, b.store)

	add := func(spec tool.Spec, g permission.Grant) {
		spec.Description, spec.InputSchema = "test", json.RawMessage(`{"type":"object"}`)
		err := tools.Register(spec, func(context.Context, json.RawMessage) (tool.Result, error) {
			b.ran[spec.Name]++
			if b.onRun != nil {
				b.onRun(spec.Name)
			}
			if b.fail[spec.Name] {
				return tool.Result{}, errors.New("x")
			}
			return tool.Result{Content: spec.Name + " ok"}, nil
		})
		if err != nil {
			t.Fatal(err)
		}
		perms.SetGrant(spec.Name, g)
	}
	add(tool.Spec{Name: "github.prs", External: true}, permission.Grant{Read: true})
	add(tool.Spec{Name: "notes.read"}, permission.Grant{Read: true})
	add(tool.Spec{Name: "remind.add", Access: tool.Write}, permission.Grant{Write: true})
	return b
}

func steps(names ...string) []Step {
	var out []Step
	for _, n := range names {
		out = append(out, Step{Tool: n, Args: json.RawMessage(`{}`)})
	}
	return out
}

func TestRunToTheEnd(t *testing.T) {
	b := newBench(t)
	b.Create("t1", "PR check", steps("notes.read", "remind.add"))
	got, err := b.Run(context.Background(), "t1")
	if err != nil || got.Status != Done || got.Steps[0].Output != "notes.read ok" || got.Steps[1].Status != Done {
		t.Fatalf("%+v %v", got, err)
	}
	saved, _, _ := b.store.Load("t1")
	if saved.Status != Done || saved.Updated.IsZero() {
		t.Errorf("not saved: %+v", saved)
	}
	b.Run(context.Background(), "t1")
	if b.ran["notes.read"] != 1 || b.ran["remind.add"] != 1 {
		t.Errorf("a finished task ran again: %v", b.ran)
	}
	if _, err := b.Run(context.Background(), "missing"); !errors.Is(err, ErrNotFound) {
		t.Errorf("missing: %v", err)
	}
}

func TestFailThenResumeSkipsFinishedSteps(t *testing.T) {
	b := newBench(t)
	b.Create("t1", "x", steps("notes.read", "github.prs", "notes.read"))
	b.fail["github.prs"] = true
	got, err := b.Run(context.Background(), "t1")
	if !errors.Is(err, ErrStepFailed) || got.Status != Failed || got.Steps[1].Status != Failed || got.Steps[2].Status != Pending {
		t.Fatalf("%+v %v", got, err)
	}
	b.fail["github.prs"] = false
	got, err = b.Run(context.Background(), "t1")
	if err != nil || got.Status != Done || b.ran["notes.read"] != 2 || b.ran["github.prs"] != 2 {
		t.Errorf("resume: %+v %v ran=%v", got.Status, err, b.ran)
	}
}

func TestOutsideTextInATaskMakesLaterWritesAsk(t *testing.T) {
	b := newBench(t)
	b.answer = false
	b.Create("t1", "x", steps("remind.add", "github.prs", "remind.add"))
	got, err := b.Run(context.Background(), "t1")
	if !errors.Is(err, ErrStepFailed) || b.asked != 1 || b.ran["remind.add"] != 1 || !got.Tainted || got.Steps[2].Outcome != runner.Declined {
		t.Errorf("asked %d ran %v tainted %v outcome %s err %v", b.asked, b.ran, got.Tainted, got.Steps[2].Outcome, err)
	}
}

func TestCancelKeepsACheckpoint(t *testing.T) {
	b := newBench(t)
	b.Create("t1", "x", steps("notes.read", "notes.read", "remind.add"))
	ctx, cancel := context.WithCancel(context.Background())
	b.onRun = func(string) {
		if b.ran["notes.read"] == 1 {
			cancel()
		}
	}
	got, err := b.Run(ctx, "t1")
	if !errors.Is(err, context.Canceled) || got.Status != Cancelled || got.Steps[1].Status == Done {
		t.Fatalf("%+v %v", got, err)
	}
	b.onRun = nil
	got, err = b.Run(context.Background(), "t1")
	if err != nil || got.Status != Done || b.ran["remind.add"] != 1 {
		t.Errorf("resume after cancel: %s %v %v", got.Status, err, b.ran)
	}
}

func TestAnInterruptedWriteIsNeverRunAgainOnItsOwn(t *testing.T) {
	b := newBench(t)
	b.Create("t1", "x", steps("notes.read", "remind.add"))
	crashed, _, _ := b.store.Load("t1")
	crashed.Steps[0].Status, crashed.Steps[1].Status, crashed.Status = Done, Running, Running
	b.store.Save(crashed)

	for i := 0; i < 2; i++ {
		got, err := b.Run(context.Background(), "t1")
		if !errors.Is(err, ErrNeedsReview) || got.Status != NeedsReview {
			t.Fatalf("run %d: %s %v", i, got.Status, err)
		}
	}
	if b.ran["remind.add"] != 0 {
		t.Fatalf("the write ran again %d times", b.ran["remind.add"])
	}

	b.Review("t1", false)
	if got, err := b.Run(context.Background(), "t1"); err != nil || got.Status != Done || b.ran["remind.add"] != 1 {
		t.Errorf("after the person said it had not happened: %s %v", got.Status, err)
	}

	b.Create("t2", "x", steps("remind.add"))
	b.fail["remind.add"] = true
	if got, err := b.Run(context.Background(), "t2"); !errors.Is(err, ErrNeedsReview) || got.Steps[0].Status != NeedsReview {
		t.Errorf("a write that broke part-way: %+v %v", got.Steps[0], err)
	}
	b.Review("t2", true)
	if got, _ := b.Run(context.Background(), "t2"); got.Status != Done || b.ran["remind.add"] != 2 {
		t.Errorf("after the person said it happened: %s ran=%d", got.Status, b.ran["remind.add"])
	}
}

func TestAnInterruptedReadRunsAgain(t *testing.T) {
	b := newBench(t)
	b.Create("t1", "x", steps("notes.read"))
	crashed, _, _ := b.store.Load("t1")
	crashed.Steps[0].Status, crashed.Status = Running, Running
	b.store.Save(crashed)
	if got, err := b.Run(context.Background(), "t1"); err != nil || got.Status != Done || b.ran["notes.read"] != 1 {
		t.Errorf("%s %v", got.Status, err)
	}
}
