#!/usr/bin/env bash
# Relevé de ronde (décision 89) : commits de code arrivés depuis <révision> sans documentation
# dans le même commit, et s'ils sont couverts ou non par une preuve out/verif/pass-<commit>.txt.
# Une ligne par commit : direction | commit | doc oui/non | preuve oui/non | sujet.
# Usage : bash scripts/releve-commits.sh <révision de départ> [révision de fin, HEAD]
set -u
cd "$(dirname "$0")/.."
FROM="${1:?révision de départ}"; TO="${2:-HEAD}"
# Commits sans preuve, en un seul appel git : ni passés, ni ancêtres d'un commit passé.
TIPS="$(ls out/verif | sed -n 's/^pass-\(.*\)\.txt$/\1/p')"
UNPROVEN=" $(git rev-list "$FROM..$TO" ${TIPS:+--not $TIPS} | tr '\n' ' ')"
for sha in $(git rev-list --reverse "$FROM..$TO"); do
  files="$(git show --name-only --format= "$sha")"
  code="$(echo "$files" | grep -E '^(godot|crates|scripts)/' | grep -Ev '\.(uid|import)$')"
  [ -n "$code" ] || continue
  doc=non; echo "$files" | grep -q '^docs/' && doc=oui
  proof=oui; case "$UNPROVEN" in *" $sha "*) proof=non ;; esac
  [ "$doc" = oui ] && [ "$proof" = oui ] && continue
  who="$(echo "$code" | sed -E \
    -e 's#^godot/landscape/cover\.gd$#dir-jeu#' \
    -e 's#^godot/(landscape|weather|sky|snow|scenes|scripts)/.*#dir-monde#' \
    -e 's#^godot/(creature|locomotion)/.*#dir-creatures#' \
    -e 's#^crates/creature_(core|mesh)/.*#dir-creatures#' \
    -e 's#^godot/audio/.*#dir-son#' \
    -e 's#^(scripts|crates/(godot_bridge|protocol|server|transport))/.*#dir-technique#' \
    -e 's#^godot/(tools|bake|addons)/.*#dir-technique#' \
    -e 's#^godot/project\.godot$#dir-technique#' \
    -e 's#^(godot|crates)/.*#dir-jeu#' | sort | uniq -c | sort -rn | head -n 1 | awk '{print $2}')"
  echo "$who | $(git rev-parse --short "$sha") | doc $doc | preuve $proof | $(git log -1 --format=%s "$sha" | cut -c1-90)"
done
