#!/usr/bin/env bash
# Run the gdUnit4 suite headless. Exit codes: 0 pass, 100 fail, 105 script errors.
set -u
cd "$(dirname "$0")"
GODOT_BIN="${GODOT_BIN:-$(command -v godot)}"
export GODOT_BIN
"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1
./addons/gdUnit4/runtest.sh --headless --ignoreHeadlessMode -a "${1:-res://test}" -c
