#!/usr/bin/env bash
# Banc du monde ouvert (dir-technique) : le vrai jeu à un lieu nommé, 1080p, au calme, une fenêtre par passage.
# Usage : bash scripts/perf-open.sh <nom> <lieu>[,<lieu>…] [arguments du jeu]
#   Lieux (graine 1) : plaine (hautes herbes), toundra (naissance de la graine 1), prairie, foret, à l'arrêt, 20 s mesurées après 15 s d'installation ;
#   <lieu>-course : 330 m à 6,6 m/s depuis ce lieu (images longues, pose des tuiles), mesurés après 10 s.
#   <lieu>-coupes : à l'arrêt, une famille cachée à la fois (`godot/world/ribbon_cuts.gd`), une ligne CUT chacune ;
#   `--ribbon-only=herbe,ombres,reference` n'en joue que quelques-unes.
#   <lieu>-scripts : à l'arrêt, 10 s sous le profileur de scripts du moteur, temps par fonction et par fichier.
# PERF_PROJECT=<dossier godot> : l'arbre mesuré (défaut out/perf/tree/godot, préparé par perf-ab.sh).
# PERF_QUALITY=3 (« ultra ») par défaut. Témoin : nommer le lieu deux fois, ou remesurer l'autre commit à la suite.
# PERF_CPU=1 : mesure du processeur ; attend aussi la fin d'un jeu sans fenêtre déjà parti (leger-token.sh), cinq
#   minutes au plus. Sans elle, la ligne finale dit CPU SHARED s'il y en a eu un : les temps de carte valent encore.
# Résultat : out/perf/open/<nom>-<rang>-<lieu>.{csv,log,voisins}, une ligne OPEN par passage, puis les passes.
set -u; export PYTHONIOENCODING=utf-8
cd "$(dirname "$0")/.."
NAME="${1:?nom}"; PLACES="${2:?lieu}"; shift 2
GODOT="${PROPAGULE_GODOT:-/t/tools/godot/4.8/Godot_v4.8-stable_win64.exe}"
PROJECT="${PERF_PROJECT:-out/perf/tree/godot}"
[ -d "$PROJECT/.godot" ] || { echo "PERF-OPEN: no imported tree at $PROJECT"; exit 2; }
grep -q max_timestamp_query_elements "$PROJECT/override.cfg" 2>/dev/null || { echo "PERF-OPEN: $PROJECT/override.cfg is missing (perf-ab.sh writes it)"; exit 2; }
# Un pilote d'avant 9ff07eb ignore l'heure sans le dire : six passages « midi » du 31/12 étaient à 14°.
case " $* " in *" --ribbon-hour="*) grep -q -e '--ribbon-hour' "$PROJECT/world/ribbon_pilot.gd" 2>/dev/null ||
  { echo "PERF-OPEN: REFUSED ($PROJECT/world/ribbon_pilot.gd ignores --ribbon-hour)"; exit 2; } ;; esac
OUT=out/perf/open; mkdir -p "$OUT" out/perf/appdata
ABS="$(cd "$OUT" && pwd -W)"; APPDATA="$(cd out/perf/appdata && pwd -W)"; export APPDATA
WINDOW_VERDICT=PERF-OPEN
. scripts/window-token.sh
SINK=; WATCH=
trap 'kill $SINK $WATCH 2>/dev/null; window_token_release' EXIT
rank=0
for place in ${PLACES//,/ }; do
  rank=$((rank+1)); run="$NAME-$rank-$place"
  kind="${place#*-}"; [ "$kind" = "$place" ] && kind=arret
  case "${place%%-*}" in
    plaine) at=24,23784 ;; toundra) at=48408,27096 ;; prairie) at=41472,25500 ;; foret) at=44544,21000 ;;
    *) echo "PERF-OPEN: unknown place $place"; exit 2 ;;
  esac
  # À l'arrêt : 0,01 m/s, le pilote finit quand sa longueur est faite.
  case "$kind" in
    course) pace="--ribbon=run --ribbon-speed=6.6 --ribbon-length=330 --ribbon-passes"; skip=10 ;;
    scripts) pace="--ribbon=scripts" ;;
    arret) pace="--ribbon=run --ribbon-speed=0.01 --ribbon-length=0.35 --ribbon-passes"; skip=15 ;;
    coupes) pace="--ribbon=cuts --ribbon-passes" ;;
    *) echo "PERF-OPEN: unknown kind $place"; exit 2 ;;
  esac
  rm -f "$OUT/$run".*
  window_token_take_all "perf-open $run (au calme)" 300
  # Les deux places tenues, aucun jeu sans fenêtre ne part plus ; ceux d'avant finissent.
  waited=0
  while [ "${PERF_CPU:-0}" = 1 ] && [ "$waited" -lt 300 ]; do
    busy=
    for f in out/studio/leger-*.lock/pid; do
      pid=; read -r pid 2>/dev/null < "$f"; [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && busy=1
    done
    [ -n "$busy" ] || break
    sleep 5; waited=$((waited + 5))
  done
  python scripts/debug-sink.py 6017 "$OUT/$run.json" >"$OUT/$run.sink" 2>&1 & SINK=$!
  ( while sleep 3; do echo "$(date +%T) $(wmic process where "name='Godot_v4.8-stable_win64.exe'" get CommandLine 2>/dev/null | grep -i godot | grep -vc -e '--headless') $(wmic cpu get loadpercentage 2>/dev/null | tr -dc '0-9\n' | grep . | head -1) $(nvidia-smi --query-gpu=temperature.gpu,clocks.gr --format=csv,noheader,nounits)"; done > "$OUT/$run.voisins" ) & WATCH=$!
  timeout "${PERF_TIMEOUT:-240}" python scripts/lance-rapport.py "$GODOT" --path "$PROJECT" --resolution 1920x1080 --remote-debug tcp://127.0.0.1:6017 -- \
    --world=open --seed=1 --quality="${PERF_QUALITY:-3}" --at=$at $pace --ribbon-out="$ABS/$run.csv" "$@" > "$OUT/$run.log" 2>&1
  code=$?
  [ -s "$OUT/$run.log" ] || echo "PERF-OPEN: EMPTY LOG ($run), its errors were not seen"
  # Trois jeux se sont fermés net le 31/12, sans une ligne : `python scripts/lit-rapport.py` dit où (docs/studio/perf.md).
  [ "$code" = 0 ] || echo "PERF-OPEN: game exit code $code at $(date +%T) ($run)" | tee -a "$OUT/arrets.log"
  kill $SINK $WATCH 2>/dev/null; wait $SINK $WATCH 2>/dev/null; SINK=; WATCH=
  window_token_release
  if [ "$kind" = coupes ] || [ "$kind" = scripts ]; then
    python scripts/perf-open.py "$OUT/$run" "$kind"
  else
    python scripts/perf-open.py "$OUT/$run" "$skip"
  fi
done
