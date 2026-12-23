#!/usr/bin/env bash
# Point de vue nommé (barreau 5) : une image de la rive en 1080p, pleine qualité, par appel.
# Usage : bash scripts/vue.sh <vue> <sortie.png> [--site=<lieu>] [--hour=15] [--weather=clear] [--quality=2]
# Vues : depart, pre, rive, bord, versant, travers, rocher, m2, m20, m200, ruine, gite, voute (godot/tools/viewpoint.gd).
# Prend le jeton des fenêtres lourdes ; réglages par défaut et sauvegarde à part.
# Rend « VUE: PASS <png> » ou « VUE: FAIL ». Journal : out/vue.log.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
VIEW="${1:?vue}"; OUT="${2:?sortie.png}"; shift 2
mkdir -p "$(dirname "$OUT")" out
ABS="$(cd "$(dirname "$OUT")" && pwd -W 2>/dev/null || pwd)/$(basename "$OUT")"
rm -f "$OUT"
. scripts/window-token.sh
window_token_take "vue $VIEW"
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
mkdir -p "$MAIN/out/studio/tour-appdata"
APPDATA="$(cd "$MAIN/out/studio/tour-appdata" && pwd -W 2>/dev/null || pwd)"; export APPDATA
timeout "${VUE_TIMEOUT:-170}" "$GODOT" --path godot --windowed --resolution 1920x1080 --fixed-fps 60 \
  --script res://tools/viewpoint.gd -- "--view=$VIEW" "--out=$ABS" "$@" >out/vue.log 2>&1
if grep -E "^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error" out/vue.log | grep -Ev "leaked at exit|still in use at exit|Leaked instance" >/dev/null; then
  echo "VUE: FAIL (erreur, voir out/vue.log)"; grep -E -m 5 -A2 "^SCRIPT ERROR|^SHADER ERROR|^ERROR:" out/vue.log; rm -f "$OUT"; exit 1
fi
[ -s "$OUT" ] || { echo "VUE: FAIL (image absente, voir out/vue.log)"; tail -n 8 out/vue.log; exit 1; }
echo "VUE: PASS $OUT"
