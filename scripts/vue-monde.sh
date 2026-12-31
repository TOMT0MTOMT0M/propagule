#!/usr/bin/env bash
# Point de vue nommé du monde ouvert (barreau 5, décision 291) : une image en 1080p par appel, graine 1.
# Usage : bash scripts/vue-monde.sh <lieu>[-sol|-haut] <sortie.png> [--hour=jour] [--weather=sec] [--quality=3] [--cap=90]
#         [--<drapeau d'un lot>=<valeur>, ex. --leaf-shade=off, passé tel quel au jeu]
# Lieux : plaine (hautes herbes), toundra (naissance de la graine 1), prairie, foret, ceux du banc (scripts/perf-open.sh). Vue : à hauteur d'œil (1,6 m) ;
#   -sol : 0,8 m, penchée vers le sol ; -haut : 25 m au-dessus du sol.
# --hour : jour (0,4 : soleil à 27°), soir (0,9 : 11°), crepuscule (1,5 : soleil couché), nuit (2), aube (2,6), ou le nombre
#   du jeu, 0 à 3. --weather : sec, pluie, neige, crue.
# --cap : 0 au nord, 90 à l'est. --quality : 0 à 3 (« ultra »), le même qu'au banc.
# Le vent est au même instant d'un lancement à l'autre : avant et après se comparent.
# --betes : avec les troupeaux (deux prises ne sont alors plus identiques ; `scripts/sonde/faune.gd --lieux=` dit où ils sont).
# --cle=<est,sud,haut,cap,angle,champ> : place la caméra autour du lieu (m et degrés), au lieu des trois vues toutes faites.
# L'image est compressée à la fin (.jpg à la place du .png) ; un fichier GARDER-PNG dans le dossier garde le .png.
# Rend « VUE-MONDE: PASS <image> », le nom du fichier qui reste, ou « VUE-MONDE: FAIL ». Journal : <image>.log, effacé si tout va.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
VIEW="${1:?lieu}"; OUT="${2:?sortie.png}"; shift 2
HOUR=0.4; WEATHER=sec; QUALITY=3; CAP=90; ESSAI=; MORE=(); KEY=; HERDS=--no-herds
for a in "$@"; do
  case "$a" in
    --betes) HERDS= ;; --cle=*) KEY="0:${a#*=}" ;;
    --hour=*) HOUR="${a#*=}" ;; --weather=*) WEATHER="${a#*=}" ;; --quality=*) QUALITY="${a#*=}" ;;
    --cap=*) CAP="${a#*=}" ;;
    --*=*) name="${a#--}"; ESSAI="$ESSAI,${name%%=*}"; MORE+=("$a") ;;
    *) echo "VUE-MONDE: FAIL (argument inconnu : $a)"; exit 2 ;;
  esac
done
[ -n "$ESSAI" ] && MORE+=("--essai=${ESSAI#,}")
case "$HOUR" in jour) HOUR=0.4 ;; soir) HOUR=0.9 ;; crepuscule) HOUR=1.5 ;; nuit) HOUR=2 ;; aube) HOUR=2.6 ;; esac
case "${VIEW%%-*}" in
  plaine) at=24,23784 ;; toundra) at=48408,27096 ;; prairie) at=41472,25500 ;; foret) at=44544,21000 ;;
  *) echo "VUE-MONDE: FAIL (lieu inconnu : $VIEW ; plaine, toundra, prairie ou foret)"; exit 2 ;;
esac
case "$VIEW" in
  *-sol) key="0:0,0,0.8,$CAP,-25,55" ;; *-haut) key="0:0,0,25,$CAP,-14,55" ;; *-*) echo "VUE-MONDE: FAIL (vue inconnue : $VIEW)"; exit 2 ;;
  *) key="0:0,0,1.6,$CAP,-5,60" ;;
esac
[ -n "$KEY" ] && key="$KEY"
mkdir -p "$(dirname "$OUT")"
ABS="$(cd "$(dirname "$OUT")" && pwd -W 2>/dev/null || pwd)/$(basename "$OUT")"
LOG="$OUT.log"; rm -f "$OUT" "$LOG"
WINDOW_VERDICT=VUE-MONDE # Tom joue : le jeton arrête ce script, « VUE-MONDE: REFUSED », code 75
. scripts/window-token.sh
. scripts/compresser-prises.sh
[ "$QUALITY" -ge 3 ] 2>/dev/null || WINDOW_REDUCED=1 # sous « ultra » : à côté d'une autre
window_photo_take "vue-monde $VIEW"
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
OWN="$MAIN/out/studio/tour-appdata-photo$WINDOW_TOKEN_SLOT"; mkdir -p "$OWN"
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"; export APPDATA
timeout "${VUE_TIMEOUT:-170}" python scripts/lance-rapport.py "$GODOT" --path godot --windowed --resolution 1920x1080 --fixed-fps 60 \
  --script res://tools/film/monde.gd -- --fresh --seed=1 --no-music $HERDS --at="$at" --cles="$key" \
  --hour="$HOUR" --weather="$WEATHER" --quality="$QUALITY" --image="$ABS" ${MORE[@]+"${MORE[@]}"} >"$LOG" 2>&1
CODE=$?
if grep -E "^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error|^FILM: FAIL" "$LOG" | grep -Ev "leaked at exit|still in use at exit|Leaked instance|Pages in use exist at exit|were never freed" >/dev/null; then
  echo "VUE-MONDE: FAIL (erreur, voir $LOG)"; grep -E -m 5 -A2 "^SCRIPT ERROR|^SHADER ERROR|^ERROR:|^FILM: FAIL" "$LOG"; rm -f "$OUT"; exit 1
fi
[ -s "$OUT" ] || { echo "VUE-MONDE: FAIL (image absente, code $CODE, voir $LOG)"; tail -n 8 "$LOG"; exit 1; }
window_token_release # la place de capture n'attend pas la compression
compress_shots "$OUT"
rm -f "$LOG"
echo "VUE-MONDE: PASS $SHOT_FILE"
