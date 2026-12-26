#!/usr/bin/env bash
# Capture d'une scène Godot AVEC fenêtre (--headless ne dessine rien), en 1920x1080,
# à pas de temps fixe. Usage :
#   scripts/shot.sh <scène> <sortie.png> [graine] [images_à_attendre] [palier]
# SHOT_ARGS ajoute des arguments pour la scène, par exemple SHOT_ARGS="--mock".
# Un code 0 de Godot ne prouve rien : on exige un log propre, un PNG et une image non unie.
set -u
# Un échec ne laisse jamais de PNG : on le prendrait pour une bonne capture.
fail() { rm -f "$OUT"; exit 1; }
cd "$(dirname "$0")/.."
# Godot 4.8 (ADR 0004). GODOT4_BIN global sert a un autre projet reste en 4.7.2 : on ne le lit pas ici.
GODOT4_BIN="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
if [ $# -lt 2 ]; then
  echo "usage: shot.sh <scène> <sortie.png> [graine] [images] [palier]"; exit 2
fi
SCENE="$1"; OUT="$2"; SEED="${3:-7}"; FRAMES="${4:-150}"; TIER="${5:-}"
case "$SCENE" in res://*) ;; godot/*) SCENE="res://${SCENE#godot/}" ;; *) SCENE="res://$SCENE" ;; esac
mkdir -p "$(dirname "$OUT")" out
LOG="out/shot.log"
rm -f "$OUT"
ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
command -v cygpath >/dev/null && ABS="$(cygpath -m "$ABS")"

ARGS=("--scene=$SCENE" "--out=$ABS" "--frames=$FRAMES" "--seed=$SEED" "--demo")
[ -n "$TIER" ] && ARGS+=("--tier=$TIER")
# shellcheck disable=SC2206
ARGS+=(${SHOT_ARGS:-})

# Capture en 1080p : une place de capture (jeton, scripts/window-token.sh).
WINDOW_VERDICT=SHOT # Tom joue : le jeton arrête ce script, « SHOT: REFUSED », code 75
. scripts/window-token.sh
window_photo_take "shot $SCENE"
timeout "${SHOT_TIMEOUT:-90}" "$GODOT4_BIN" --path godot --windowed --resolution 1920x1080 \
  --fixed-fps 60 --script res://scripts/shot.gd -- "${ARGS[@]}" >"$LOG" 2>&1
CODE=$?

if grep -E "SCRIPT ERROR|SHADER ERROR|ERROR:|Parse Error" "$LOG" >/dev/null; then
  echo "SHOT: FAIL (erreur dans le log)"
  grep -E -m 10 -A 3 "SCRIPT ERROR|SHADER ERROR|ERROR:|Parse Error" "$LOG"
  fail
fi
if [ "$CODE" -eq 124 ]; then echo "SHOT: FAIL (délai dépassé)"; fail; fi
if [ "$CODE" -ne 0 ]; then echo "SHOT: FAIL (code $CODE)"; tail -n 20 "$LOG"; fail; fi
if [ ! -s "$OUT" ]; then echo "SHOT: FAIL (PNG absent)"; tail -n 20 "$LOG"; fail; fi

PYTHONIOENCODING=utf-8 python - "$OUT" <<'PY' || fail
import sys
from PIL import Image, ImageFilter, ImageStat

image = Image.open(sys.argv[1]).convert("RGB")
if image.size != (1920, 1080):
    sys.exit(f"SHOT: FAIL (taille {image.size})")
# Flou d'abord : le grain du capteur ne doit pas faire passer une image vide.
small = image.resize((480, 270)).filter(ImageFilter.GaussianBlur(2)).convert("L")
stat = ImageStat.Stat(small)
spread = stat.extrema[0][1] - stat.extrema[0][0]
print(f"SHOT: écart-type {stat.stddev[0]:.1f}, étendue {spread}")
if stat.stddev[0] < 3.0 or spread < 20:
    sys.exit("SHOT: FAIL (image unie)")
PY
grep -E "^CELL_PROOF" "$LOG"
echo "SHOT: PASS $OUT"
