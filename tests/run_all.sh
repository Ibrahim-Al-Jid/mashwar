#!/usr/bin/env bash
# Every automated check the gate depends on. Run from the repo root.
#
# The list of tests is the directory, not a hand-kept list: a test file is a test, and one that
# nothing runs is a test that has quietly stopped meaning anything. Thirty of them were in that
# state, so this walks tests/ and runs what it finds.
#
#   bash tests/run_all.sh                     # everything
#   SUITE_FILTER=_save_ bash tests/run_all.sh # only the tests whose name matches
#
# The frame tests read get_texture() off the root viewport, which is null under --headless, so
# they run under xvfb-run and everything else runs headless. A test passes only when it exits 0
# and prints no FAIL line; a test that errors inside _initialize never reaches quit() and hangs
# until the limit, which is a failure here, never a pass.
set -uo pipefail
GODOT="${GODOT:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIMIT="${LIMIT:-300}"
FILTER="${SUITE_FILTER:-}"

mapfile -t TESTS < <(cd "$ROOT" && ls tests/*_test.gd | sort | { if [ -n "$FILTER" ]; then grep -E "$FILTER"; else cat; fi; })
if [ "${#TESTS[@]}" -eq 0 ]; then
	echo "FAIL: no test matched" >&2
	exit 1
fi

echo "== import"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true

FAILED=()
WORK="$(mktemp -d)"
# Every run starts with no save, no settings and no accessibility file: a suite that inherits the
# last run's save is a suite that passes on this machine and fails on the next one, and the first
# shift's guide is a thing the save decides.
export XDG_DATA_HOME="$WORK/userdata"
mkdir -p "$XDG_DATA_HOME"
for test in "${TESTS[@]}"; do
	name="$(basename "$test" .gd)"
	out="$WORK/$name.log"
	case "$name" in
		*_frames_test) timeout "$LIMIT" xvfb-run -a "$GODOT" --path "$ROOT" --script "res://$test" > "$out" 2>&1 ;;
		*) timeout "$LIMIT" "$GODOT" --headless --path "$ROOT" --script "res://$test" > "$out" 2>&1 ;;
	esac
	code=$?
	if [ "$code" -eq 124 ]; then
		echo "FAIL  $name: timed out after ${LIMIT}s (an error in _initialize leaves the tree running)"
		FAILED+=("$name")
	elif [ "$code" -ne 0 ]; then
		echo "FAIL  $name: exit $code"
		grep -E "^FAIL|SCRIPT ERROR" "$out" | head -3
		FAILED+=("$name")
	elif grep -q "^FAIL" "$out"; then
		echo "FAIL  $name: reported a failure"
		grep "^FAIL" "$out" | head -3
		FAILED+=("$name")
	else
		echo "ok    $name: $(grep -E "^== |checks|failures" "$out" | tail -1)"
	fi
done

echo "== smoke test (boots the real scene and delivers a job)"
LOG="$WORK/smoke.log"
MASHWAR_AUTOPLAY=1 "$GODOT" --headless --path "$ROOT" --quit-after 600 >"$LOG" 2>&1 || true
if grep -qE "SCRIPT ERROR|Parse Error|Cannot call method" "$LOG"; then
	echo "FAIL: the smoke run logged an error" >&2
	grep -E "SCRIPT ERROR|Parse Error|Cannot call method" "$LOG" | head -5 >&2
	FAILED+=("smoke")
elif ! grep -q "delivered" "$LOG"; then
	echo "FAIL: the smoke run never completed a delivery" >&2
	grep -E "^\[mashwar\]" "$LOG" | tail -5 >&2
	FAILED+=("smoke")
else
	grep -E "^\[mashwar\]" "$LOG" | tail -4
fi

if [ "${#FAILED[@]}" -gt 0 ]; then
	echo "== ${#FAILED[@]} failed: ${FAILED[*]}"
	echo "   logs: $WORK"
	exit 1
fi
echo "== all green: ${#TESTS[@]} tests and the smoke run"
rm -rf "$WORK"
