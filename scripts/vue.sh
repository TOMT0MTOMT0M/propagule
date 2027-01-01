#!/usr/bin/env bash
# Point de vue nommé (barreau 5) : une image de la rive en 1080p, pleine qualité, par appel.
# Usage : bash scripts/vue.sh <vue> <sortie.png> [--site=<lieu>] [--hour=15] [--weather=clear] [--quality=2]
# Vues : depart, pre, rive, bord, versant, travers, rocher, m2, m20, m200, ruine, gite, voute (godot/tools/viewpoint.gd).
# Prend une place de capture ; réglages par défaut et sauvegarde à part.
# L'image est compressée à la fin (.jpg à la place du .png) ; un fichier GARDER-PNG dans le dossier garde le .png.
# Rend « VUE: PASS <image> », le nom du fichier qui reste, ou « VUE: FAIL ». Journal : out/vue.log.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
VIEW="${1:?vue}"; OUT="${2:?sortie.png}"; shift 2
mkdir -p "$(dirname "$OUT")" out
ABS="$(cd "$(dirname "$OUT")" && pwd -W 2>/dev/null || pwd)/$(basename "$OUT")"
rm -f "$OUT"
WINDOW_VERDICT=VUE # Tom joue : le jeton arrête ce script, « VUE: REFUSED », code 75
. scripts/window-token.sh
. scripts/compresser-prises.sh
window_photo_take "vue $VIEW"
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
OWN="$MAIN/out/studio/tour-appdata-photo$WINDOW_TOKEN_SLOT"; mkdir -p "$OWN"
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"; export APPDATA
timeout "${VUE_TIMEOUT:-170}" python scripts/lance-rapport.py "$GODOT" --path godot --windowed --resolution 1920x1080 --fixed-fps 60 \
  --script res://tools/viewpoint.gd -- "--view=$VIEW" "--out=$ABS" "$@" >out/vue.log 2>&1
if grep -E "^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error" out/vue.log | grep -Ev "leaked at exit|still in use at exit|Leaked instance|Pages in use exist at exit" >/dev/null; then
  echo "VUE: FAIL (erreur, voir out/vue.log)"; grep -E -m 5 -A2 "^SCRIPT ERROR|^SHADER ERROR|^ERROR:" out/vue.log; rm -f "$OUT"; exit 1
fi
[ -s "$OUT" ] || { echo "VUE: FAIL (image absente, voir out/vue.log)"; tail -n 8 out/vue.log; exit 1; }
window_token_release # la place de capture n'attend pas la compression
compress_shots "$OUT"
echo "VUE: PASS $SHOT_FILE"
