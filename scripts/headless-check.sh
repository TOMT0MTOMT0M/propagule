#!/usr/bin/env bash
# Barreau 2 de l'échelle de preuve : le jeu SANS AFFICHAGE, pilote automatique, temps abrégé,
# du menu jusqu'à la porte de la rive (menu, globe, ouverture, cellule, Trame). Aucune fenêtre,
# aucune carte graphique : autant de lancements de front qu'on veut.
# LIMITE : la rive ne tourne pas sans affichage (son terrain est cuit sur la carte graphique :
# « LANDSCAPE: no compute device ») et aucune erreur de shader n'apparaît ici. Pour la rive et
# le rendu : scripts/shore-check.sh (petite fenêtre).
# Usage : bash scripts/headless-check.sh [arguments du jeu en plus, ex. --start=play]
# Rend « HEADLESS-CHECK: PASS » ou « FAIL ». Journal : out/headless-check.log.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
LOG="out/headless-check.log"
mkdir -p out
# Sauvegarde et réglages propres à CE lancement (plusieurs contrôles de front).
OWN="$(mktemp -d)"
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"; export APPDATA
"$GODOT" --headless --path godot -- --autoplay --haste "$@" >"$LOG" 2>&1 &
PID=$!
trap 'kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; rm -rf "$OWN"' EXIT
# Erreurs propres au mode sans écran, sans objet en jeu : nom des touches du clavier.
errors() {
  grep -E -A1 "^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error" "$LOG" | grep -v '^--' | paste - - |
    grep -Ev "Not supported by this display server"
}
waited=0
while [ "$waited" -lt "${HEADLESS_CHECK_TIMEOUT:-300}" ]; do
  sleep 1; waited=$((waited + 1))
  if [ -n "$(errors | head -n 1)" ]; then
    echo "HEADLESS-CHECK: FAIL (erreur après $waited s, voir $LOG)"
    errors | sort | uniq -c | sort -rn | head -n 5
    exit 1
  fi
  if grep -Eq "^LANDSCAPE: no compute device|^GAME: end of the tour" "$LOG"; then
    echo "HEADLESS-CHECK: PASS (menu → porte de la rive sans erreur, $waited s ; étapes : $(grep -cE '^(GLOBE|OPENING|GAME|GUIDE|TRAME|SHORE):' "$LOG") lignes)"
    exit 0
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "HEADLESS-CHECK: FAIL (le jeu s'est fermé après $waited s, voir $LOG)"; tail -n 8 "$LOG"; exit 1
  fi
done
echo "HEADLESS-CHECK: FAIL (délai dépassé avant la rive, $waited s, voir $LOG)"
grep -E '^(GLOBE|OPENING|GAME|GUIDE|TRAME|SHORE)' "$LOG" | tail -n 3
exit 1
