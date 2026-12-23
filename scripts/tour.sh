#!/usr/bin/env bash
# Parcours automatique du jeu, du menu à l'aube, avec fenêtre (sans fenêtre rien n'est dessiné).
# La fumée (`smoke.sh`) ne va pas sur la rive : ce script est le contrôle d'intégration.
# Rend « TOUR: PASS » seulement si le parcours va au bout sans ligne d'erreur dans le log.
# Usage : bash scripts/tour.sh [dossier de sortie] [--shots-full] [arguments du jeu en plus, ex. --start=creature]
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
OUT="${1:-out/tour}"
shift 2>/dev/null || true
mkdir -p "$OUT"
ABS="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)"
LOG="$OUT/run.log"

# File d'attente : un seul parcours complet à la fois sur la machine (trois en parallèle
# s'étouffent : 1 s de jeu par minute, délai dépassé sans erreur). Verrou commun à tous les
# arbres (arbre de travail, out/verif/tree, out/jouable...), dans l'arbre principal. Il ne vaut
# que pour les parcours : captures courtes et bancs restent libres. Verrou de plus de 20 min :
# périmé, ignoré.
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
QUEUE="$MAIN/out/studio/window.lock"
mkdir -p "$MAIN/out/studio"
waited=0
until mkdir "$QUEUE" 2>/dev/null; do
  if [ -n "$(find "$QUEUE" -maxdepth 0 -mmin +20 2>/dev/null)" ]; then
    echo "TOUR: verrou périmé (plus de 20 min), repris"
    rmdir "$QUEUE" 2>/dev/null
    continue
  fi
  [ "$waited" -eq 0 ] && echo "TOUR: un autre parcours tourne, j'attends mon tour"
  sleep 10; waited=$((waited + 10))
done
trap 'rmdir "$QUEUE" 2>/dev/null' EXIT
# Sauvegarde et réglages à part : les parcours ne touchent ni la partie ni les réglages de Tom
# (sous Windows, user:// suit APPDATA). Dossier gardé d'un parcours à l'autre (cache de
# shaders chaud) ; TOUR_OWN_SAVE=0 pour jouer avec le user:// commun.
if [ "${TOUR_OWN_SAVE:-1}" = 1 ]; then
  mkdir -p "$MAIN/out/studio/tour-appdata"
  APPDATA="$(cd "$MAIN/out/studio/tour-appdata" && pwd -W 2>/dev/null || pwd)"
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
timeout "${TOUR_TIMEOUT:-900}" "$GODOT" --path godot --max-fps 60 --windowed --resolution "$SIZE" --position 0,0 -- \
  --autoplay --haste "--shots=$ABS" ${ARGS[@]+"${ARGS[@]}"} >"$LOG" 2>&1
CODE=$?

PATTERN="^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error"
# Fuites signalées par le moteur à la fermeture : notées, pas bloquantes.
LEAKS="RID allocations of type|resources still in use at exit|Leaked instance|were leaked at exit"
ERRORS=$(grep -E "$PATTERN" "$LOG" | grep -Ev "$LEAKS" | wc -l)
echo "TOUR: $(ls "$OUT" | grep -c '\.png$') captures, $ERRORS lignes d'erreur, code $CODE"
if [ "$ERRORS" -gt 0 ]; then
  echo "TOUR: FAIL (erreurs dans $LOG)"
  grep -E -A1 "$PATTERN" "$LOG" | grep -Ev "$LEAKS" | grep -v "^--" | paste - - | sort | uniq -c | sort -rn | head -n 20
  exit 1
fi
if [ "$CODE" -eq 124 ]; then echo "TOUR: FAIL (délai dépassé)"; exit 1; fi
if ! grep -q "GAME: end of the tour" "$LOG"; then
  echo "TOUR: FAIL (le parcours n'est pas allé au bout)"; tail -n 15 "$LOG"; exit 1
fi
grep -Eq "$LEAKS" "$LOG" && echo "TOUR: fuites à la fermeture (non bloquant, voir $LOG)"
echo "TOUR: PASS"
