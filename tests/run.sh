#!/bin/sh
# Usage: GODOT=/path/to/godot tests/run.sh   (defaults to "godot" in PATH)
GODOT="${GODOT:-godot}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --headless --path "$DIR" --import >/dev/null 2>&1
"$GODOT" --headless --path "$DIR" -s res://tests/run_tests.gd
