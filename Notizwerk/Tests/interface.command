#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
sed 's/@main struct Notizwerk/struct Notizwerk/' Sources/Notizwerk/UI.swift > ../../work/InterfaceUI.swift
src=()
for f in Sources/Notizwerk/*.swift; do
  if [[ "$f" != Sources/Notizwerk/UI.swift ]]; then src+=("$f"); fi
done
swiftc -swift-version 5 -O -num-threads 8 -parse-as-library "${src[@]}" ../../work/InterfaceUI.swift Tests/Interface.swift -o ../../work/InterfaceTest
# Settings are stored per program name, so each part needs its own.
jobs=()
for n in 1 2 3 4; do
  cp ../../work/InterfaceTest ../../work/InterfaceTest$n
  ../../work/InterfaceTest$n "${1:-../../work/Ansichten}" $n & jobs+=($!)
done
for j in "${jobs[@]}"; do wait "$j"; done
