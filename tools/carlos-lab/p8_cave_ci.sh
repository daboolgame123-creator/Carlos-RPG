#!/usr/bin/env bash
set -euo pipefail
proof="$PWD/p8-evidence/cave-perf"
base=9b989b749893b63633af5cce8f923d55bd8aea7c
test "$(git rev-parse HEAD:godot_game/world/owner/forest_bridge_east.tscn)" = 9a2a0dbce8e0cc962268d6a82b75237479230c64
mkdir -p "$proof"
for side in before after; do
  ref=$base
  if [[ $side == after ]]; then ref=HEAD; fi
  project="$RUNNER_TEMP/cave-$side"
  mkdir -p "$project" "$proof/$side"
  git archive "$ref" godot_game | tar -x -C "$project"
  cp tools/carlos-lab/p8_cave_{probe,runner}.gd "$project/godot_game/"
  export XDG_DATA_HOME="$project/data" P8_OUTPUT="$proof/$side"
  "$GODOT_EDITOR" --headless --path "$project/godot_game" --editor --import > "$proof/$side/import.log" 2>&1
  xvfb-run -a -s '-screen 0 1600x900x24' "$GODOT_EDITOR" --windowed --resolution 1366x768 --audio-driver Dummy --disable-vsync --path "$project/godot_game" --quit-after 4200 --script res://p8_cave_runner.gd -- --measure-cave 2>&1 | tee "$proof/$side/render.log"
  grep -Fx 'P8_DONE []' "$proof/$side/render.log"
  if grep -E '^(SCRIPT ERROR|ERROR|FATAL|Parse Error):' "$proof/$side/"*.log; then exit 1; fi
done
xvfb-run -a -s '-screen 0 1600x900x24' "$GODOT_EDITOR" --windowed --disable-vsync --audio-driver Dummy --path "$project/godot_game" --quit-after 2000 --script res://profile_cave_render.gd -- "--output=$proof/parity" 2>&1 | tee "$proof/parity.log"
grep -E '^CARLOS_CAVE_RENDER_PROFILE .*"errors":\[\]' "$proof/parity.log"
for key in secret complete treasure; do
  "$GODOT_EDITOR" --headless --fixed-fps 60 --path "$project/godot_game" --quit-after 24000 --script "res://verify_cave_$key.gd" 2>&1 | tee "$proof/$key.log"
  grep -E "^CARLOS_CAVE_${key^^} .*\"checks\":[1-9][0-9]*,\"errors\":\[\]" "$proof/$key.log"
done
if grep -E '^(SCRIPT ERROR|ERROR|FATAL|Parse Error):' "$proof/"*.log; then exit 1; fi
