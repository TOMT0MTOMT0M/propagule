#!/usr/bin/env bash
# À sourcer. Place à part pour un passage LÉGER : un moteur Godot sans affichage qui ne compile rien (rendu de son,
# preuve sans fenêtre). Une seule pour tout le studio, à côté des places Rust : il n'attend plus derrière cargo.
#   . /t/propagule/scripts/leger-token.sh; leger_token_take <qui>
# Ni cargo, ni fenêtre, ni calcul sur plus de deux cœurs : pour cela, rust-token.sh et window-token.sh. 5 min au plus par passage.
# Le moteur se lance par scripts/leger-lance.py, qui tient ces deux cœurs et le délai.
# Ordre d'arrivée. Rien sous 8 Go de mémoire libre ni pendant une mesure au calme ; REFUSED, code 75, si Tom joue.
# La place tombe à la sortie du script, ou dès que son processus est mort. Journal : out/studio/leger.log.
_leger_home="$(cd "$(dirname "${BASH_SOURCE[0]}")" && cd "$(git rev-parse --git-common-dir)/.." && pwd)/out/studio"
_leger_note() { printf '%(%F %T)T %s\n' -1 "$1" >> "$_leger_home/leger.log"; }
_leger_ready() { # la voie est-elle libre ? sinon _why dit pourquoi
  local f name value rest pid first=""
  for f in "$_leger_home"/leger.queue/*; do
    pid="${f##*/}"; pid="${pid#*-}"; pid="${pid%%-*}"
    if kill -0 "$pid" 2>/dev/null; then first="$f"; break; fi
    rm -f "$f"
  done
  [ "$first" = "$_leger_ticket" ] || { _why="mon tour"; return 1; }
  for f in "$_leger_home"/window*.lock/seule; do [ -e "$f" ] && { _why="mesure au calme"; return 1; }; done
  while read -r name value rest; do
    [ "$name" = MemFree: ] && { [ "$value" -ge 8388608 ] || { _why="moins de 8 Go de mémoire libre"; return 1; }; break; }
  done 2>/dev/null < /proc/meminfo
  pid=""; read -r pid 2>/dev/null < "$_leger_home/leger.lock/pid"
  if [ -n "$pid" ]; then
    kill -0 "$pid" 2>/dev/null && { _why="place prise : $(cat "$_leger_home/leger.lock/owner" 2>/dev/null)"; return 1; }
    rm -rf "$_leger_home/leger.lock"
  fi
  mkdir "$_leger_home/leger.lock" 2>/dev/null || { _why="une autre prise en cours"; [ -n "$(find "$_leger_home/leger.lock" -maxdepth 0 -mmin +1 2>/dev/null)" ] && rm -rf "$_leger_home/leger.lock"; return 1; }
  echo "$$" > "$_leger_home/leger.lock/pid"
}
leger_token_take() {
  local now said=0 _why=""
  _leger_who="${1:-?}"; mkdir -p "$_leger_home/leger.queue"
  printf -v _leger_asked '%(%s)T' -1; _leger_ticket="$_leger_home/leger.queue/$_leger_asked-$$-$RANDOM"
  [ -n "$(trap -p EXIT)" ] || trap leger_token_release EXIT
  echo "$_leger_who" > "$_leger_ticket"
  while true; do
    if [ -e "$_leger_home/TOM-JOUE" ]; then
      rm -f "$_leger_ticket"; echo "${LEGER_VERDICT:-LEGER}: REFUSED (Tom joue, rien lancé)"; exit 75
    fi
    _leger_ready && break
    printf -v now '%(%s)T' -1
    [ $((now - said)) -ge 60 ] && { said=$now; echo "jeton léger: $_leger_who attend depuis $((now - _leger_asked)) s ($_why)" >&2; }
    sleep 3
  done
  rm -f "$_leger_ticket"; printf -v _leger_since '%(%s)T' -1
  echo "$_leger_who" > "$_leger_home/leger.lock/owner"
  _leger_note "+ $_leger_who, attendu $((_leger_since - _leger_asked)) s"
}
# Un script qui a déjà son propre « trap … EXIT » l'appelle lui-même.
leger_token_release() {
  local pid="" now
  rm -f "${_leger_ticket:-}"
  read -r pid 2>/dev/null < "$_leger_home/leger.lock/pid"
  [ "$pid" = "$$" ] || return 0
  printf -v now '%(%s)T' -1; rm -rf "$_leger_home/leger.lock"
  _leger_note "- $_leger_who, $((now - _leger_since)) s$([ $((now - _leger_since)) -gt 300 ] && echo ', LONG : 5 min au plus')"
}
