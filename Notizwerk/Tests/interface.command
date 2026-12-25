#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
sed 's/@main struct Notizwerk/struct Notizwerk/' Sources/Notizwerk/UI.swift > ../../work/InterfaceUI.swift
src=()
for f in Sources/Notizwerk/*.swift; do
  if [[ "$f" != Sources/Notizwerk/UI.swift ]]; then src+=("$f"); fi
done
swiftc -swift-version 5 -O -parse-as-library "${src[@]}" ../../work/InterfaceUI.swift Tests/Interface.swift -o ../../work/InterfaceTest
../../work/InterfaceTest "${1:-../../work/Ansichten}"
