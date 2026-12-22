#!/usr/bin/env bash
# Parcours automatique du jeu, du menu à l'aube, avec fenêtre (sans fenêtre rien n'est dessiné).
# La fumée (`smoke.sh`) ne va pas sur la rive : ce script est le contrôle d'intégration.
# Rend « TOUR: PASS » seulement si le parcours va au bout sans ligne d'erreur dans le log.
# Usage : bash scripts/tour.sh [dossier de sortie] [arguments du jeu en plus, ex. --start=creature]
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
OUT="${1:-out/tour}"
shift 2>/dev/null || true
mkdir -p "$OUT"
ABS="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)"
LOG="$OUT/run.log"

timeout "${TOUR_TIMEOUT:-900}" "$GODOT" --path godot --max-fps 60 -- \
  --autoplay --haste "--shots=$ABS" "$@" >"$LOG" 2>&1
CODE=$?

PATTERN="^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error"
# Fuites signalées par le moteur à la fermeture : notées, pas bloquantes.
LEAKS="RID allocations of type|resources still in use at exit|Leaked instance|were leaked at exit"
ERRORS=$(grep -E "$PATTERN" "$LOG" | grep -Ev "$LEAKS" | wc -l)
echo "TOUR: $(ls "$OUT" | grep -c '\.png$') captures, $ERRORS lignes d'erreur, code $CODE"
if [ "$ERRORS" -gt 0 ]; then
  echo "TOUR: FAIL (erreurs dans $LOG)"
  grep -E -A1 "$PATTERN" "$LOG" | grep -Ev "$LEAKS" | grep -v "^--" | paste - - | sort | uniq -c | sort -rn | head -n 20
  exit 1
fi
if [ "$CODE" -eq 124 ]; then echo "TOUR: FAIL (délai dépassé)"; exit 1; fi
if ! grep -q "GAME: end of the tour" "$LOG"; then
  echo "TOUR: FAIL (le parcours n'est pas allé au bout)"; tail -n 15 "$LOG"; exit 1
fi
grep -Eq "$LEAKS" "$LOG" && echo "TOUR: fuites à la fermeture (non bloquant, voir $LOG)"
echo "TOUR: PASS"
