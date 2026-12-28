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
# The first import hangs if it finds an extension that isn't listed yet.
mkdir -p quest/.godot
(cd quest && find addons -name '*.gdextension' | sort | sed 's|^|res://|' > .godot/extension_list.cfg)
perl -e 'alarm shift; exec @ARGV' 120 "$GODOT" --headless --xr-mode off --path quest --import >/dev/null 2>&1 || true
# The game is played while the unit tests run.
run() { perl -e 'alarm shift; exec @ARGV' 90 "$GODOT" --headless --xr-mode off --fixed-fps 72 --path quest --script "res://tests/$1.gd" > "$FLOOR/$1.out" 2>&1; }
(node tools/sample-floor.mjs "$FLOOR" "$SEED" >/dev/null; run unit & run more; wait) & units=$!
status=0
node quest/tests/play.mjs "$GODOT" || status=1
wait $units || true
for part in unit more; do
  grep -E '^(ok|FAIL)|SCRIPT ERROR|Parse Error|at: .*res://' "$FLOOR/$part.out" || true
  if grep -qE '^FAIL|SCRIPT ERROR|Parse Error' "$FLOOR/$part.out" || ! grep -q '^END' "$FLOOR/$part.out"; then echo "FAIL $part.gd didn't finish cleanly"; status=1; fi
done
exit $status
