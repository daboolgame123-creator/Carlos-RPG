#!/usr/bin/env bash
# Disposable CI checkouts only. Retry an editor abort during import once.
# Preserve both logs. Never retry a test or ignore a Godot diagnostic.
set -euo pipefail
project=$1
log=$2
if [[ ${GITHUB_REF_NAME:-} != feature/godot-p8-perf-cave && ${GITHUB_REF_NAME:-} != feature/godot-p8-perf-cave-r && ${GITHUB_REF_NAME:-} != feature/godot-p8-perf-cave-q ]]; then
  "$GODOT_EDITOR" --headless --path "$project" --editor --import 2>&1 | tee "$log"
  exit 0
fi
for try in 1 2; do
  status=0
  "$GODOT_EDITOR" --headless --single-threaded-scene --path "$project" --editor --import >"$log" 2>&1 || status=$?
  if grep -E '^(SCRIPT ERROR|ERROR|WARNING|FATAL|Parse Error):' "$log"; then exit 1; fi
  if [[ $status == 0 ]]; then exit 0; fi
  tail -40 "$log"
  if [[ $status != 134 || $try == 2 || ${GITHUB_ACTIONS:-} != true ]]; then exit "$status"; fi
  echo "::warning::Editor aborted (134) importing $project. Retaining log and retrying from a clean cache."
  mv "$log" "$log.abort-134"
  if [[ -d "$project/.godot" ]]; then mv "$project/.godot" "$(mktemp -d "$RUNNER_TEMP/aborted.XXXXXX")/"; fi
done
