#!/usr/bin/env bash
# Scène de fumée Godot. Un code de sortie 0 de Godot ne prouve rien :
# on exige « SMOKE: PASS » dans le log et aucune ligne d'erreur.
set -u
cd "$(dirname "$0")/.."
# Godot 4.8 (ADR 0004). GODOT4_BIN global sert a un autre projet reste en 4.7.2 : on ne le lit pas ici.
GODOT4_BIN="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
SCENE="${1:-res://scenes/smoke.tscn}"
LOG="out/smoke.log"
mkdir -p out godot/addons/propagule/bin

# Le jeu tourne avec le pont en release (la debug rend la peau et le motif bien plus lents).
# PROPAGULE_BRIDGE_PROFILE=debug pour l'ancien comportement.
PROFILE="${PROPAGULE_BRIDGE_PROFILE:-release}"
if [ "$PROFILE" = "release" ]; then
  cargo build --release -p godot_bridge -q || { echo "SMOKE: FAIL (cargo build)"; exit 1; }
else
  cargo build -p godot_bridge -q || { echo "SMOKE: FAIL (cargo build)"; exit 1; }
fi
if [ -f target/$PROFILE/godot_bridge.dll ]; then
  LIB=godot_bridge.dll
elif [ -f target/$PROFILE/libgodot_bridge.so ]; then
  LIB=libgodot_bridge.so
else
  echo "SMOKE: FAIL (bibliothèque du pont introuvable)"; exit 1
fi
# Sous Windows, un Godot encore ouvert verrouille la DLL : la copie échoue et on testerait l'ancien pont.
if ! cmp -s "target/$PROFILE/$LIB" "godot/addons/propagule/bin/$LIB"; then
  cp "target/$PROFILE/$LIB" godot/addons/propagule/bin/ 2>/dev/null
  if ! cmp -s "target/$PROFILE/$LIB" "godot/addons/propagule/bin/$LIB"; then
    echo "SMOKE: FAIL (copie du pont impossible : ferme les fenêtres Godot ouvertes)"; exit 1
  fi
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
