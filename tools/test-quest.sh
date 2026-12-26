#!/bin/sh
# Tests the headset app without a headset. Set GODOT to your Godot 4.3.
#   SEED=n tries another building
set -eu
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SEED="${SEED:-7}"
FLOOR="${TMPDIR:-/tmp}/sneak-floor-$$"
export FLOOR SEED
trap 'rm -rf "$FLOOR"' EXIT
"$GODOT" --headless --xr-mode off --path quest --import >/dev/null 2>&1 || true
# The game is played while the unit tests run.
(node tools/sample-floor.mjs "$FLOOR" "$SEED" >/dev/null && perl -e 'alarm shift; exec @ARGV' 80 "$GODOT" --headless --xr-mode off --path quest --script res://tests/unit.gd > "$FLOOR/out" 2>&1) & unit=$!
status=0
node quest/tests/play.mjs "$GODOT" || status=1
wait $unit || status=1
grep -E '^(ok|FAIL)|SCRIPT ERROR|Parse Error|at: .*res://' "$FLOOR/out" || true
if grep -qE 'SCRIPT ERROR|Parse Error' "$FLOOR/out" || ! grep -q '^END' "$FLOOR/out"; then echo "FAIL the unit tests didn't finish cleanly"; status=1; fi
exit $status
