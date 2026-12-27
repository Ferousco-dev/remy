#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export GOPROXY=off

fail=0
cd core
unformatted=$(gofmt -l .)
if [ -n "$unformatted" ]; then echo "gofmt needed:"; echo "$unformatted"; fail=1; fi
go vet ./... || fail=1
go test -race -count=1 ./... || fail=1
cd ..

if grep -rnE --include='*.go' '"os/exec"|"plugin"|"unsafe"' core | grep -v '^core/cmd/libremy/main.go:.*"unsafe"'; then
  echo "banned import in core (AGENT-1): the core never runs commands or loads code"; fail=1
fi

if grep -rnE 'Color\(0x|[^A-Za-z]Colors\.' app/lib --include='*.dart' | grep -vE '^app/lib/ui/(tokens|overdrive_art|brand_marks)\.dart:'; then
  echo "one-off colour in the app (DESIGN-3): add it to ui/tokens.dart"; fail=1
fi

scripts/build-core.sh host || fail=1
(
  cd app
  dart format --output=none --set-exit-if-changed lib test >/dev/null || { echo "dart format needed in app"; exit 1; }
  flutter analyze --no-pub >/dev/null || { echo "flutter analyze found problems"; exit 1; }
  flutter test --no-pub >/dev/null || { echo "app tests did not pass"; exit 1; }
) || fail=1
if [ -s core/go.sum ] || grep -qE '^require' core/go.mod; then
  echo "core has a dependency; STACK-2 says it must be approved and listed in RULE.md"; fail=1
fi
if git ls-files | grep -nE '(^|/)\.env($|\.)|\.gguf$' | grep -v '\.env\.example$'; then
  echo "secret or model file is tracked"; fail=1
fi
if grep -rnE '(sk-ant-|sk-proj-|AIza[0-9A-Za-z_-]{20,})' --exclude-dir=.git --exclude=check.sh . ; then
  echo "something that looks like an API key is in the tree"; fail=1
fi
exit $fail
