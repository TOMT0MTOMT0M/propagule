#!/usr/bin/env bash
# Une exception au gel : une nouvelle version = la version en cours + UN fichier d'un commit. L'ancienne reste.
# Usage : bash scripts/film/figer-fichier.sh --projet=<p> <commit> <godot/chemin/du/fichier>. Rend « FIGER: PASS|FAIL ».
set -u
. "$(dirname "${BASH_SOURCE[0]}")/projet.sh"
fail() { echo "FIGER: FAIL $*"; exit 1; }
DIT=""; ARG=()
for a in "$@"; do case "$a" in --projet=*) DIT="${a#*=}" ;; *) ARG+=("$a") ;; esac; done
[ ${#ARG[@]} -eq 2 ] || fail "usage : figer-fichier.sh --projet=<p> <commit> <godot/chemin/du/fichier>"
film_projet "$DIT" || fail "$WHY"
OLD="$(cat "$P/version/ICI" 2>/dev/null)" && [ -d "$P/version/$OLD" ] || fail "pas de version en cours : figer.sh d'abord"
SHA="$(git -C "$MAIN" rev-parse --short --verify "${ARG[0]}^{commit}")" || fail "commit inconnu : ${ARG[0]}"
F="${ARG[1]}"; NEW="$OLD-$SHA"; TO="$P/version/neuf-$$"
git -C "$MAIN" cat-file -e "$SHA:$F" 2>/dev/null || fail "$F n'est pas dans $SHA"
others="$(git -C "$MAIN" show --name-only --format= "$SHA" -- godot crates | grep -vxF "$F")"
[ -z "$others" ] || fail "$SHA touche aussi : $others"
[ -e "$P/version/$NEW" ] && fail "$NEW existe déjà"
cp -r "$P/version/$OLD" "$TO" && git -C "$MAIN" show "$SHA:$F" > "$TO/${F#godot/}" || { rm -rf "$TO"; fail "copie"; }
changed="$(diff -rq "$P/version/$OLD" "$TO")"
[ -n "$changed" ] && [ "$(echo "$changed" | wc -l)" = 1 ] || { rm -rf "$TO"; fail "une seule différence attendue avec $OLD : ${changed:-aucune, $F y est déjà}"; }
mv "$TO" "$P/version/$NEW" || { rm -rf "$TO"; fail "renommage en $NEW"; }
echo "FIGER: PASS $NEW prêt, pas encore servi. Essai : deposer.sh --version=$P/version/$NEW --essai …, puis : echo $NEW > $P/version/ICI"
