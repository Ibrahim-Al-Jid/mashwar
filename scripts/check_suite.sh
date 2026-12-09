#!/usr/bin/env bash
# The whole test suite, in four batches: the gate lane A runs, for a lane that cannot hold a
# fifteen minute run in one window.
#
#   bash scripts/check_suite.sh 1 4      # batch one of four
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

mapfile -t ALL < <(cd "$ROOT" && ls tests/*_test.gd | sort)
PICK=()
for i in "${!ALL[@]}"; do
	if [ $(( i % TOTAL )) -eq $(( BATCH - 1 )) ]; then
		PICK+=("${ALL[$i]}")
	fi
done

echo "== suite batch $BATCH of $TOTAL: ${#PICK[@]} tests of ${#ALL[@]}"
failed=()
for test in "${PICK[@]}"; do
	name="$(basename "$test" .gd)"
	out="/tmp/suite-${name}.log"
	timeout "$LIMIT" "$GODOT" --headless --path "$ROOT" --script "res://$test" > "$out" 2>&1
	code=$?
	if [ "$code" -eq 124 ]; then
		echo "FAIL  $name: timed out after ${LIMIT}s with no exit (an error in _initialize leaves the tree running)"
		failed+=("$name")
		continue
	fi
	if [ "$code" -ne 0 ]; then
		echo "FAIL  $name: exit $code"
		tail -3 "$out" | sed 's/^/        /'
		failed+=("$name")
		continue
	fi
	if grep -q '^FAIL' "$out"; then
		echo "FAIL  $name: reported a failure"
		grep '^FAIL' "$out" | head -3 | sed 's/^/        /'
		failed+=("$name")
		continue
	fi
	# A pass is a line that says so: every test in the suite ends on "all green" or on a count of
	# zero failures. Silence is not a pass, because a crash inside _initialize looks exactly like it.
	summary="$(grep -E 'all green|0 failed|0 failures' "$out" | tail -1)"
	if [ -z "$summary" ]; then
		echo "FAIL  $name: no summary line (a test that says nothing has not passed)"
		failed+=("$name")
		continue
	fi
	echo "ok    $name: $summary"
done
echo "== suite batch $BATCH: $(( ${#PICK[@]} - ${#failed[@]} )) of ${#PICK[@]} passed"
if [ "${#failed[@]}" -gt 0 ]; then
	echo "== failed: ${failed[*]}"
	exit 1
fi
