#!/bin/sh
# Checks the ranking on a Mac, without a simulator.
set -e
cd "$(dirname "$0")/.."
out=$(mktemp -d)
xcrun swiftc -parse-as-library WeighIt/Models.swift scripts/check-ranking.swift -o "$out/check"
"$out/check"
