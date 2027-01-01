#!/usr/bin/env bash
# Contrôle court du monde ouvert, la suite normale du jeu : l'ouvre dans une petite fenêtre (naissance de la
# graine 1), et s'arrête à la première ligne d'erreur ou après N secondes jouées. Pendant de shore-check.sh.
# Usage : bash scripts/world-check.sh [secondes, 12 par défaut]
# Se lance depuis la racine d'un arbre : c'est le projet `godot/` et la DLL de CET arbre qui sont éprouvés.
# Rend « WORLD-CHECK: PASS » ou « WORLD-CHECK: FAIL (...) ». Journal : out/world-check.log.
# LIMITE : arrivée et corps immobile. Ni la course ni les recentrages (pilote --ribbon), ni la nuit.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
WANT="${1:-12}"
LOG="out/world-check.log"
PATTERN="^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error"
mkdir -p out
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
SIZE="${WORLD_CHECK_SIZE:-480x270}"
WINDOW_VERDICT=WORLD-CHECK # Tom joue : le jeton arrête ce script, « WORLD-CHECK: REFUSED », code 75
. scripts/window-token.sh
if [ "$SIZE" = 480x270 ]; then window_small_take "monde $PWD" 300; else window_photo_take "monde $PWD" 300; fi
PLACE="-$WINDOW_TOKEN_SLOT"; [ "$PLACE" = -small1 ] && PLACE=""
# Dossier joueur propre à ce contrôle et à sa place, qualité basse : jamais pour juger une image ni pour mesurer.
OWN="$MAIN/out/studio/monde-appdata$PLACE"; mkdir -p "$OWN"
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"; export APPDATA
python scripts/lance-rapport.py "$GODOT" --path godot --max-fps 60 --windowed --resolution "$SIZE" --position 0,0 -- \
  --world=open --seed=1 --quality=0 >"$LOG" 2>&1 &
PID=$!
stop() { kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; }
trap 'stop; window_token_release' EXIT
waited=0; opened=0
while [ "$waited" -lt "${WORLD_CHECK_TIMEOUT:-240}" ]; do
  sleep 1; waited=$((waited + 1))
  if grep -E -m 1 "$PATTERN" "$LOG" >/dev/null; then
    echo "WORLD-CHECK: FAIL (erreur après $waited s, voir $LOG)"; grep -E -m 3 -A1 "$PATTERN" "$LOG"; exit 1
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "WORLD-CHECK: FAIL (le jeu s'est fermé après $waited s, voir $LOG)"; tail -n 10 "$LOG"; exit 1
  fi
  [ "$opened" = 0 ] && grep -q "^OPEN WORLD: open" "$LOG" && opened=$waited
  if [ "$opened" -gt 0 ] && [ $((waited - opened)) -ge "$WANT" ]; then
    echo "WORLD-CHECK: PASS (monde ouvert en $opened s, $WANT s sans erreur)"; exit 0
  fi
done
echo "WORLD-CHECK: FAIL (monde ouvert jamais atteint en $waited s, voir $LOG)"
exit 1
