package permission

import (
	"testing"

	"remy/core/tool"
)

func TestDecide(t *testing.T) {
	m := NewManager(NewMemoryStore())
	read := tool.Spec{Name: "cal.list", Access: tool.Read}
	write := tool.Spec{Name: "cal.add", Access: tool.Write}
	secret := tool.Spec{Name: "sms.read", Access: tool.Read, Sensitive: true}

	check := func(name string, spec tool.Spec, tainted bool, want Decision) {
		t.Helper()
		got, err := m.Decide(spec, tainted)
		if err != nil || got != want {
			t.Errorf("%s: got %v (%v), want %v", name, got, err, want)
		}
	}

	check("nothing granted, read", read, false, Deny)
	check("nothing granted, write", write, false, Deny)

	m.SetGrant("cal.list", Grant{Read: true})
	m.SetGrant("cal.add", Grant{Read: true})
	check("read granted", read, false, Allow)
	check("read grant does not cover write", write, false, Deny)

	m.SetGrant("cal.add", Grant{Write: true})
	check("write granted", write, false, Allow)
	check("write after outside text asks", write, true, Ask)
	check("read after outside text is fine", read, true, Allow)

	m.SetGrant("cal.list", Grant{Write: true})
	check("write grant does not cover read", read, false, Deny)

	m.SetGrant("sms.read", Grant{Read: true})
	check("sensitive always asks", secret, false, Ask)

	check("unknown access", tool.Spec{Name: "cal.add", Access: 9}, false, Deny)

	m.SetGrant("calendar.x", Grant{Read: true})
	m.Revoke("cal")
	check("revoked by prefix", write, false, Deny)
	if !m.Usable(tool.Spec{Name: "calendar.x"}) {
		t.Error("revoking cal must not touch calendar.x")
	}
	if m.Usable(read) {
		t.Error("revoked tool must not be shown to the model")
	}
}
