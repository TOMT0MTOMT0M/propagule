#!/usr/bin/env bash
# Coût d'un shader neuf face à l'ancien, en « élevé » 1080p, dans le même processus (mesure appariée).
# Prend les deux places de fenêtre, moins d'une minute : réservé à dir-technique. L'écart ne vaut que si
# l'interquartile est serré ; sinon une autre fenêtre tournait, recommencer.
# Usage : bash scripts/paire-shader.sh <neuf>:<ancien>[,<neuf>:<ancien>] [--view=ruine|gite|m2|m20|cellule] [--site=<lieu>]
#   Vue cellule : ajouter `--demo --tier=3 --seed=7`. Noms de fichiers dans godot/landscape/shaders ou godot/shaders ; l'ancien peut être une copie posée à côté le temps de
#   la mesure (ne pas la commiter). Rend « PAIR: … diff +0.12 ms (…) » ou « PAIR: FAIL ».
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
SWAP="${1:?neuf.gdshader:ancien.gdshader}"; shift
WINDOW_VERDICT=PAIR # Tom joue : le jeton arrête ce script, « PAIR: REFUSED », code 75
. scripts/window-token.sh
window_token_take_all "paire $SWAP (mesure, 1 min)"
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
OWN="$MAIN/out/studio/tour-appdata"; [ "$WINDOW_TOKEN_SLOT" = 2 ] && OWN="$OWN-2"
mkdir -p "$OWN" out; LOG="out/paire-$$.log"
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)" timeout 150 "$GODOT" --path godot --windowed --resolution 1920x1080 \
  --script res://tools/shader_pair.gd -- "--swap=$SWAP" "$@" >"$LOG" 2>&1
if grep -E "^SCRIPT ERROR|^SHADER ERROR|Parse Error" "$LOG" >/dev/null || ! grep -q '^PAIR: view' "$LOG"; then
  echo "PAIR: FAIL (voir $LOG)"; grep -E -m 3 -A2 "^SCRIPT ERROR|^SHADER ERROR|^ERROR:" "$LOG"; exit 1
fi
grep '^PAIR: view' "$LOG"; rm -f "$LOG"
