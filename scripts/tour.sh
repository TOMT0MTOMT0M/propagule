#!/usr/bin/env bash
# Parcours automatique du jeu avec fenêtre (sans fenêtre rien n'est dessiné). Du menu au monde ouvert ;
# avec `--start=creature`, l'ancienne rive, de la première gorgée à l'aube et à la portée.
# Rend « TOUR: PASS » seulement si le parcours va au bout sans ligne d'erreur dans le log.
# Le parcours COMPLET est réservé à la ronde de dir-technique (scripts/ronde.sh, TOUR_ROUND=1) :
# il garde une place dix minutes. Tout autre appel est un parcours COURT : `--start=<étape>` et
# `--seconds=<120 au plus>` obligatoires ; il s'arrête à cette durée et rend « TOUR: PARTIAL »
# (aucune erreur pendant N s, ce n'est pas un parcours complet) ou « TOUR: FAIL ».
# Usage : bash scripts/tour.sh <dossier> --start=creature --seconds=90 [--shots-full] [arguments du jeu]
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
OUT="${1:-out/tour}"
shift 2>/dev/null || true
mkdir -p "$OUT"
ABS="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)"
LOG="$OUT/run.log"

ROUND="${TOUR_ROUND:-0}"
SECONDS_ASKED=""; START=""
for a in "$@"; do
  case "$a" in --seconds=*) SECONDS_ASKED="${a#--seconds=}" ;; --start=*) START="${a#--start=}" ;; esac
done
if [ "$ROUND" != 1 ]; then
  case "$SECONDS_ASKED" in "" | *[!0-9]*) SECONDS_ASKED=999 ;; esac
  if [ -z "$START" ] || [ "$SECONDS_ASKED" -gt 120 ]; then
    echo "TOUR: REFUSED (parcours court seulement : --start=<étape> et --seconds=<120 au plus> ; le parcours complet est à la ronde de dir-technique. Preuve d'un lot : scripts/verify-commit.sh ; image : scripts/vue.sh)"
    exit 2
  fi
  LIMIT=$((SECONDS_ASKED + 50)) # chargement compris ; garde de la place : 180 s au plus
  [ "$LIMIT" -gt 170 ] && LIMIT=170
  HOLD=180
else
  LIMIT="${TOUR_TIMEOUT:-900}"
  HOLD=$((LIMIT + 60))
fi
# Place de fenêtre lourde (scripts/window-token.sh), commune à tous les arbres.
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
WINDOW_VERDICT=TOUR # Tom joue : le jeton arrête ce script, « TOUR: REFUSED », code 75
. scripts/window-token.sh
. scripts/compresser-prises.sh
window_token_take "tour $OUT" "$HOLD"
# Sauvegarde et réglages à part : les parcours ne touchent ni la partie ni les réglages de Tom
# (sous Windows, user:// suit APPDATA). Dossier gardé d'un parcours à l'autre (cache de
# shaders chaud) ; TOUR_OWN_SAVE=0 pour jouer avec le user:// commun.
if [ "${TOUR_OWN_SAVE:-1}" = 1 ]; then
  # Une sauvegarde par place : deux parcours de front ne s'écrivent pas dessus.
  OWN="$MAIN/out/studio/tour-appdata"; [ "$WINDOW_TOKEN_SLOT" = 2 ] && OWN="$OWN-2"
  mkdir -p "$OWN"
  APPDATA="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"
  export APPDATA
fi

# Taille de la fenêtre : minuscule par défaut (preuve fonctionnelle, on ne lit que le verdict ;
# les captures sont alors en 480x270). `--shots-full` (ou TOUR_SIZE=1920x1080) : 1080p, pour
# des images à regarder ou à montrer. Une mesure de performance ne se prend jamais en petit.
SIZE="${TOUR_SIZE:-480x270}"
ARGS=()
for a in "$@"; do
  if [ "$a" = "--shots-full" ]; then SIZE=1920x1080; else ARGS+=("$a"); fi
