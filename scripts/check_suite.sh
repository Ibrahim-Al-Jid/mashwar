#!/usr/bin/env bash
# The whole test suite, in four batches: the gate lane A runs, for a lane that cannot hold a
# fifteen minute run in one window.
#
#   bash scripts/check_suite.sh 1 4      # batch one of four
#
#   SUITE_FILTER=_frames_test bash scripts/check_suite.sh 1 1   # only the tests matching a regex
#
# The two frame tests read get_texture() off the root viewport. Under --headless that texture is
# null, so they error inside _run, never reach quit(), and turn until their limit, which reads
# exactly like a hang. They run under xvfb-run here, and everything else runs headless.
#
# A test passes only when it exits 0. A test that errors inside _initialize never reaches quit(),
# so the process keeps running with an empty loop and prints its header and nothing else: that is a
# timeout (124) here and a failure, never a pass. The same goes for a run that prints no summary
# line at all.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:?set GODOT to the Godot binary}"
BATCH="${1:-1}"
TOTAL="${2:-4}"
LIMIT="${3:-240}"
# How many tests run at once. Defaults to the core count, because a box with one core that runs
# four Godot instances makes the heavy tests miss their own limits and the gate reports failures
# that do not exist: chunk_test's calibration reads twenty times its anchor under that contention.
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 1)}"

FILTER="${SUITE_FILTER:-}"
mapfile -t ALL < <(cd "$ROOT" && ls tests/*_test.gd | sort | { if [ -n "$FILTER" ]; then grep -E "$FILTER"; else cat; fi; })
PICK=()
for i in "${!ALL[@]}"; do
	if [ $(( i % TOTAL )) -eq $(( BATCH - 1 )) ]; then
		PICK+=("${ALL[$i]}")
	fi
done

echo "== suite batch $BATCH of $TOTAL: ${#PICK[@]} tests of ${#ALL[@]}"
WORK="$(mktemp -d)"
export GODOT ROOT WORK LIMIT
printf '%s\n' "${PICK[@]}" | xargs -P "$JOBS" -I{} bash -c '
	test="{}"
	name="$(basename "$test" .gd)"
	out="$WORK/$name.log"
	# Every test gets its own save, settings and accessibility files: a test that wipes them to
	# play a fresh install cannot do that beside a test that is writing one.
	export XDG_DATA_HOME="$WORK/data/$name"
	mkdir -p "$XDG_DATA_HOME"
	case "$name" in
		# The 3.11 frame is the 4x one: 2560x1440 of a 640x360 design, which needs a screen that
		# size and the compatibility driver the game ships with.
		*_frames_test) timeout "$LIMIT" xvfb-run -a "$GODOT" --path "$ROOT" --script "res://$test" > "$out" 2>&1 ;;
		*) timeout "$LIMIT" "$GODOT" --headless --path "$ROOT" --script "res://$test" > "$out" 2>&1 ;;
	esac
	code=$?
	if [ "$code" -eq 124 ]; then
		echo "FAIL  $name: timed out after ${LIMIT}s (an error in _initialize leaves the tree running)"
		exit 1
	fi
	if [ "$code" -ne 0 ]; then
		echo "FAIL  $name: exit $code"
		exit 1
	fi
	if grep -q "^FAIL" "$out"; then
		echo "FAIL  $name: reported a failure"
		exit 1
	fi
	summary="$(grep -E "all green|0 failed|0 failures" "$out" | tail -1)"
	if [ -z "$summary" ]; then
		echo "FAIL  $name: no summary line (a test that says nothing has not passed)"
		exit 1
	fi
	echo "ok    $name: $summary"
'
passed=$?
failed_count=$(grep -c "^FAIL" "$WORK"/*.log 2>/dev/null | wc -l)
echo "== suite batch $BATCH done: logs in $WORK"
if [ "$passed" -ne 0 ]; then
	echo "== suite batch $BATCH: FAILED"
	exit 1
fi
echo "== suite batch $BATCH: all ${#PICK[@]} passed"
