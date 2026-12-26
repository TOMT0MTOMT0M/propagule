#!/usr/bin/env bash
# Fige la version à filmer d'un projet depuis out/jouable, dans un dossier neuf, puis change l'aiguillage (version/ICI)
# d'un seul coup : un dépôt en cours finit dans l'ancien dossier. Crée le projet s'il n'existe pas.
# Usage : bash scripts/film/figer.sh --projet=<p> [commit, HEAD par défaut]. Rend « FIGER: PASS|FAIL ».
# Un dossier neuf à chaque fois : Windows peut tenir l'ancien ouvert.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/projet.sh"
DIT=""; REV=HEAD
for a in "$@"; do case "$a" in --projet=*) DIT="${a#*=}" ;; -*) echo "FIGER: FAIL option inconnue : $a"; exit 2 ;; *) REV="$a" ;; esac; done
film_projet "$DIT" neuf || { echo "FIGER: FAIL $WHY"; exit 1; }
FROM="$MAIN/out/jouable/godot"
SHA="$(git -C "$MAIN" rev-parse --short --verify "$REV^{commit}")" || { echo "FIGER: FAIL commit inconnu : $REV"; exit 1; }
NEW="g-$SHA"; TO="$P/version/neuf-$$"  # nom provisoire : une copie interrompue ne passe jamais pour une version
[ -e "$P/version/$NEW" ] && { echo "FIGER: FAIL $NEW existe déjà"; exit 1; }
fail() { rm -rf "$TO"; echo "FIGER: FAIL $*"; exit 1; }
mkdir -p "$P/version"
cp -r "$FROM" "$TO" && [ -f "$TO/project.godot" ] && [ -f "$TO/addons/propagule/bin/godot_bridge.dll" ] || fail "copie incomplète de $FROM"
cmp -s "$FROM/addons/propagule/bin/godot_bridge.dll" "$TO/addons/propagule/bin/godot_bridge.dll" || fail "DLL différente"
# Le contenu copié est bien celui du commit : tous ses scripts et ses shaders, à l'octet près (fins de ligne à part).
bad="$(cd "$MAIN" && git ls-tree -r --name-only "$SHA" godot | grep -E '\.(gd|gdshader|gdshaderinc|tscn|glsl)$' | while read -r f; do
  cmp -s <(git show "$SHA:$f" | tr -d '\r') <(tr -d '\r' < "$TO/${f#godot/}" 2>/dev/null) || echo "$f"; done | head -5)"
[ -z "$bad" ] || fail "out/jouable n'est pas $SHA : $bad"
mv "$TO" "$P/version/$NEW" || fail "renommage en $NEW"
echo "$NEW" > "$P/version/ICI.neuf" && mv -f "$P/version/ICI.neuf" "$P/version/ICI" || { echo "FIGER: FAIL aiguillage"; exit 1; }
echo "FIGER: PASS $NEW"
