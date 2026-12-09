#!/usr/bin/env bash
# The asset gate of 6.1: every file under assets/ has a line in CREDITS.md, and every .glb under
# assets/models meets the conventions in scripts/import/asset_rules.gd. Fails the build on either.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
[ -x "$GODOT" ] || GODOT="$HOME/tools/Godot_v4.7.2-stable_linux.x86_64"
cd "$ROOT"

# The tables are extracted once, into a file, and every probe reads that file. Piping CREDITS.md
# into `grep -q` made this gate flaky: `grep -q` exits at the first match, the grep feeding it takes
# SIGPIPE, and `set -o pipefail` then reports the whole pipeline as a failure, so a file that is
# credited came back uncredited depending on timing. No pipeline, no SIGPIPE, no flake.
tables="$(mktemp)"
grep '^|' CREDITS.md >"$tables" || true
trap 'rm -f "$tables"' EXIT

missing=0
while IFS= read -r -d '' file; do
	rel="${file#./}"
	case "$rel" in
		*.import|*.uid|*.gitkeep) continue ;;
	esac
	# A line in CREDITS.md may name the file itself or the folder it sits in, in backticks.
	hit=0
	probe="$rel"
	while :; do
		if grep -Fq -- "\`$probe\`" "$tables"; then hit=1; break; fi
		case "$probe" in
			*/) probe="${probe%/}" ;;
		esac
		case "$probe" in
			*/*) probe="${probe%/*}/" ;;
			*) break ;;
		esac
	done
	if [ "$hit" -eq 0 ]; then
		echo "uncredited: $rel" >&2
		missing=$((missing + 1))
	fi
done < <(find assets -type f -print0)

if [ "$missing" -gt 0 ]; then
	echo "check_assets: $missing file(s) under assets/ with no line in CREDITS.md" >&2
	exit 1
fi

# A Godot script that fails to parse prints no summary and exits quietly, which reads as a passing
# gate. So each step has to show its own summary line, and the gate fails when one is missing.
run_step() {
	local label="$1" pattern="$2"
	shift 2
	local log status
	log="$(mktemp)"
	set +e
	"$@" >"$log" 2>&1
	status=$?
	set -e
	grep -vE "^\[|^$" "$log" | tail -60
	if ! grep -q "$pattern" "$log"; then
		echo "check_assets: $label printed no summary line, so it did not run" >&2
		rm -f "$log"
		exit 1
	fi
	if [ "$status" -ne 0 ]; then
		echo "check_assets: $label failed (exit $status)" >&2
		rm -f "$log"
		exit 1
	fi
	rm -f "$log"
}

# A model is only shippable if the loader can open it, so the import cache is built here and the
# import test opens every shipped .glb the way the game does. Measuring the geometry is not that
# check: a file with KHR_mesh_quantization measures fine and loads nowhere.
timeout 300 "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
run_step "asset_import_test" "asset_import_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/asset_import_test.gd
# A model's wheels have to sit on the road at every travel the body settles through: the rig is part
# of what a hero model promises, so the gate measures it on the shipped files.
run_step "wheel_contact_test" "wheel_contact_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/wheel_contact_test.gd
# A character's feet have to stay on the road and stop sliding: the walk is a shipped asset like any
# other, so the gate measures it on the file the game loads.
run_step "character_rig_test" "character_rig_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/character_rig_test.gd
# Shaped Arabic is the point of the signage box and it fails silently, so the pipeline is proven on
# every gate: the text server, the font's coverage, and that a joined letter is not the isolated one.
run_step "arabic_shaping_test" "arabic_shaping_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/arabic_shaping_test.gd
# The dressing the districts name has to be a model the player sees rather than a block-out box:
# this measures the six shipped kinds on the files themselves.
run_step "dressing_test" "dressing_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/dressing_test.gd
# A district's dressing list has to reach the street: this places it through the world's own call
# and measures where it lands.
run_step "dressing_placement_test" "dressing_placement_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/dressing_placement_test.gd
# A building's own dressing is a model now, so the gate checks the model is placed and the box it
# replaced is gone everywhere.
run_step "road_surface_test" "road_surface_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/road_surface_test.gd

run_step "street_name_test" "street_name_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/street_name_test.gd

run_step "plate_test" "plate_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/plate_test.gd

run_step "metro_signage_test" "metro_signage_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/metro_signage_test.gd
run_step "budget_test" "budget test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/budget_test.gd
run_step "facade_dressing_test" "facade_dressing_test: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --script res://tests/facade_dressing_test.gd
run_step "asset_import" "== assets: " \
	timeout 300 "$GODOT" --headless --path "$ROOT" --quit-after 20000 \
	--script res://scripts/import/asset_import.gd -- --strict
