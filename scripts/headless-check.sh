#!/usr/bin/env bash
# Barreau 2 de l'échelle de preuve : le jeu SANS AFFICHAGE, pilote automatique, temps abrégé,
# du menu jusqu'à la porte du monde ouvert (menu, globe, ouverture, cellule, Trame). Aucune fenêtre,
# aucune carte graphique : autant de lancements de front qu'on veut.
# LIMITE : ni le monde ouvert ni la rive ne tournent sans affichage (terrain cuit sur la carte graphique :
# « LANDSCAPE: no compute device ») et aucune erreur de shader n'apparaît ici. Pour eux et pour
# le rendu : scripts/world-check.sh et scripts/shore-check.sh (petite fenêtre).
# Usage : bash scripts/headless-check.sh [arguments du jeu en plus, ex. --start=play]
# À côté du jeu, pas après : les preuves de panne des sauvegardes (spec 046) et celle des peaux ratées
# (locomotion/skin_grown_proof.gd), chacune avec son dossier du joueur.
# Leur échec fait échouer le contrôle.
# Rend « HEADLESS-CHECK: PASS » ou « FAIL ». Journaux : out/headless-check.log, out/headless-check-<preuve>.log.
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
# Deux files, en priorité basse : cinq moteurs de front ralentissent le jeu, et le contrôle de plus d'une minute.
PROOFS=(verrou vies peau fichiers lignees strate)
proofs() {
  local proof play pid=""
  trap '[ -z "$pid" ] || kill "$pid" 2>/dev/null; exit 1' TERM
  for proof in "$@"; do
    case "$proof" in
      verrou) play=(res://game/save_lock_proof.gd) ;;
      fichiers) play=(res://game/save_safety_proof.gd -- --part=files) ;;
      lignees) play=(res://game/save_safety_proof.gd -- --part=lineages) ;;
      vies) play=(res://game/save_safety_proof.gd -- --part=lives) ;;
      strate) play=(res://game/progress/profile_proof.gd) ;;
      peau) play=(res://locomotion/skin_grown_proof.gd) ;;
    esac
    mkdir -p "$OWN/$proof"
    APPDATA="$APPDATA/$proof" nice -n 10 "$GODOT" --headless --path godot --script "${play[@]}" >"out/headless-check-$proof.log" 2>&1 &
    pid=$!; wait "$pid"
  done
}
for proof in "${PROOFS[@]}"; do rm -f "out/headless-check-$proof.log"; done
proofs "${PROOFS[@]:0:3}" & PROOFS_PIDS=($!)
proofs "${PROOFS[@]:3}" & PROOFS_PIDS+=($!)
trap 'kill "$PID" "${PROOFS_PIDS[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$OWN"' EXIT
# Ces preuves font échouer des écritures et une peau exprès : leurs « ERROR: » sont attendues, pas un script cassé.
saves() {
  # Un délai à elles, compté une fois le jeu arrivé : en priorité basse, elles traînent sur une machine chargée.
  local proof log late=0
  while kill -0 "${PROOFS_PIDS[0]}" 2>/dev/null || kill -0 "${PROOFS_PIDS[1]}" 2>/dev/null; do
    [ "$late" -lt "${HEADLESS_CHECK_SAVES_TIMEOUT:-600}" ] || { echo "sauvegardes : délai dépassé, $late s après le jeu"; return 1; }
    sleep 1; waited=$((waited + 1)); late=$((late + 1))
  done
  for proof in "${PROOFS[@]}"; do
    log="out/headless-check-$proof.log"
    if grep -qE "SCRIPT ERROR|Parse Error" "$log" || ! grep -qE "^(SAVE SAFETY|SKIN GROWN): PASS" "$log"; then
      echo "$log : $(grep -E "SCRIPT ERROR|Parse Error|^(SAVE SAFETY|SKIN GROWN): (NO|FAIL)|^  FAUX" "$log" | head -n 3 | tr '\n' ';')"; return 1
    fi
    # Un pont d'avant n'est pas un échec (la ronde pose le neuf), mais il ne prouve ni verrou ni vidage : on le dit.
    grep -q "^SAVE SAFETY: PASS (sans verrou" "$log" && mode=" SANS VERROU NI VIDAGE (pont d'avant)"
  done
  return 0
}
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
    game=$waited
    mode=""
    saves || { echo "HEADLESS-CHECK: FAIL (une preuve des sauvegardes ou des peaux, voir ci-dessus)"; exit 1; }
    echo "HEADLESS-CHECK: PASS (jusqu'à la $DOOR sans erreur, $game s, les sauvegardes et les peaux$mode, $waited s ; étapes : $(grep -cE '^(GLOBE|OPENING|GAME|GUIDE|TRAME|SHORE):' "$LOG") lignes)"
    exit 0
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "HEADLESS-CHECK: FAIL (le jeu s'est fermé après $waited s, voir $LOG)"; tail -n 8 "$LOG"; exit 1
  fi
done
echo "HEADLESS-CHECK: FAIL (délai dépassé avant la $DOOR, $waited s, voir $LOG)"
grep -E '^(GLOBE|OPENING|GAME|GUIDE|TRAME|SHORE)' "$LOG" | tail -n 3
exit 1
