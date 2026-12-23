#!/usr/bin/env bash
# UI-only smoke suite: open menu pages without --auto and collect one screenshot per page.
set -u
OUT=${1:-/tmp/pilot-sim-ui-qa}
mkdir -p "$OUT"
cd "$(dirname "$0")/../godot"
G=${GODOT:-/home/claude/godot/Godot_v4.3-stable_linux.x86_64}
fail=0
: > "$OUT/report.txt"

run_ui() {
  local screen="$1"
  timeout 110 xvfb-run -a -s "-screen 0 1600x900x24" "$G" --path . --rendering-driver opengl3 --resolution 1280x640 -- "--screen=$screen" --wait=4 --shot="$OUT/$screen.png" > "$OUT/$screen.log" 2>&1
  local errors
  errors=$(grep -Ec "SCRIPT ERROR|Parse Error|Failed to load|Cannot open" "$OUT/$screen.log" || true)
  local image_ok=0
  [ -s "$OUT/$screen.png" ] && image_ok=1
  if [ "$errors" != "0" ] || [ "$image_ok" != "1" ]; then
    echo "FAIL $screen (ошибок: $errors, скрин: $image_ok)" >> "$OUT/report.txt"
    fail=1
  else
    echo "ok   $screen" >> "$OUT/report.txt"
  fi
}

# Screens that are opened from a clean menu state, without a synthetic flight.
for screen in hub select hangar routemap more drill school story pre records settings feedback credits; do
  run_ui "$screen"
done

cat "$OUT/report.txt"
exit "$fail"
