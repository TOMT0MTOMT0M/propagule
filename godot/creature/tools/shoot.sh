#!/usr/bin/env bash
# Prises de vue de la preuve de peau : shoot.sh <créature 0..2> <wide|close> <sortie.png>
set -u
cd "$(dirname "$0")/../../.."
OUT="$(cygpath -m "$(realpath -m "$3")")"; LOG="${OUT%.png}.log"; rm -f "$OUT"
timeout 120 "${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" --path godot --windowed \
  --resolution 1920x1080 --fixed-fps 60 --script res://scripts/shot.gd -- \
  --scene=res://scenes/creature_proof.tscn --out="$OUT" --frames=90 --creature="$1" --view="$2" >"$LOG" 2>&1
grep -E -A 6 "SCRIPT ERROR|SHADER ERROR|ERROR:|Parse Error" "$LOG" | head -40
[ -s "$OUT" ] && echo "ok $OUT"
