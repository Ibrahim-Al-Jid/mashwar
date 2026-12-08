#!/usr/bin/env bash
# Every automated check the gate depends on. Run from the repo root.
set -euo pipefail
GODOT="${GODOT:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "== import"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
echo "== city and graph tests"
"$GODOT" --headless --path "$ROOT" --script res://tests/run_tests.gd
echo "== drive test"
"$GODOT" --headless --path "$ROOT" --script res://tests/drive_test.gd
echo "== all green"