done
case " ${ARGS[*]:-} " in *" --perf="*) SIZE=1920x1080 ;; esac
timeout "$LIMIT" python scripts/lance-rapport.py "$GODOT" --path godot --max-fps 60 --windowed --resolution "$SIZE" --position 0,0 -- \
  --autoplay --haste "--shots=$ABS" ${ARGS[@]+"${ARGS[@]}"} >"$LOG" 2>&1
CODE=$?
# Images compressées, parcours réussi ou non (GARDER-PNG dans le dossier pour garder les .png).
# La ronde garde sa place jusqu'au bout : personne ne s'intercale entre ses deux parcours.
[ "$ROUND" = 1 ] || window_token_release
compress_shots "$OUT"

PATTERN="^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error"
# Fuites signalées par le moteur à la fermeture : notées, pas bloquantes.
LEAKS="RID allocations of type|resources still in use at exit|Leaked instance|were leaked at exit|were never freed|Pages in use exist at exit"
ERRORS=$(grep -E "$PATTERN" "$LOG" | grep -Ev "$LEAKS" | wc -l)
echo "TOUR: $(ls "$OUT" | grep -Ec '\.(png|jpg)$') captures, $ERRORS lignes d'erreur, code $CODE"
if [ "$ERRORS" -gt 0 ]; then
  echo "TOUR: FAIL (erreurs dans $LOG)"
  grep -E -A1 "$PATTERN" "$LOG" | grep -Ev "$LEAKS" | grep -v "^--" | paste - - | sort | uniq -c | sort -rn | head -n 20
  exit 1
fi
if [ "$ROUND" != 1 ]; then
  # Parcours court : l'étape demandée doit avoir été atteinte et jouée sans erreur.
  if [ "$CODE" -ne 124 ] && [ "$CODE" -ne 0 ]; then echo "TOUR: FAIL (le jeu s'est fermé, code $CODE)"; tail -n 10 "$LOG"; exit 1; fi
  if [ "$START" = creature ] && ! grep -Eq '^SHORE: +[0-9]+\.[0-9] s' "$LOG"; then echo "TOUR: FAIL (rive jamais atteinte en $LIMIT s)"; exit 1; fi
  echo "TOUR: PARTIAL (étape $START, $LIMIT s au plus, aucune erreur ; pas un parcours complet)"
  exit 0
fi
if [ "$CODE" -eq 124 ]; then echo "TOUR: FAIL (délai dépassé)"; exit 1; fi
if ! grep -q "GAME: end of the tour" "$LOG"; then
  echo "TOUR: FAIL (le parcours n'est pas allé au bout)"; tail -n 15 "$LOG"; exit 1
fi
grep -Eq "$LEAKS" "$LOG" && echo "TOUR: fuites à la fermeture (non bloquant, voir $LOG)"
# Étapes attendues d'un parcours complet (noms des captures). Chaque parcours tire une autre
# partie : une rencontre peut manquer sans que rien soit cassé, mais le verdict le dit, et
# plusieurs parcours de suite sans la même étape sont une régression à chercher.
if [ "$START" = creature ]; then
  STEPS="07-boire 08-manger 08-creuser 09-chasseuse 09-charge 10-crepuscule 10-nuit 11-gite 12-aube 12-portee"
else
  STEPS="00-menu 00-lignees 00-allure 01-lieu 1-debut 2-manger 3-ebauches palier 05-bilan 06-passage
06a-etiage 06d-lumiere 06e-trame 06e-trame-1-os 06e-trame-2-chair 06e-trame-4-robe 13-monde-garder
14-surface 15-sous-l-eau 16-recentrage 17-nuit"
  if ! grep -q "^OPEN WORLD: open" "$LOG"; then echo "TOUR: FAIL (le monde ouvert ne s'est jamais ouvert)"; exit 1; fi
fi
MISSED=""
for s in $STEPS; do [ -f "$OUT/$s.png" ] || [ -f "$OUT/$s.jpg" ] || MISSED="$MISSED $s"; done
if [ -n "$MISSED" ]; then echo "TOUR: PASS, étapes non vues :$MISSED"; else echo "TOUR: PASS (toutes les étapes vues)"; fi
