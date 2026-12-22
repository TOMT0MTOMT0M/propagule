#!/usr/bin/env bash
# Liste les fonctions que le pont expose (#[func] dans crates/godot_bridge) et que
# aucun script de godot/ n'appelle. Lecture seule ; à relire à la main : un nom courant
# (`load`, `tick`) peut être compté comme appelé à tort, jamais l'inverse.
# Usage : bash scripts/bridge-unused.sh [racine à contrôler, le dépôt par défaut]
set -u
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$root" || exit 1
total=0; unused=0
for file in crates/godot_bridge/src/*.rs; do
  names="$(awk '/#\[func\]/ {want=1; next} want && /fn [a-z_0-9]+/ {match($0, /fn [a-z_0-9]+/); print substr($0, RSTART+3, RLENGTH-3); want=0}' "$file")"
  for name in $names; do
    total=$((total + 1))
    if ! grep -rqE "\.${name}\(|\"${name}\"|&\"${name}\"" godot --include='*.gd' --exclude-dir=.godot --exclude-dir=addons; then
      unused=$((unused + 1))
      echo "$(basename "$file" .rs).$name"
    fi
  done
done
echo "BRIDGE-UNUSED: $unused of $total exposed functions are never called from godot/"
