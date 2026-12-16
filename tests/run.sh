#!/usr/bin/env bash
# Runs the pure-Luau unit tests outside Roblox. Needs the `luau` CLI
# (https://github.com/luau-lang/luau/releases) on PATH or in $LUAU.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Roblox resolves `script.Parent.X`; the CLI resolves string paths.
for f in "$root"/src/shared/Chug/*.luau; do
	sed -E 's/require\(script\.Parent\.([A-Za-z]+)\)/require(".\/\1")/' "$f" >"$work/$(basename "$f")"
done
cp "$root/tests/ChugMath.spec.luau" "$work/"
"${LUAU:-luau}" "$work/ChugMath.spec.luau"
