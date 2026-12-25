#!/bin/bash
# Автопроверка: прогоняет сценарии Godot на ПК, собирает ошибки и скриншоты.
# Запуск: tools/smoke.sh [папка_отчёта]
OUT=${1:-/tmp/smoke}; mkdir -p "$OUT"; cd "$(dirname "$0")/../godot"
G=${GODOT:-/home/claude/godot/Godot_v4.3-stable_linux.x86_64}
fail=0; : > "$OUT/report.txt"
run() { # имя, флаги...
  n=$1; shift
  timeout 110 xvfb-run -a -s "-screen 0 1600x900x24" $G --path . --rendering-driver opengl3 --resolution 1280x640 -- --auto "$@" --wait=6 --shot="$OUT/$n.png" > "$OUT/$n.log" 2>&1
  e=$(grep -c "SCRIPT ERROR\|Parse Error\|Failed to load\|Cannot open" "$OUT/$n.log")
  ok=$([ -s "$OUT/$n.png" ] && echo 1 || echo 0)
  if [ "$e" != 0 ] || [ "$ok" != 1 ]; then echo "FAIL $n (ошибок: $e, скрин: $ok)" >> "$OUT/report.txt"; fail=1; else echo "ok   $n" >> "$OUT/report.txt"; fi
}
i=0
for p in a320 b738 b789 a359 a388; do
  tod=$((i % 3))
  next_tod=$(((i + 1) % 3))
  last_tod=$(((i + 2) % 3))
  # Three distinct views per model: exterior, pilot cockpit and inspection/hangar view.
  run fly_$p --plane=$p --cam=0 --tod=$tod
  run cockpit_$p --plane=$p --cam=1 --tod=$next_tod
  run view_$p --view=$p --tod=$last_tod
  i=$((i + 1))
done
# Open the actual passenger cabin in-flight as a full runtime integration check.
run cabin_a320 --plane=a320 --cam=1 --cabin
run walk --screen=walk --tod=1
# Explicit camera modes: exterior, tower, wing, tail, landing gear, overhead and side/rear.
for c in 0 2 3 4 5 6 7; do run cam$c --cam=$c --tod=2; done
cat "$OUT/report.txt"; exit $fail
