#!/usr/bin/env bash
# Met un plan dans la file de tournage d'un projet. N'ouvre aucune fenêtre.
# Usage : bash scripts/film/deposer.sh --projet=<p> [--version=<dossier godot>] [--essai] [--garde=240] [--rang=50] <n°-nom> -- <arguments de Godot…>
#   ex. : … deposer.sh --projet=automne --essai 1-foret -- --script res://tools/film/monde.gd -- --world=open --seed=1 …
# Vérifie d'abord, sans fenêtre, que le script de caméra se charge. Rang : deux chiffres, le plus petit passe d'abord
# (10 : sûr et prêt ; 50 : normal ; 80 : risqué). Rend « FILE: PASS … » ou « FILE: FAIL … ».
# --version : filmer ce jeu-là (le godot/ d'une copie de travail, code pas encore commité) au lieu de la version figée du
# projet ; il est rendu comme il était après la prise. Il est filmé tel qu'il est au moment de la prise, pas du dépôt.
# Projet, version, réglages : docs/technique/tourner-un-film.md.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/projet.sh"
fail() { echo "FILE: FAIL $*"; exit 1; }
DIT=""; VERS=""; TRY=""; HOLD=240; RANK=50; NAME=""
while [ $# -gt 0 ]; do case "$1" in
  --projet=*) DIT="${1#*=}" ;; --version=*) VERS="${1#*=}" ;; --essai) TRY=1 ;; --garde=*) HOLD="${1#*=}" ;; --rang=*) RANK="${1#*=}" ;; --) shift; break ;;
  -*) fail "option inconnue : $1" ;; *) NAME="$1" ;; esac; shift; done
[ -n "$NAME" ] && [ $# -gt 0 ] || fail "usage : deposer.sh --projet=<p> [--version=<dossier godot>] [--essai] [--garde=s] [--rang=50] <n°-nom> -- <arguments>"
[[ "$RANK" =~ ^[0-9][0-9]$ && "$NAME" =~ ^[A-Za-z0-9_-]+$ ]] || fail "rang à deux chiffres, nom sans espace ni accent"
film_garde "$HOLD" || fail "$WHY"
film_projet "$DIT" ${VERS:+neuf} && film_version "$VERS" || fail "$WHY"
Q="$P/plans/file"
double="$(film_scripts -printf '%f\n' | sort | uniq -d | tr '\n' ' ')"
[ -z "$double" ] || fail "deux scripts portent le même nom : $double"
# Le dossier de jeu du contrôle reste dans le projet, le temps du contrôle.
OWN="$P/appdata/.depot-$$"; trap 'rm -rf "$OWN"; film_ranger' EXIT
mkdir -p "$Q" "$OWN"; film_poser || fail "$WHY"
# Le texte d'une caméra et de celles dont elle hérite ou se sert : le début et la fin y sont, ou pas.
texte() {
  local f="$V/${1#res://}" r; [ -f "$f" ] || return 0
  case " $SEEN " in *" $1 "*) return 0 ;; esac; SEEN="$SEEN $1"
  cat "$f"; for r in $(grep -aoE 'res://(tools/)?film/[A-Za-z0-9_/]+\.gd' "$f"); do texte "$r"; done
}
script=""; prev=""; for a in "$@"; do
  if [ "$prev" = --script ] || [ "$prev" = -s ]; then
    [ -f "$V/${a#res://}" ] || fail "script absent : $a (caméra du dépôt : res://tools/film/<nom>.gd, dans une version qui l'a ; script du projet : plans/<nom>.gd, il s'appelle res://film/<nom>.gd)"
    script="$a"; said="$(APPDATA="$(cd "$OWN" && pwd -W)" timeout 90 "$GODOT" --headless --path "$(cd "$V" && pwd -W)" --check-only --script "$a" 2>&1)"; code=$?
    bad="$(echo "$said" | grep -aE 'SCRIPT ERROR|Parse Error|Compile Error|Failed to load script' -A1 | head -6)"
    [ -z "$bad" ] || { echo "FILE: FAIL $a ne se charge pas :"; echo "$bad"; exit 1; }
    [ "$code" = 0 ] || fail "$a : contrôle interrompu (code $code)"
    SEEN=""; all="$(texte "$a")"
    [[ "$all" == *"FILM: DEBUT"* && "$all" == *"FILM: FIN"* && "$all" == *"quit("* ]] || echo "FILE: attention, pas de « FILM: DEBUT », de « FILM: FIN » ou de quit() dans $a"
  fi; prev="$a"; done
[ -n "$script" ] || echo "FILE: attention, pas de --script : rien n'a été vérifié, et la prise ne sera pas coupée"
new="$Q/.$$.tmp"; { echo "ESSAI=${TRY:-0}"; echo "HOLD=$HOLD"; printf 'VERS=%q\n' "${VERS:+$V}"; printf 'ARGS=('; printf '%q ' "$@"; echo ')'; } > "$new"
mv -f "$new" "$Q/$RANK-$(date +%H%M%S)-$NAME.plan" || fail "dépôt impossible dans $Q"
echo "FILE: PASS $NAME, rang $RANK, $(ls "$Q"/*.plan 2>/dev/null | wc -l) plan(s) en attente"
