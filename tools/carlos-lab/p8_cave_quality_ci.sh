#!/usr/bin/env bash
set -euo pipefail
proof="$PWD/p8-evidence/cave-quality"
base=33c3e47d8d5649c7bccc6c46f9999b5b26b84033
test "$(git rev-parse HEAD:godot_game/world/owner/forest_bridge_east.tscn)" = 9a2a0dbce8e0cc962268d6a82b75237479230c64
# User's layout and all world art must remain byte-identical.
git diff --exit-code "$base" HEAD -- godot_game/world/owner
for side in before after; do
  ref=$base; mode=--quality-baseline
  if [[ $side == after ]]; then ref=HEAD; mode=--quality-matrix; fi
  project="$RUNNER_TEMP/cave-quality-$side"
  mkdir -p "$project" "$proof/$side"
  git archive "$ref" godot_game | tar -x -C "$project"
  cp tools/carlos-lab/p8_cave_{probe,runner}.gd "$project/godot_game/"
  export XDG_DATA_HOME="$project/data" P8_OUTPUT="$proof/$side"
  bash tools/carlos-lab/p8_cave_import.sh "$project/godot_game" "$proof/$side/import.log"
  xvfb-run -a -s '-screen 0 1600x900x24' "$GODOT_EDITOR" --windowed --resolution 1366x768 --audio-driver Dummy --disable-vsync --path "$project/godot_game" --quit-after 6500 --script res://p8_cave_runner.gd -- --measure-cave "$mode" 2>&1 | tee "$proof/$side/render.log"
  grep -F 'P8_QUALITY_DONE {"errors":[]' "$proof/$side/render.log"
  if grep -E '^(SCRIPT ERROR|ERROR|FATAL|Parse Error):' "$proof/$side/"*.log; then exit 1; fi
done
python - "$proof" <<'PY'
import json,sys
from pathlib import Path
p=Path(sys.argv[1])
before=json.loads((p/'before/cave.json').read_text())
after=json.loads((p/'after/cave.json').read_text())
assert not before['errors'] and not after['errors'], (before['errors'],after['errors'])
assert after['visual_status']=='PASS' and len(after['comparisons'])==54 and len(after['quality_comparisons'])==54
assert all(x['required'] and x['identical'] for x in after['comparisons'])
assert all(x['status']=='PASS' and x['lights_and_view_preserved'] and x['profile_correct'] and x['seam_pass'] and x['same_size'] for x in after['quality_comparisons'])
assert len({x['window'] for x in after['quality_comparisons']})==3
a={x['label']:x for x in after['rows']}; b={x['label']:x for x in before['rows']}
for v in ('entry','crystals','guardian'):
    rows=[a[f'1366x768-{v}-{q}'] for q in ('full','balanced','low')]
    assert all(x['frames']==60 and x['vsync']==0 for x in rows)
    assert rows[2]['fps']>rows[0]['fps']*1.15, (v,rows)
    assert rows[1]['fps']>rows[0]['fps']*1.05, (v,rows)
for k in ('outside-0','outside-1','outside-2'):
    for key in ('draws','primitives'):
        assert a[k][key]==b[k][key],(k,key,a[k],b[k])
print('P8_QUALITY_GATE 54 exact + 54 lower, all passes; outside geometry preserved')
PY
# Negative witness: same exact-comparison gate must still reject one changed pixel.
mkdir -p "$proof/negative"
status=0
P8_OUTPUT="$proof/negative" xvfb-run -a -s '-screen 0 1600x900x24' "$GODOT_EDITOR" --windowed --resolution 1366x768 --audio-driver Dummy --disable-vsync --path "$project/godot_game" --quit-after 600 --script res://p8_cave_runner.gd -- --measure-cave --negative-visual-control >"$proof/negative/render.log" 2>&1 || status=$?
test "$status" = 1
grep -F 'P8_VISUAL_FAIL negative-control' "$proof/negative/render.log"
python - "$proof/negative/cave.json" <<'PY'
import json,sys
r=json.load(open(sys.argv[1]))
assert r['visual_status']=='FAIL' and r['errors']==['visual mismatch: negative-control']
assert len(r['comparisons'])==1 and r['comparisons'][0]['pixels_changed']==1 and not r['comparisons'][0]['identical']
PY
xvfb-run -a -s '-screen 0 1600x900x24' "$GODOT_EDITOR" --windowed --disable-vsync --audio-driver Dummy --path "$project/godot_game" --quit-after 2000 --script res://profile_cave_render.gd -- "--output=$proof/parity" 2>&1 | tee "$proof/parity.log"
grep -E '^CARLOS_CAVE_RENDER_PROFILE .*"errors":\[\]' "$proof/parity.log"
for key in secret complete treasure; do
  "$GODOT_EDITOR" --headless --fixed-fps 60 --path "$project/godot_game" --quit-after 24000 --script "res://verify_cave_$key.gd" 2>&1 | tee "$proof/$key.log"
  grep -E "^CARLOS_CAVE_${key^^} .*\"checks\":[1-9][0-9]*,\"errors\":\[\]" "$proof/$key.log"
done
if grep -E '^(SCRIPT ERROR|ERROR|FATAL|Parse Error):' "$proof/"*.log; then exit 1; fi
