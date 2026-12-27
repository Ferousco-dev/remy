#!/bin/sh
# Builds the Go core as a library. Usage: scripts/build-core.sh host|android
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
export GOPROXY=off CGO_ENABLED=1
cd "$root/core"

case "${1:-host}" in
host)
  mkdir -p "$root/build/host"
  go build -buildmode=c-shared -o "$root/build/host/libremy.dylib" ./cmd/libremy
  ;;
android)
  sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
  ndk="$(ls -d "$sdk"/ndk/*/ | sort -V | tail -1)"
  bin="$(ls -d "$ndk"toolchains/llvm/prebuilt/*/bin | head -1)"
  for pair in arm64:aarch64:arm64-v8a amd64:x86_64:x86_64; do
    goarch="${pair%%:*}"; rest="${pair#*:}"; triple="${rest%%:*}"; abi="${rest#*:}"
    out="$root/app/android/app/src/main/jniLibs/$abi"
    mkdir -p "$out"
    GOOS=android GOARCH="$goarch" CC="$bin/${triple}-linux-android24-clang" \
      go build -buildmode=c-shared -ldflags="-s -w" -o "$out/libremy.so" ./cmd/libremy
    rm -f "$out/libremy.h"
  done
  ;;
*)
  echo "usage: $0 host|android"; exit 2 ;;
esac
