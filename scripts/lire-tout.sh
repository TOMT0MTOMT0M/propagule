#!/usr/bin/env bash
# Le projet se lit-il ? Import (deux passages au plus), puis chaque script chargé pour de bon. Sans fenêtre.
#   bash scripts/lire-tout.sh [arbre, le dossier courant par défaut]      depuis une copie : bash /t/propagule/scripts/lire-tout.sh
# Pourquoi pas `--import` seul : mesuré le 01/01/2027, il n'a vu qu'une faute de nom sur 24 plantées ; il ne compile que les scripts
# reliés au démarrage. Rend « LECTURE: PASS (<n> scripts) » ou « LECTURE: FAIL (…) » puis les fautes ; « REFUSED », code 75, si la
# place est refusée. Journaux : <arbre>/out/lecture-import.log et out/lecture.log. NE VOIT PAS : ce qui ne sort qu'en jouant
# (nœud absent, valeur nulle), les shaders, le calcul sans type sur un fil (scripts/verif-fils.sh).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE="$(cd "${1:-.}" && git rev-parse --show-toplevel)" || { echo "LECTURE: FAIL (pas un arbre du projet)"; exit 1; }
cd "$TREE" || exit 1
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
FAULT='SCRIPT ERROR|Parse Error|SHADER ERROR' # pas « ERROR: » : le premier import d'une copie neuve en écrit quatre, de police
mkdir -p out
. "$HERE/leger-token.sh"; LEGER_VERDICT=LECTURE leger_token_take "${LECTURE_WHO:-dir-technique lecture}"
for n in 1 2; do # le premier passage peut buter sur une classe neuve que la table ne connaît pas encore
  timeout 600 "$GODOT" --headless --path godot --import > out/lecture-import.log 2>&1; code=$?
  grep -qE "$FAULT" out/lecture-import.log || break
done
[ "$code" = 0 ] || { echo "LECTURE: FAIL (import arrêté, code $code ; out/lecture-import.log)"; tail -n 5 out/lecture-import.log; exit 1; }
# Une faute vue par l'import n'arrête pas la lecture : toutes les fautes sortent d'un coup.
timeout 600 "$GODOT" --headless --path godot --script "$(cd "$HERE" && pwd -W 2>/dev/null || echo "$HERE")/sonde/lire-tout.gd" > out/lecture.log 2>&1
grep -q '^LIRE-TOUT: fini' out/lecture.log || { echo "LECTURE: FAIL (lecture arrêtée en route ; out/lecture.log)"; tail -n 5 out/lecture.log; exit 1; }
if grep -qE "$FAULT|^LU MAL" out/lecture.log out/lecture-import.log; then
  echo "LECTURE: FAIL ($(grep -c '^LU MAL' out/lecture.log) scripts mal lus, ceux qui dépendent d'une faute compris ; out/lecture.log)"
  # La faute, puis l'endroit : « message  res://chemin.gd:ligne ».
  cat out/lecture-import.log out/lecture.log | grep -E -A 1 "Parse Error|Compile Error" | tr -d '\r' | grep -v '^--' |
    awk '/Error:/{m=$0; next} {if (match($0, /res:\/\/[^)]*/)) print m "  " substr($0, RSTART, RLENGTH)}' | grep -v "depended scripts" | sort -u | head -40
  exit 1
fi
echo "LECTURE: PASS ($(sed -n 's/^LIRE-TOUT: fini (\([0-9]*\) scripts.*/\1/p' out/lecture.log) scripts)"
