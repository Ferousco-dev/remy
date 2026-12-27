// Package task runs a list of tool steps one after another, saving a
// checkpoint around each step so a task survives the app being stopped.
package task

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sync"
	"time"

	"remy/core/runner"
	"remy/core/tool"
)

type Status string

const (
	Pending   Status = "pending"
	Running   Status = "running"
	Done      Status = "done"
	Failed    Status = "failed"
	Cancelled Status = "cancelled"
	// NeedsReview means a write was cut off part-way. Nobody knows whether it
	// happened, so the person decides; it is never run again on its own.
	NeedsReview Status = "needs_review"
)

type Step struct {
	Tool    string          `json:"tool"`
	Args    json.RawMessage `json:"args"`
	Status  Status          `json:"status"`
	Outcome runner.Outcome  `json:"outcome,omitempty"`
	Output  string          `json:"output,omitempty"`
}

type Task struct {
	ID      string    `json:"id"`
	Title   string    `json:"title"`
	Steps   []Step    `json:"steps"`
	Status  Status    `json:"status"`
	Tainted bool      `json:"tainted"`
	Updated time.Time `json:"updated"`
}

type Store interface {
	Save(t Task) error
	Load(id string) (Task, bool, error)
}

var (
	ErrNotFound    = errors.New("task: not found")
	ErrNeedsReview = errors.New("task: a write was interrupted and needs the person to look")
	ErrStepFailed  = errors.New("task: a step did not finish")
)

type Engine struct {
	Runner *runner.Runner
	Tools  *tool.Registry
	Store  Store
	Now    func() time.Time
}

func NewEngine(r *runner.Runner, tools *tool.Registry, store Store) *Engine {
	return &Engine{Runner: r, Tools: tools, Store: store, Now: time.Now}
}

func (e *Engine) Create(id, title string, steps []Step) (Task, error) {
	for i := range steps {
		steps[i].Status = Pending
		steps[i].Outcome, steps[i].Output = "", ""
	}
	t := Task{ID: id, Title: title, Steps: steps, Status: Pending}
	return t, e.save(&t)
}

// Run starts a task or carries on from its last checkpoint. Finished steps are
// not run again.
func (e *Engine) Run(ctx context.Context, id string) (Task, error) {
	t, ok, err := e.Store.Load(id)
	if err != nil {
		return Task{}, err
	}
	if !ok {
		return Task{}, ErrNotFound
	}
	if t.Status == Done {
		return t, nil
	}
	if t.Status == NeedsReview {
		return t, ErrNeedsReview
	}

	for i := range t.Steps {
		step := &t.Steps[i]
		if step.Status == Done {
			continue
		}
		if step.Status == Running && !e.safeToRepeat(step.Tool) {
			step.Status, t.Status = NeedsReview, NeedsReview
			return t, errors.Join(ErrNeedsReview, e.save(&t))
		}
		if ctx.Err() != nil {
			t.Status = Cancelled
			return t, errors.Join(ctx.Err(), e.save(&t))
		}

		step.Status, t.Status = Running, Running
		if err := e.save(&t); err != nil {
			return t, err
		}
		res := e.Runner.Run(ctx, runner.Call{Name: step.Tool, Args: step.Args, Tainted: t.Tainted})
		step.Outcome = res.Outcome

		switch res.Outcome {
		case runner.OK:
			step.Status, step.Output = Done, res.Content
			t.Tainted = t.Tainted || res.External
			if err := e.save(&t); err != nil {
				return t, err
			}
		default:
			if res.Started && !e.safeToRepeat(step.Tool) {
				step.Status, t.Status = NeedsReview, NeedsReview
				return t, errors.Join(ErrNeedsReview, e.save(&t))
			}
			if res.Outcome == runner.Cancelled {
				step.Status, t.Status = Pending, Cancelled
				return t, errors.Join(context.Cause(ctx), e.save(&t))
			}
			step.Status, t.Status = Failed, Failed
			return t, errors.Join(fmt.Errorf("%w: step %d (%s)", ErrStepFailed, i+1, res.Outcome), e.save(&t))
		}
	}
	t.Status = Done
	return t, e.save(&t)
}

// Review records the person's answer about a step that needs review: happened
// marks it done, otherwise it is queued to run again.
func (e *Engine) Review(id string, happened bool) (Task, error) {
	t, ok, err := e.Store.Load(id)
	if err != nil {
		return Task{}, err
	}
	if !ok {
		return Task{}, ErrNotFound
	}
	for i := range t.Steps {
		if t.Steps[i].Status == NeedsReview {
			t.Steps[i].Status = Pending
			if happened {
				t.Steps[i].Status = Done
			}
			t.Status = Pending
		}
	}
	return t, e.save(&t)
}

func (e *Engine) safeToRepeat(name string) bool {
	t, ok := e.Tools.Get(name)
	return ok && t.Access == tool.Read
}

func (e *Engine) save(t *Task) error {
	t.Updated = e.Now()
	return e.Store.Save(*t)
}

type MemoryStore struct {
	mu    sync.Mutex
	tasks map[string][]byte
}

func NewMemoryStore() *MemoryStore { return &MemoryStore{tasks: map[string][]byte{}} }

func (s *MemoryStore) Save(t Task) error {
	b, err := json.Marshal(t)
	if err != nil {
		return err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.tasks[t.ID] = b
	return nil
}

func (s *MemoryStore) Load(id string) (Task, bool, error) {
	s.mu.Lock()
	b, ok := s.tasks[id]
	s.mu.Unlock()
	if !ok {
		return Task{}, false, nil
	}
	var t Task
	return t, true, json.Unmarshal(b, &t)
}
