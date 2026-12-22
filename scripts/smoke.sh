#!/usr/bin/env bash
# Scène de fumée Godot. Un code de sortie 0 de Godot ne prouve rien :
# on exige « SMOKE: PASS » dans le log et aucune ligne d'erreur.
set -u
cd "$(dirname "$0")/.."
: "${GODOT4_BIN:?GODOT4_BIN doit pointer vers Godot 4.7.2}"
SCENE="${1:-res://scenes/smoke.tscn}"
LOG="out/smoke.log"
mkdir -p out godot/addons/propagule/bin

cargo build -p godot_bridge -q || { echo "SMOKE: FAIL (cargo build)"; exit 1; }
if [ -f target/debug/godot_bridge.dll ]; then
  cp target/debug/godot_bridge.dll godot/addons/propagule/bin/
elif [ -f target/debug/libgodot_bridge.so ]; then
  cp target/debug/libgodot_bridge.so godot/addons/propagule/bin/
else
  echo "SMOKE: FAIL (bibliothèque du pont introuvable)"; exit 1
fi

timeout 120 "$GODOT4_BIN" --headless --path godot --import >"out/import.log" 2>&1
timeout 60 "$GODOT4_BIN" --headless --path godot --quit-after 600 "$SCENE" >"$LOG" 2>&1
CODE=$?

if grep -E "SCRIPT ERROR|SHADER ERROR|^ERROR:|Parse Error" "$LOG" out/import.log >/dev/null; then
  echo "SMOKE: FAIL (erreur dans le log)"
  grep -E -m 20 "SCRIPT ERROR|SHADER ERROR|^ERROR:|Parse Error" "$LOG" out/import.log
  exit 1
fi
if [ "$CODE" -eq 124 ]; then echo "SMOKE: FAIL (délai dépassé)"; exit 1; fi
if ! grep -q "^SMOKE: PASS" "$LOG"; then
  echo "SMOKE: FAIL (ligne SMOKE: PASS absente, code $CODE)"
  tail -n 20 "$LOG"
  exit 1
fi
echo "SMOKE: PASS"
