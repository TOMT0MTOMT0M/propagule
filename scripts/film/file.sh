#!/usr/bin/env bash
# Tient la file d'un projet : tourne les plans de plans/file/ l'un après l'autre, tant que plans/file/STOP n'existe pas.
# Usage : bash scripts/film/file.sh --projet=<p>     (en tâche de fond) ; l'arrêter : touch <projet>/plans/file/STOP
# Une seule instance par projet. Ce qui est fait et raté s'écrit dans plans/FILE.md, une ligne par prise.
# La fenêtre est prise par le jeton à chaque prise, puis rendue : les files de plusieurs projets se la partagent.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/projet.sh"
film_projet "$(for a in "$@"; do case "$a" in --projet=*) echo "${a#*=}" ;; esac; done)" || { echo "FILE: FAIL $WHY"; exit 2; }
Q="$P/plans/file"; LOG="$P/plans/FILE.md"
NOW="$Q/en-cours"; mkdir -p "$Q/faits" "$NOW"
if ! mkdir "$Q/verrou" 2>/dev/null; then echo "FILE: FAIL une file tourne déjà (si elle a été tuée : rmdir $Q/verrou)"; exit 1; fi
# Arrêtée, la file arrête sa prise : sinon elle tournerait sans personne, et une seconde à la relance.
JOB=""; trap '[ -z "$JOB" ] || { kill $JOB; wait $JOB; } 2>/dev/null; rmdir "$Q/verrou"' EXIT
trap 'exit 143' INT TERM
stop() { echo "FILE: FAIL $*"; exit 1; }
# Reprise après un arrêt brutal : la prise restée seule est arrêtée, son arbre rendu propre, son plan remis en file.
if [ -s "$NOW/prise" ]; then
  read -r old < "$NOW/prise"
  for i in 1 2 3 4 5 6 7 8 9 10; do _film_vivant "$old" || break; kill "$old"; sleep 1; done
fi
[ -s "$NOW/arbre" ] && film_version "$(cat "$NOW/arbre")" && film_balayer
rm -f "$NOW/prise" "$NOW/arbre"
for one in "$NOW"/*.plan; do [ ! -e "$one" ] || mv -f "$one" "$Q/" || stop "$one ne revient pas dans la file"; done
[ -s "$LOG" ] || printf '# File de tournage\n\nTenue par `scripts/film/file.sh`. En attente : `ls plans/file/*.plan`. Une prise refaite remplace la précédente si elle est bonne.\n\n| Début | Fin | Plan | Résultat |\n|---|---|---|---|\n' > "$LOG"
while [ ! -e "$Q/STOP" ]; do
  one="$(ls "$Q"/*.plan 2>/dev/null | head -n 1)"
  if [ -z "$one" ]; then sleep 3; continue; fi
  plan="$(basename "$one")"; name="${plan%.plan}"; name="${name#*-*-}"; from="$(date +%H:%M:%S)"
  ESSAI=0; HOLD=240; VERS=""; ARGS=(); . "$one"
  mv -f "$one" "$NOW/" || stop "$one ne se déplace pas dans $NOW"
  echo "$VERS" > "$NOW/arbre"
  # Les erreurs passent telles quelles : l'attente du jeton (« jeton: … ») se lit dans la sortie de la file.
  ESSAI=$ESSAI bash "$FILM_HOME/tourner.sh" --projet="$P" --version="$VERS" --garde="$HOLD" "$name" -- "${ARGS[@]}" > "$NOW/sortie" &
  JOB=$!; echo "$JOB" > "$NOW/prise"
  wait $JOB; code=$?; JOB=""; rm -f "$NOW/prise" "$NOW/arbre"
  said="$(grep -a '^FILM:' "$NOW/sortie" | tail -n 1)"
  # Tom joue : rien n'a tourné, le plan reprend sa place dans la file.
  [ "$code" = 75 ] && { mv -f "$NOW/$plan" "$one" || stop "$plan ne revient pas dans la file"; echo "$name : $said"; continue; }
  [ "$ESSAI" = 1 ] && name="$name (essai)"
  echo "| $from | $(date +%H:%M:%S) | $name | ${said:-FILM: FAIL sans verdict, voir plans/journaux} |" >> "$LOG"
  echo "$name : ${said:-FILM: FAIL sans verdict, voir plans/journaux}"
  mv -f "$NOW/$plan" "$Q/faits/" || stop "$plan ne se range pas dans faits/"
done
echo "FILE: arrêtée par $Q/STOP, $(ls "$Q"/*.plan 2>/dev/null | wc -l) plan(s) en attente"
