#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sources=()
for file in Sources/*.swift; do
  [[ "$file" == "Sources/App.swift" ]] || sources+=("$file")
done
swiftc -O -warnings-as-errors -D DNAENGINE_CHECKS -parse-as-library \
  -target "$(uname -m)-apple-macos14.0" -lz \
  "${sources[@]}" Tools/PrivateSessionCheck.swift -o "$work/check"
"$work/check"
