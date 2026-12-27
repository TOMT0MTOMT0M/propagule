#!/usr/bin/env bash
# Le satellite : une image du monde vu d'en haut, de la planète entière au sol (docs/technique/satellite.md).
# Usage : bash scripts/satellite.sh --lat=<°> --lon=<°> --alt=<m au-dessus du sol> --out=<image.png>
#   [--x=<m> --y=<m> à la place de lat/lon] [--cap=0] [--inclinaison=0] [--heure=11] [--seed=1]
#   [--nuages=0] [--size=1920x1080] [--couvert=1 : houppiers dessinés, 0 à 1]
#   --serie=<dossier> : le même point à 40 km, 15 km, 6 km, 4 km, 2 km, 1 km, 500 m et 200 m.
#   --film=<dossier>  : une descente de 40 km à 200 m, 120 images, et `ecarts.csv` (rupture = pic).
# Prend une place de capture ; réglages et cache à part, aucune partie lue ni écrite.
# Rend « SATELLITE: PASS <png ou dossier> » ou « SATELLITE: FAIL ». Journal : out/satellite.log.
set -u
HERE="$PWD"; cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
ARGS=(); GOAL=""; KIND=""; SIZE="1920x1080"
full() { case "$1" in /*|?:*) echo "$1" ;; *) echo "$HERE/$1" ;; esac; }
for one in "$@"; do
  case "$one" in
    --out=*) KIND=out; GOAL="$(full "${one#--out=}")" ;;
    --serie=*) KIND=serie; GOAL="$(full "${one#--serie=}")" ;;
    --film=*) KIND=film; GOAL="$(full "${one#--film=}")" ;;
    --size=*) SIZE="${one#--size=}" ;;
    *) ARGS+=("$one") ;;
  esac
done
[ -n "$GOAL" ] || { echo "SATELLITE: FAIL (il manque --out=, --serie= ou --film=)"; exit 1; }
mkdir -p out
if [ "$KIND" = out ]; then mkdir -p "$(dirname "$GOAL")"; rm -f "$GOAL"; LAST="$GOAL"
else mkdir -p "$GOAL"; fi
[ "$KIND" = serie ] && { LAST="$GOAL/00200.png"; rm -f "$LAST"; }
[ "$KIND" = film ] && { LAST="$GOAL/119.png"; rm -f "$LAST"; }
WHERE="$(cd "$(dirname "$GOAL")" && { pwd -W 2>/dev/null || pwd; })/$(basename "$GOAL")"
WINDOW_VERDICT=SATELLITE # Tom joue : le jeton arrête ce script, « SATELLITE: REFUSED », code 75
. scripts/window-token.sh
window_photo_take "satellite $KIND"
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
OWN="$MAIN/out/studio/tour-appdata-photo$WINDOW_TOKEN_SLOT"; mkdir -p "$OWN"
APPDATA="$(cd "$OWN" && { pwd -W 2>/dev/null || pwd; })"; export APPDATA
LOG="out/satellite-$WINDOW_TOKEN_SLOT.log"
timeout "${SATELLITE_TIMEOUT:-170}" "$GODOT" --path godot --windowed --resolution "$SIZE" \
  res://satellite/satellite.tscn -- "--$KIND=$WHERE" "--size=$SIZE" ${ARGS[@]+"${ARGS[@]}"} >"$LOG" 2>&1
cp -f "$LOG" out/satellite.log
if grep -E "SCRIPT ERROR|SHADER ERROR|ERROR:|Parse Error" "$LOG" | grep -Ev "leaked at exit|still in use at exit|Leaked instance|Pages in use exist at exit" >/dev/null; then
  echo "SATELLITE: FAIL (erreur, voir $LOG)"; grep -E -m 5 -A2 "SCRIPT ERROR|SHADER ERROR|ERROR:" "$LOG"; exit 1
fi
[ -s "$LAST" ] && grep -q "SATELLITE: DONE" "$LOG" || { echo "SATELLITE: FAIL (image absente, voir $LOG)"; tail -n 8 "$LOG"; exit 1; }
[ "$KIND" = film ] && grep "SATELLITE: film" "$LOG"
echo "SATELLITE: PASS $GOAL"
