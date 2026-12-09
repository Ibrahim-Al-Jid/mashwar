#!/usr/bin/env bash
# Every automated check the gate depends on. Run from the repo root.
set -euo pipefail
GODOT="${GODOT:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "== import"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
echo "== city and graph tests"
"$GODOT" --headless --path "$ROOT" --script res://tests/run_tests.gd
echo "== job test"
"$GODOT" --headless --path "$ROOT" --script res://tests/job_test.gd
echo "== graph test"
"$GODOT" --headless --path "$ROOT" --script res://tests/graph_test.gd
echo "== strong connectivity test"
"$GODOT" --headless --path "$ROOT" --script res://tests/strong_connectivity_test.gd
echo "== district test"
"$GODOT" --headless --path "$ROOT" --script res://tests/district_test.gd
echo "== camera test"
"$GODOT" --headless --path "$ROOT" --script res://tests/camera_test.gd
"$GODOT" --headless --path "$ROOT" --script res://tests/camera_spec_test.gd
echo "== save test"
"$GODOT" --headless --path "$ROOT" --script res://tests/save_test.gd
echo "== damage test"
"$GODOT" --headless --path "$ROOT" --script res://tests/damage_test.gd
echo "== turn test"
"$GODOT" --headless --path "$ROOT" --script res://tests/turn_test.gd
echo "== alley test"
"$GODOT" --headless --path "$ROOT" --script res://tests/alley_test.gd
echo "== vehicle spec test"
"$GODOT" --headless --path "$ROOT" --script res://tests/vehicle_spec_test.gd
echo "== drive test"
"$GODOT" --headless --path "$ROOT" --script res://tests/drive_test.gd
echo "== world build test"
"$GODOT" --headless --path "$ROOT" --script res://tests/world_build_test.gd
echo "== chunk test"
"$GODOT" --headless --path "$ROOT" --script res://tests/chunk_test.gd
echo "== garage mount test"
"$GODOT" --headless --path "$ROOT" --script res://tests/garage_mount_test.gd
echo "== vehicle model bounds test"
"$GODOT" --headless --path "$ROOT" --script res://tests/vehicle_model_bounds_test.gd
echo "== character rig test"
"$GODOT" --headless --path "$ROOT" --script res://tests/character_rig_test.gd
echo "== character poses test"
"$GODOT" --headless --path "$ROOT" --script res://tests/character_poses_test.gd
echo "== vehicle condition test"
"$GODOT" --headless --path "$ROOT" --script res://tests/vehicle_condition_test.gd
echo "== vehicle shop test"
"$GODOT" --headless --path "$ROOT" --script res://tests/vehicle_shop_test.gd
echo "== garage test"
"$GODOT" --headless --path "$ROOT" --script res://tests/garage_test.gd
echo "== tow and repair test"
"$GODOT" --headless --path "$ROOT" --script res://tests/tow_and_repair_test.gd
echo "== home door test"
"$GODOT" --headless --path "$ROOT" --script res://tests/home_door_test.gd
echo "== station parking test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_parking_test.gd
echo "== districts placed test"
"$GODOT" --headless --path "$ROOT" --script res://tests/districts_placed_test.gd
echo "== station districts test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_districts_test.gd
echo "== quality test"
"$GODOT" --headless --path "$ROOT" --script res://tests/quality_test.gd
echo "== furniture test"
"$GODOT" --headless --path "$ROOT" --script res://tests/furniture_test.gd
echo "== signs test"
"$GODOT" --headless --path "$ROOT" --script res://tests/signs_test.gd
echo "== station files test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_files_test.gd
echo "== station names test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_names_test.gd
echo "== station positions test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_positions_test.gd
echo "== metro driver test"
"$GODOT" --headless --path "$ROOT" --script res://tests/metro_driver_test.gd
echo "== metro test"
"$GODOT" --headless --path "$ROOT" --script res://tests/metro_test.gd
echo "== street test"
"$GODOT" --headless --path "$ROOT" --script res://tests/street_test.gd
echo "== street geometry test"
"$GODOT" --headless --path "$ROOT" --script res://tests/street_geometry_test.gd
echo "== crossing test"
"$GODOT" --headless --path "$ROOT" --script res://tests/crossing_test.gd
echo "== budget test"
"$GODOT" --headless --path "$ROOT" --script res://tests/budget_test.gd
echo "== station kit test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_kit_test.gd
echo "== shopfront test"
"$GODOT" --headless --path "$ROOT" --script res://tests/shopfront_test.gd
echo "== piece cache test"
"$GODOT" --headless --path "$ROOT" --script res://tests/piece_cache_test.gd
echo "== shop sign test"
"$GODOT" --headless --path "$ROOT" --script res://tests/shop_sign_test.gd
echo "== flank test"
"$GODOT" --headless --path "$ROOT" --script res://tests/flank_test.gd
"$GODOT" --headless --path "$ROOT" --script res://tests/return_test.gd
echo "== station test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_test.gd
"$GODOT" --headless --path "$ROOT" --script res://tests/depot_test.gd
echo "== clock test"
"$GODOT" --headless --path "$ROOT" --script res://tests/clock_test.gd
echo "== sky test"
"$GODOT" --headless --path "$ROOT" --script res://tests/sky_test.gd
echo "== weather test"
"$GODOT" --headless --path "$ROOT" --script res://tests/weather_test.gd
echo "== density test"
"$GODOT" --headless --path "$ROOT" --script res://tests/density_test.gd
echo "== shop hours test"
"$GODOT" --headless --path "$ROOT" --script res://tests/shop_hours_test.gd
echo "== timetable test"
"$GODOT" --headless --path "$ROOT" --script res://tests/timetable_test.gd
echo "== lights test"
"$GODOT" --headless --path "$ROOT" --script res://tests/lights_test.gd
echo "== street life test"
"$GODOT" --headless --path "$ROOT" --script res://tests/street_life_test.gd
echo "== job time test"
"$GODOT" --headless --path "$ROOT" --script res://tests/job_time_test.gd
echo "== economy test"
"$GODOT" --headless --path "$ROOT" --script res://tests/economy_test.gd
echo "== fares test"
"$GODOT" --headless --path "$ROOT" --script res://tests/fares_test.gd
echo "== progression test"
"$GODOT" --headless --path "$ROOT" --script res://tests/progression_test.gd
echo "== metro ticket test"
"$GODOT" --headless --path "$ROOT" --script res://tests/metro_ticket_test.gd
echo "== summary test"
"$GODOT" --headless --path "$ROOT" --script res://tests/summary_test.gd
echo "== save v2 test"
"$GODOT" --headless --path "$ROOT" --script res://tests/save_v2_test.gd
echo "== journey planner test"
"$GODOT" --headless --path "$ROOT" --script res://tests/journey_planner_test.gd
echo "== stats test"
"$GODOT" --headless --path "$ROOT" --script res://tests/stats_test.gd
echo "== home test"
"$GODOT" --headless --path "$ROOT" --script res://tests/home_test.gd
echo "== map test"
"$GODOT" --headless --path "$ROOT" --script res://tests/map_test.gd
echo "== garage screen test"
"$GODOT" --headless --path "$ROOT" --script res://tests/garage_screen_test.gd
echo "== upgrade levels test"
"$GODOT" --headless --path "$ROOT" --script res://tests/upgrade_levels_test.gd
echo "== metro map test"
"$GODOT" --headless --path "$ROOT" --script res://tests/metro_map_test.gd
echo "== settings test"
"$GODOT" --headless --path "$ROOT" --script res://tests/settings_test.gd

