#!/usr/bin/env bash
# Avant/après d'un lot, mêmes conditions (dir-technique). Mesure deux commits dans un arbre à part
# (out/perf/tree), sans toucher l'arbre de travail : A, B, A, B, deux passages chacun.
# Usage : bash scripts/perf-ab.sh <nom> <commit avant> <commit après> [arguments du banc]
# PERF_PREPARE=1 : prépare l'arbre au commit « avant », sans rien mesurer (premier import : plusieurs minutes).
# La DLL est celle en place dans le jeu : ne vaut que pour un lot sans Rust entre les deux commits.
set -u
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
NAME="${1:?nom}"; A="${2:?commit avant}"; B="${3:?commit après}"; shift 3
TREE="$ROOT/out/perf/tree"
GODOT="${PROPAGULE_GODOT:-/t/tools/godot/4.8/Godot_v4.8-stable_win64.exe}"
if [ ! -e "$TREE/.git" ]; then
  git worktree prune
  git worktree add --detach "$TREE" "$A" >/dev/null 2>&1 || { echo "PERF-AB: worktree failed"; exit 2; }
fi
put() {
  git -C "$TREE" checkout --detach --force "$1" >/dev/null 2>&1 || { echo "PERF-AB: checkout $1 failed"; exit 2; }
  git -C "$TREE" clean -fdq -e '*.uid' -e '.godot'
  mkdir -p "$TREE/godot/addons/propagule/bin"
  cp -f "$ROOT/godot/addons/propagule/bin/godot_bridge.dll" "$TREE/godot/addons/propagule/bin/" || exit 2
  # Sans ce réglage (256 par défaut), le monde ouvert sous débogueur écrit des milliers d'erreurs et charge en 150 s.
  printf '[debug]\nsettings/profiler/max_timestamp_query_elements=8192\n' > "$TREE/godot/override.cfg"
  # Même sonde des deux côtés, même sur un commit d'avant la sonde.
  mkdir -p "$TREE/godot/tools"; cp -f "$ROOT/godot/tools/perf_probe.gd" "$TREE/godot/tools/"
  grep -q PerfProbe "$TREE/godot/project.godot" || sed -i 's|^\[gui\]|[autoload]\n\nPerfProbe="*res://tools/perf_probe.gd"\n\n[gui]|' "$TREE/godot/project.godot"
  # L'arbre importe lui-même : un dossier .godot ne se copie jamais d'un arbre à l'autre.
  timeout 1500 "$GODOT" --headless --path "$TREE/godot" --import > "$ROOT/out/perf/import.log" 2>&1 || { echo "PERF-AB: import failed (out/perf/import.log)"; exit 2; }
}
[ "${PERF_PREPARE:-0}" = 1 ] && { put "$A"; echo "PERF-AB: tree ready at $(git -C "$TREE" rev-parse --short HEAD)"; exit 0; }
for round in 1 2; do
  for side in a b; do
    sha=$A; [ $side = b ] && sha=$B
    put "$sha"
    PERF_PROJECT="$TREE/godot" bash scripts/perf-bench.sh "$NAME-$side$round" "$@" | grep -E '^BENCH profile [0-9]+:|^CUT [a-z-]+:|^PERF|^shore_stage|^open_world|^errors' | sed "s/^/$side$round $(git rev-parse --short "$sha") /"
  done
done
