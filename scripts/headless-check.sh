#!/usr/bin/env bash
# Barreau 2 de l'échelle de preuve : le jeu SANS AFFICHAGE, pilote automatique, temps abrégé,
# du menu jusqu'à la porte du monde ouvert (menu, globe, ouverture, cellule, Trame). Aucune fenêtre,
# aucune carte graphique : autant de lancements de front qu'on veut.
# LIMITE : ni le monde ouvert ni la rive ne tournent sans affichage (terrain cuit sur la carte graphique :
# « LANDSCAPE: no compute device ») et aucune erreur de shader n'apparaît ici. Pour eux et pour
# le rendu : scripts/world-check.sh et scripts/shore-check.sh (petite fenêtre).
# Usage : bash scripts/headless-check.sh [arguments du jeu en plus, ex. --start=play]
# Rend « HEADLESS-CHECK: PASS » ou « FAIL ». Journal : out/headless-check.log.
set -u
cd "$(dirname "$0")/.."
# Tom joue (out/studio/TOM-JOUE dans l'arbre principal) : rien ne part, même sans affichage (26/12/2026).
if [ -e "$(cd "$(git rev-parse --git-common-dir)/.." && pwd)/out/studio/TOM-JOUE" ]; then
  echo "HEADLESS-CHECK: REFUSED (Tom joue, rien lancé)"; exit 75
fi
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
LOG="out/headless-check.log"
mkdir -p out
# Sauvegarde et réglages propres à CE lancement (plusieurs contrôles de front).
OWN="$(mktemp -d)"
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"; export APPDATA
python scripts/lance-rapport.py "$GODOT" --headless --path godot -- --autoplay --haste "$@" >"$LOG" 2>&1 &
PID=$!
trap 'kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; rm -rf "$OWN"' EXIT
# Chaque erreur et sa ligne « at: » sur une seule ligne. Écartées : le nom des touches, sans objet sans écran, et
# les fuites signalées par le moteur à la fermeture (le parcours ferme le jeu lui-même ; mêmes motifs que tour.sh).
errors() {
  awk '
    /^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error/ { if (held != "") print held; held = $0; next }
    held != "" { if ($0 ~ /^ +at: /) held = held "\t" $0; print held; held = "" }
    END { if (held != "") print held }' "$LOG" |
    grep -Ev "Not supported by this display server|RID allocations of type|resources still in use at exit|Leaked instance|were leaked at exit|were never freed|Pages in use exist at exit"
}
# « no compute device » s'écrit aussi à la porte du monde ouvert, avant la fin du parcours : cette ligne ne
# suffit que si l'on part droit sur la rive ou dans le monde.
DONE="^GAME: end of the tour"; DOOR="porte du monde ouvert"
case " $* " in
  *" --start=creature "*) DONE="$DONE|^LANDSCAPE: no compute device"; DOOR="porte de la rive" ;;
  *" --world="*) DONE="$DONE|^LANDSCAPE: no compute device" ;;
esac
waited=0
while [ "$waited" -lt "${HEADLESS_CHECK_TIMEOUT:-300}" ]; do
  sleep 1; waited=$((waited + 1))
  if [ -n "$(errors | head -n 1)" ]; then
    echo "HEADLESS-CHECK: FAIL (erreur après $waited s, voir $LOG)"
    errors | sort | uniq -c | sort -rn | head -n 5
    exit 1
  fi
  if grep -Eq "$DONE" "$LOG"; then
    echo "HEADLESS-CHECK: PASS (jusqu'à la $DOOR sans erreur, $waited s ; étapes : $(grep -cE '^(GLOBE|OPENING|GAME|GUIDE|TRAME|SHORE):' "$LOG") lignes)"
    exit 0
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "HEADLESS-CHECK: FAIL (le jeu s'est fermé après $waited s, voir $LOG)"; tail -n 8 "$LOG"; exit 1
  fi
done
echo "HEADLESS-CHECK: FAIL (délai dépassé avant la $DOOR, $waited s, voir $LOG)"
grep -E '^(GLOBE|OPENING|GAME|GUIDE|TRAME|SHORE)' "$LOG" | tail -n 3
exit 1
