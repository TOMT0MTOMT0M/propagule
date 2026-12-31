#!/usr/bin/env bash
# Banc du monde ouvert (dir-technique) : le vrai jeu à un lieu nommé, 1080p, au calme, une fenêtre par passage.
# Usage : bash scripts/perf-open.sh <nom> <lieu>[,<lieu>…] [arguments du jeu]
#   Lieux (graine 1) : toundra, prairie, foret, à l'arrêt, 20 s mesurées après 15 s d'installation ;
#   <lieu>-course : 330 m à 6,6 m/s depuis ce lieu (images longues, pose des tuiles), mesurés après 10 s.
# PERF_PROJECT=<dossier godot> : l'arbre mesuré (défaut out/perf/tree/godot, préparé par perf-ab.sh).
# PERF_QUALITY=3 (« ultra ») par défaut. Témoin : nommer le lieu deux fois, ou remesurer l'autre commit à la suite.
# Résultat : out/perf/open/<nom>-<rang>-<lieu>.{csv,log,voisins}, une ligne OPEN par passage, puis les passes.
set -u
cd "$(dirname "$0")/.."
NAME="${1:?nom}"; PLACES="${2:?lieu}"; shift 2
GODOT="${PROPAGULE_GODOT:-/t/tools/godot/4.8/Godot_v4.8-stable_win64.exe}"
PROJECT="${PERF_PROJECT:-out/perf/tree/godot}"
[ -d "$PROJECT/.godot" ] || { echo "PERF-OPEN: no imported tree at $PROJECT"; exit 2; }
grep -q max_timestamp_query_elements "$PROJECT/override.cfg" 2>/dev/null || { echo "PERF-OPEN: $PROJECT/override.cfg is missing (perf-ab.sh writes it)"; exit 2; }
OUT=out/perf/open; mkdir -p "$OUT" out/perf/appdata
ABS="$(cd "$OUT" && pwd -W)"; APPDATA="$(cd out/perf/appdata && pwd -W)"; export APPDATA
WINDOW_VERDICT=PERF-OPEN
. scripts/window-token.sh
SINK=; WATCH=
trap 'kill $SINK $WATCH 2>/dev/null; window_token_release' EXIT
rank=0
for place in ${PLACES//,/ }; do
  rank=$((rank+1)); run="$NAME-$rank-$place"
  case "${place%-course}" in
    toundra) at=24,23784 ;; prairie) at=41472,25500 ;; foret) at=44544,21000 ;;
    *) echo "PERF-OPEN: unknown place $place"; exit 2 ;;
  esac
  # À l'arrêt : 0,01 m/s, le pilote finit quand sa longueur est faite.
  case "$place" in *-course) pace="--ribbon-speed=6.6 --ribbon-length=330"; skip=10 ;; *) pace="--ribbon-speed=0.01 --ribbon-length=0.35"; skip=15 ;; esac
  rm -f "$OUT/$run".*
  window_token_take_all "perf-open $run (au calme)" 300
  python scripts/debug-sink.py 6017 >/dev/null 2>&1 & SINK=$!
  ( while sleep 3; do echo "$(date +%T) $(wmic process where "name='Godot_v4.8-stable_win64.exe'" get CommandLine 2>/dev/null | grep -i godot | grep -vc -e '--headless') $(wmic cpu get loadpercentage 2>/dev/null | tr -dc '0-9\n' | grep . | head -1) $(nvidia-smi --query-gpu=temperature.gpu,clocks.gr --format=csv,noheader,nounits)"; done > "$OUT/$run.voisins" ) & WATCH=$!
  timeout "${PERF_TIMEOUT:-240}" "$GODOT" --path "$PROJECT" --resolution 1920x1080 --remote-debug tcp://127.0.0.1:6017 -- \
    --world=open --seed=1 --quality="${PERF_QUALITY:-3}" --at=$at --ribbon=run $pace --ribbon-passes --ribbon-out="$ABS/$run.csv" "$@" > "$OUT/$run.log" 2>&1
  kill $SINK $WATCH 2>/dev/null; wait $SINK $WATCH 2>/dev/null; SINK=; WATCH=
  window_token_release
  python scripts/perf-open.py "$OUT/$run" "$skip"
done
