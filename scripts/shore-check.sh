#!/usr/bin/env bash
# Contrôle court de la rive : la fumée (`smoke.sh`) n'y va pas, et un lot qui casse la rive
# passait donc `verify.sh` (lot d'herbe `503acc6`, 22/12/2026 : une erreur par image en jeu).
# Lance le vrai jeu sur la rive avec le pilote automatique, AVEC fenêtre (sans fenêtre rien
# n'est dessiné), et s'arrête à la première ligne d'erreur ou après N secondes de rive.
# Usage : bash scripts/shore-check.sh [secondes de rive, 20 par défaut]
# Se lance depuis la racine d'un arbre (arbre de travail, out/verif/tree, out/jouable) : c'est
# le projet `godot/` et la DLL de CET arbre qui sont éprouvés.
# Rend « SHORE-CHECK: PASS » ou « SHORE-CHECK: FAIL (...) ». Journal : out/shore-check.log.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
WANT="${1:-20}"
LOG="out/shore-check.log"
PATTERN="^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error"
mkdir -p out

"$GODOT" --path godot --max-fps 60 -- --start=creature --autoplay --haste >"$LOG" 2>&1 &
PID=$!
stop() {
  kill "$PID" 2>/dev/null
  wait "$PID" 2>/dev/null
}
trap stop EXIT

waited=0
reached=0
while [ "$waited" -lt "${SHORE_CHECK_TIMEOUT:-180}" ]; do
  sleep 1; waited=$((waited + 1))
  if grep -E -m 1 "$PATTERN" "$LOG" >/dev/null; then
    echo "SHORE-CHECK: FAIL (erreur sur la rive après $waited s, voir $LOG)"
    grep -E -m 3 -A1 "$PATTERN" "$LOG"
    exit 1
  fi
  # Lignes du pilote : « SHORE:  12.0 s  ... » ; la plus récente donne le temps passé sur la rive.
  reached="$(grep -E '^SHORE: +[0-9]+\.[0-9] s' "$LOG" | tail -n 1 | sed -E 's/^SHORE: +([0-9]+)\..*/\1/')"
  reached="${reached:-0}"
  if [ "$reached" -ge "$WANT" ]; then
    echo "SHORE-CHECK: PASS ($reached s de rive sans erreur, $waited s en tout)"
    exit 0
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "SHORE-CHECK: FAIL (le jeu s'est fermé après $reached s de rive, voir $LOG)"
    tail -n 10 "$LOG"
    exit 1
  fi
done
echo "SHORE-CHECK: FAIL (délai dépassé : $reached s de rive en $waited s, voir $LOG)"
exit 1
