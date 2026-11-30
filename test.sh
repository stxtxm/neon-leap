#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-tools/godot}"
if [ ! -x "$GODOT" ]; then
  GODOT="../aube-fracturee/tools/godot"
fi
"$GODOT" --headless --path . --import >/dev/null
"$GODOT" --headless --path . --script res://tests/smoke.gd
