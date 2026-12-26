#!/usr/bin/env bash
# Banc de mesure au calme (dir-technique). Attend que la carte graphique soit libre, pose le
# verrou out/studio/perf.lock (les directions n'ouvrent aucune fenêtre Godot tant qu'il existe),
# lance le banc, et rejette le passage si une autre fenêtre Godot s'est ouverte pendant la mesure.
# Usage : bash scripts/perf-bench.sh <nom> [arguments du banc, défaut : --bench=1,2]
# --passes (banc seulement) : une ligne PASS par passe du moteur (temps de carte), par profil et par coupe.
# PERF_GAME=1 : lance le vrai jeu (scène principale, pilote automatique, sonde) au lieu du banc ;
#   résultat de la sonde dans out/studio/bench/<nom>.probe.txt, captures dans out/studio/bench/<nom>-shots.
# PERF_PROJECT=<dossier godot d'un autre arbre> mesure un autre état (voir scripts/perf-ab.sh).
# Résultat : out/studio/bench/<nom>.log, dernière ligne PERF: CLEAN ou PERF: POLLUTED.
set -u
cd "$(dirname "$0")/.."
NAME="${1:?nom du passage}"; shift
ARGS=("$@"); [ ${#ARGS[@]} -eq 0 ] && ARGS=(--bench=1,2)
GODOT="${PROPAGULE_GODOT:-/t/tools/godot/4.8/Godot_v4.8-stable_win64.exe}"
SCENE="${PERF_SCENE:-res://scenes/landscape_proof.tscn}"
OUT=out/studio/bench; mkdir -p "$OUT"
# Verrou de mesure aboli (consigne de Tom, 23/12/2026, 0 h 20) : plus de out/studio/perf.lock.
# PERF_CALM=1 (mesure finale au calme) : attend une carte libre et rejette un passage pollué ;
# sans lui, le passage part tout de suite et un passage pollué est rendu avec la mention POLLUTED.
CALM="${PERF_CALM:-0}"
windows() { wmic process where "name='Godot_v4.8-stable_win64.exe'" get CommandLine 2>/dev/null | grep -i godot | grep -v -e '--headless' | wc -l; }
# Banc en 1080p : une place de fenêtre lourde, les deux si PERF_CALM=1 (scripts/window-token.sh).
WINDOW_VERDICT=PERF # Tom joue : le jeton arrête ce script, « PERF: REFUSED », code 75
. scripts/window-token.sh
if [ "$CALM" = 1 ]; then window_token_take_all "bench $NAME (au calme)" 1800; else window_token_take "bench $NAME" 900; fi
for try in 1 2 3 4 5; do
  calm=0; waited=0
  while [ "$CALM" = 1 ] && [ $calm -lt 4 ] && [ $waited -lt 600 ]; do
    u=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits)
    if [ "$u" -lt 12 ] && [ "$(windows)" -eq 0 ]; then calm=$((calm+1)); else calm=0; fi
    sleep 3; waited=$((waited+3))
  done
  [ "$CALM" = 1 ] && [ $calm -lt 4 ] && { echo "PERF: NEVER CALM ($NAME)"; exit 2; }
  : > "$OUT/$NAME.others"
  ( while sleep 4; do n=$(windows); [ "$n" -gt 1 ] && echo "$(date +%H:%M:%S) $n" >> "$OUT/$NAME.others"; done ) & WATCH=$!
  if [ "${PERF_GAME:-0}" = 1 ]; then
    ABS="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)"; mkdir -p "$OUT/$NAME-shots"
    [ "${ARGS[0]}" = "--bench=1,2" ] && ARGS=()
    # Les captures figent l'image (0,4 à 1 s chacune) : PERF_SHOTS=0 et --seconds=N pour mesurer les pics.
    SHOTS="--shots=$ABS/$NAME-shots"; [ "${PERF_SHOTS:-1}" = 0 ] && SHOTS=""
    timeout "${PERF_TIMEOUT:-900}" "$GODOT" --path "${PERF_PROJECT:-godot}" --max-fps 60 -- --autoplay --haste ${SHOTS:+"$SHOTS"} "--perf=$ABS/$NAME.probe.txt" "${ARGS[@]}" > "$OUT/$NAME.log" 2>&1
  else
    # --passes : les repères par passe du moteur n'existent qu'avec un débogueur branché ;
    # scripts/debug-sink.py en tient lieu (il accepte la connexion et jette tout).
    DEBUG=()
    case " ${ARGS[*]} " in *" --passes "*)
      python scripts/debug-sink.py 6017 & SINK=$!; sleep 1
      DEBUG=(--remote-debug tcp://127.0.0.1:6017) ;;
    esac
    timeout "${PERF_TIMEOUT:-600}" "$GODOT" --path "${PERF_PROJECT:-godot}" "${DEBUG[@]}" "$SCENE" -- "${ARGS[@]}" > "$OUT/$NAME.log" 2>&1
    [ -n "${SINK:-}" ] && kill "$SINK" 2>/dev/null
  fi
  kill $WATCH 2>/dev/null
  if [ -s "$OUT/$NAME.others" ] && [ "$CALM" != 1 ]; then
    echo "PERF: POLLUTED, kept ($(wc -l < "$OUT/$NAME.others") samples with another window)"
  elif [ -s "$OUT/$NAME.others" ]; then
    echo "PERF: POLLUTED try $try ($(wc -l < "$OUT/$NAME.others") samples with another window)"; sleep 20; continue
  fi
  grep -E '^(BENCH|CUT|PASS)' "$OUT/$NAME.log"
  [ "${PERF_GAME:-0}" = 1 ] && { sed -n 1,12p "$OUT/$NAME.probe.txt"; grep -c -E '^SCRIPT ERROR|^SHADER ERROR|^ERROR:' "$OUT/$NAME.log" | sed 's/^/errors: /'; }
  echo "PERF: CLEAN ($NAME, $(git rev-parse --short HEAD), $(date +%H:%M))" | tee -a "$OUT/$NAME.log"
  exit 0
done
echo "PERF: POLLUTED ($NAME)"; exit 1
