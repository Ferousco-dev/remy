// Package permission decides whether a tool call may run. Nothing is allowed
// until the person grants it, and read and write are granted apart.
package permission

import (
	"sync"

	"remy/core/tool"
)

type Decision int

const (
	Deny Decision = iota
	Ask
	Allow
)

func (d Decision) String() string {
	return [...]string{"deny", "ask", "allow"}[d]
}

type Grant struct {
	Read  bool
	Write bool
}

type Store interface {
	Grant(toolName string) (Grant, bool, error)
	SetGrant(toolName string, g Grant) error
	// Revoke removes the grant for a tool, or for every tool under a prefix.
	Revoke(prefix string) error
}

type Manager struct{ store Store }

func NewManager(store Store) *Manager { return &Manager{store: store} }

func (m *Manager) SetGrant(toolName string, g Grant) error { return m.store.SetGrant(toolName, g) }
func (m *Manager) Revoke(prefix string) error              { return m.store.Revoke(prefix) }

// Decide is the single rule for every call. tainted means text from outside
// the device is already in the conversation, so a write could be someone
// else's idea and the person must see it first.
func (m *Manager) Decide(spec tool.Spec, tainted bool) (Decision, error) {
	g, ok, err := m.store.Grant(spec.Name)
	if err != nil || !ok {
		return Deny, err
	}
	switch spec.Access {
	case tool.Read:
		if !g.Read {
			return Deny, nil
		}
	case tool.Write:
		if !g.Write {
			return Deny, nil
		}
		if tainted {
			return Ask, nil
		}
	default:
		return Deny, nil
	}
	if spec.Sensitive {
		return Ask, nil
	}
	return Allow, nil
}

// Usable reports whether the model should be told the tool exists.
func (m *Manager) Usable(spec tool.Spec) bool {
	d, err := m.Decide(spec, false)
	return err == nil && d != Deny
}

type MemoryStore struct {
	mu     sync.RWMutex
	grants map[string]Grant
}

func NewMemoryStore() *MemoryStore { return &MemoryStore{grants: map[string]Grant{}} }

func (s *MemoryStore) Grant(name string) (Grant, bool, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	g, ok := s.grants[name]
	return g, ok, nil
}

func (s *MemoryStore) SetGrant(name string, g Grant) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.grants[name] = g
	return nil
}

func (s *MemoryStore) Revoke(prefix string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	for name := range s.grants {
		if tool.Under(name, prefix) {
			delete(s.grants, name)
		}
	}
	return nil
}
