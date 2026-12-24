#!/bin/sh
# Tests the headset app without a headset. Set GODOT to your Godot 4.3.
set -eu
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --xr-mode off --path quest --import >/dev/null 2>&1 || true
out="${TMPDIR:-/tmp}/sneak-unit-$$"
trap 'rm -f "$out"' EXIT
# The game is played while the unit tests run.
perl -e 'alarm shift; exec @ARGV' 60 "$GODOT" --headless --xr-mode off --path quest --script res://tests/unit.gd > "$out" 2>&1 & unit=$!
status=0
node quest/tests/play.mjs "$GODOT" || status=1
wait $unit || status=1
grep -E '^(ok|FAIL)|SCRIPT ERROR|Parse Error|at: .*res://' "$out"
if grep -qE 'SCRIPT ERROR|Parse Error' "$out"; then status=1; fi
exit $status
