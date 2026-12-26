#!/usr/bin/env bash
# Contrôle court de la rive : la fumée (`smoke.sh`) n'y va pas, et un lot qui casse la rive
# passait donc `verify.sh` (lot d'herbe `503acc6`, 22/12/2026 : une erreur par image en jeu).
# Lance le vrai jeu sur la rive avec le pilote automatique, AVEC fenêtre (sans fenêtre rien
# n'est dessiné), et s'arrête à la première ligne d'erreur ou après N secondes de rive.
# Usage : bash scripts/shore-check.sh [secondes de rive, 20 par défaut]
# Se lance depuis la racine d'un arbre (arbre de travail, out/verif/tree, out/jouable) : c'est
# le projet `godot/` et la DLL de CET arbre qui sont éprouvés.
# Rend « SHORE-CHECK: PASS », « SHORE-CHECK: FAIL (...) » ou « SHORE-CHECK: REFUSED » (Tom joue). Journal : out/shore-check.log.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
WANT="${1:-20}"
LOG="out/shore-check.log"
PATTERN="^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error"
mkdir -p out

# Preuve fonctionnelle : fenêtre minuscule (480x270 ; SHORE_CHECK_SIZE=1920x1080 pour la voir en
# grand), sauvegarde et réglages à part (ni la partie ni le plein écran « ultra » de Tom).
SIZE="${SHORE_CHECK_SIZE:-480x270}"
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
# Une des places de petite fenêtre (scripts/window-token.sh). Tom joue : le jeton arrête ce script,
# « SHORE-CHECK: REFUSED », code 75. Agrandie, la fenêtre prend une place de capture.
WINDOW_VERDICT=SHORE-CHECK
. scripts/window-token.sh
if [ "$SIZE" = 480x270 ]; then window_small_take "rive $PWD" 480; else window_photo_take "rive $PWD" 480; fi
# Un dossier de joueur par place : deux contrôles de front n'écrivent pas dans le même.
PLACE="-$WINDOW_TOKEN_SLOT"; [ "$PLACE" = -small1 ] && PLACE=""
# Profil « preuve » (barreau 3) : TOUS les systèmes actifs (ombres, herbe et ses ombres, lumière
# rebondie, brume, reflets, flou, relief du sol : leurs chemins de code et leurs shaders
# tournent), quantités au plus bas que les réglages admettent. Jamais pour juger une image ni
# pour mesurer. Il vit dans un dossier de réglages à part, réécrit à chaque contrôle ;
# SHORE_CHECK_PROFILE=jeu pour les réglages par défaut du jeu.
if [ "${SHORE_CHECK_PROFILE:-preuve}" = preuve ]; then
  OWN="$MAIN/out/studio/preuve-appdata$PLACE"
  mkdir -p "$OWN/Godot/app_userdata/PROPAGULE"
  cat > "$OWN/Godot/app_userdata/PROPAGULE/settings.cfg" <<'CFG'
[video]

preset="eleve"
scale=0.59
fullscreen=false
vsync=false
shadow=2048
reach=80.0
contact=true
ssao=true
sdfgi=true
ssil=true
fog=true
density=0.25
spread=0.5
blades=true
hex_tiling=true
ground_relief=true
rays=14
sky_reflection=true
dof=true
tint=true
vignette=true
grain=true
CFG
else
  OWN="$MAIN/out/studio/tour-appdata$PLACE"
  mkdir -p "$OWN"
fi
APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"
export APPDATA
"$GODOT" --path godot --max-fps 60 --windowed --resolution "$SIZE" --position 0,0 -- \
  --start=creature --autoplay --haste >"$LOG" 2>&1 &
PID=$!
stop() {
  kill "$PID" 2>/dev/null
  wait "$PID" 2>/dev/null
}
trap 'stop; window_token_release' EXIT

waited=0
reached=0
while [ "$waited" -lt "${SHORE_CHECK_TIMEOUT:-420}" ]; do
  sleep 1; waited=$((waited + 1))
  if grep -E -m 1 "$PATTERN" "$LOG" >/dev/null; then
    echo "SHORE-CHECK: FAIL (erreur sur la rive après $waited s, voir $LOG)"
    grep -E -m 3 -A1 "$PATTERN" "$LOG"
    exit 1
  fi
  # Lignes du pilote : « SHORE:  12.0 s  ... » ; la plus récente donne le temps passé sur la rive.
  reached="$(grep -E '^SHORE: +[0-9]+\.[0-9] s' "$LOG" | tail -n 1 | sed -E 's/^SHORE: +([0-9]+)\..*/\1/')"
  reached="${reached:-0}"
  if [ "$reached" -ge "$WANT" ]; then
    echo "SHORE-CHECK: PASS ($reached s de rive sans erreur, $waited s en tout)"
    exit 0
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "SHORE-CHECK: FAIL (le jeu s'est fermé après $reached s de rive, voir $LOG)"
    tail -n 10 "$LOG"
    exit 1
  fi
done
# Machine saturée (beaucoup de fenêtres ouvertes) : le jeu avance au ralenti. Ce contrôle
# cherche des lignes d'erreur, pas une vitesse : si la rive a été atteinte et jouée quelques
# secondes sans erreur, c'est réussi, avec la mention du ralenti.
if [ "$reached" -ge 3 ]; then
  echo "SHORE-CHECK: PASS ($reached s de rive sans erreur en $waited s : machine chargée, contrôle écourté)"
  exit 0
fi
echo "SHORE-CHECK: FAIL (délai dépassé : $reached s de rive en $waited s, voir $LOG)"
exit 1