echo "== job sweep test"
"$GODOT" --headless --path "$ROOT" --script res://tests/job_sweep_test.gd
echo "== station crowd test"
"$GODOT" --headless --path "$ROOT" --script res://tests/station_crowd_test.gd
echo "== train agent test"
"$GODOT" --headless --path "$ROOT" --script res://tests/train_agent_test.gd
echo "== battery test"
"$GODOT" --headless --path "$ROOT" --script res://tests/battery_test.gd
echo "== blocks test"
"$GODOT" --headless --path "$ROOT" --script res://tests/blocks_test.gd

echo "== world test"
"$GODOT" --headless --path "$ROOT" --script res://tests/world_test.gd

echo "== junction test"
"$GODOT" --headless --path "$ROOT" --script res://tests/junction_test.gd

echo "== traffic reactions test"
"$GODOT" --headless --path "$ROOT" --script res://tests/traffic_reactions_test.gd

echo "== train test"
"$GODOT" --headless --path "$ROOT" --script res://tests/train_test.gd

echo "== walker test"
"$GODOT" --headless --path "$ROOT" --script res://tests/walker_test.gd

echo "== agent pool test"
"$GODOT" --headless --path "$ROOT" --script res://tests/agent_pool_test.gd

echo "== two leg test"
"$GODOT" --headless --path "$ROOT" --script res://tests/two_leg_test.gd

for t in ambience audio_director ui_audio radio train_audio vehicle_audio; do
	echo "== $t test"
	"$GODOT" --headless --path "$ROOT" --script "res://tests/${t}_test.gd"
done

echo "== smoke test (boots the real scene and delivers a job)"
LOG="$(mktemp)"
MASHWAR_AUTOPLAY=1 "$GODOT" --headless --path "$ROOT" --quit-after 600 >"$LOG" 2>&1 || true
if grep -qE "SCRIPT ERROR|Parse Error|Cannot call method" "$LOG"; then
	echo "FAIL: the smoke run logged an error" >&2
	grep -E "SCRIPT ERROR|Parse Error|Cannot call method" "$LOG" | head -5 >&2
	rm -f "$LOG"
	exit 1
fi
if ! grep -q "delivered" "$LOG"; then
	echo "FAIL: the smoke run never completed a delivery" >&2
	grep -E "^\[mashwar\]" "$LOG" | tail -5 >&2
	rm -f "$LOG"
	exit 1
fi
grep -E "^\[mashwar\]" "$LOG" | tail -4
rm -f "$LOG"
echo "== all green"
