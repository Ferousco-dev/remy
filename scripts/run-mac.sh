#!/bin/sh
# Builds Remy as a Mac app with the Go core inside and opens it. This is the
# only place the whole app (screens, core and keychain) runs today.
# Usage: scripts/run-mac.sh [--no-open]
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/scripts/build-core.sh" host
cd "$root/app"
flutter build macos --debug --no-pub
app="$root/app/build/macos/Build/Products/Debug/remy.app"
cp "$root/build/host/libremy.dylib" "$app/Contents/Frameworks/libremy.dylib"
# The app is sandboxed, so the core must be signed the same way it is.
codesign --force --sign - "$app/Contents/Frameworks/libremy.dylib"
codesign --force --sign - --entitlements "$root/app/macos/Runner/DebugProfile.entitlements" "$app"
[ "${1:-}" = "--no-open" ] || open "$app"
