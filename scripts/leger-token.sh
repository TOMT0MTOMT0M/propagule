#!/usr/bin/env bash
# À sourcer. Place à part pour un passage LÉGER : un moteur Godot sans affichage qui ne compile rien (rendu de son,
# preuve sans fenêtre), à côté des places Rust : il n'attend plus derrière cargo. Quatre places (trois par la décision 307, quatre depuis le 01/01/2027) ; une direction n'en
# prend une seconde que si aucune autre n'attend ; dès la deuxième, 12 Go de mémoire libre. Le fichier out/studio/MACHINE-DOUCE
# ramène à une seule place, ici et dans rust-token.sh (gel, mémoire sous 6 Go). Chacune a ses deux cœurs (LEGER_COEURS, lu par leger-lance.py).
#   . /t/propagule/scripts/leger-token.sh; leger_token_take "<chantier>-<jet> <quoi>"   (le premier mot dit à qui ; sinon le chemin out/essaim/<chantier>/<jet>/tree)
# Ni cargo, ni fenêtre, ni calcul sur plus de deux cœurs : pour cela, rust-token.sh et window-token.sh. 5 min au plus par passage.
# Le moteur se lance par scripts/leger-lance.py, qui tient ces deux cœurs et le délai.
# Ordre d'arrivée, par direction. Rien sous 8 Go de mémoire libre ni pendant une mesure au calme ; REFUSED, code 75, si Tom joue.
# La place tombe à la sortie du script, ou dès que son processus est mort. Journal : out/studio/leger.log.
_leger_home="$(cd "$(dirname "${BASH_SOURCE[0]}")" && cd "$(git rev-parse --git-common-dir)/.." && pwd)/out/studio"
if ! [ "${BASH_SOURCE[0]}" -ef "${_leger_home%/out/studio}/scripts/leger-token.sh" ] && [ -f "${_leger_home%/out/studio}/scripts/leger-token.sh" ]; then
  . "${_leger_home%/out/studio}/scripts/leger-token.sh"; return 0 # une vieille copie de travail suit les règles du moment
fi
. "${_leger_home%/out/studio}/scripts/promise.sh"
_leger_note() { printf '%(%F %T)T %s\n' -1 "$1" >> "$_leger_home/leger.log"; }
_leger_ready() { # la voie est-elle libre ? sinon _why dit pourquoi
  local f k name value rest pid who dir free=0 held="" open=0 first="" second="" most=4
  [ -e "$_leger_home/MACHINE-DOUCE" ] && most=1
  pid=""; read -r pid 2>/dev/null < "$_leger_home/ronde.pid" # une ronde tourne : deux places au plus pour les autres
  [ "${RUST_FIRST:-0}" != 1 ] && [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && [ "$most" -gt 2 ] && most=2
  for f in "$_leger_home"/window*.lock/seule; do [ -e "$f" ] && { _why="mesure au calme"; return 1; }; done
  while read -r name value rest; do [ "$name" = MemFree: ] && { free=$value; break; }; done 2>/dev/null < /proc/meminfo
  [ "$free" -ge 8388608 ] || { _why="moins de 8 Go de mémoire libre"; return 1; }
  # Mémoire promise : sa part, et celle d'une fenêtre qui attend (pas contre la ronde). Vingt minutes de refus de suite : il rend la main.
  name="${_leger_asked:-0}"; [ "${RUST_FIRST:-0}" = 1 ] && name=0
  if promise_allow "$_leger_home" "$PROMISE_LEGER" "" "$name"; then promise_calm
  else
    promise_busy "$_leger_home" && { promise_calm; return 1; }
    promise_tired "${LEGER_MEMORY_WAIT:-1200}" || return 1
    rm -f "${_leger_ticket:-}"; echo "${LEGER_VERDICT:-LEGER}: REFUSED ($_why, rien lancé)"; exit 75
  fi
  for k in 1 2 3 4; do
    f="$_leger_home/leger-$k.lock"; pid=""; read -r pid 2>/dev/null < "$f/pid"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      who=""; read -r who 2>/dev/null < "$f/owner"; held="$held ${who%% *} "; continue
    fi
    # Script mort : reprise. Sans numéro, une prise est peut-être en train de s'écrire.
    [ -n "$pid" ] || [ -n "$(find "$f" -maxdepth 0 -mmin +1 2>/dev/null)" ] && rm -rf "$f"
    [ -e "$f" ] || [ "$open" != 0 ] || open=$k
  done
  set -- $held
  [ "$open" != 0 ] && [ $# -lt "$most" ] || { _why="places prises, $most au plus :$held"; return 1; }
  [ -z "$held" ] || [ "$free" -ge 12582912 ] || { _why="une place de plus : moins de 12 Go libres"; return 1; }
  for f in "$_leger_home"/leger.queue/*; do
    [ -e "$f" ] || continue
    pid="${f##*/}"; pid="${pid#*-}"; pid="${pid%%-*}"
    kill -0 "$pid" 2>/dev/null || { rm -f "$f"; continue; }
    who=""; read -r who 2>/dev/null < "$f"; dir="${who%% *}"
    case "$held" in *" $dir "*) second="${second:-$f}"; continue ;; esac
    first="$f"; break
  done
  [ "${first:-$second}" = "$_leger_ticket" ] || { _why="mon tour"; return 1; }
  f="$_leger_home/leger-$open.lock"
  mkdir "$f" 2>/dev/null || { _why="une autre prise en cours"; return 1; }
  echo "$_leger_who" > "$f/owner"; echo "$$" > "$f/pid"; _leger_mine="$f"
  case "$open" in 1) LEGER_COEURS=0xF000 ;; 2) LEGER_COEURS=0x0F00 ;; 3) LEGER_COEURS=0x00F0 ;; *) LEGER_COEURS=0x000F ;; esac; export LEGER_COEURS
}
leger_token_take() {
  local now said=0 _why=""
  _leger_who="${1:-?}"; mkdir -p "$_leger_home/leger.queue"
  # Appelé par un outil commun (« dir-technique verif-fils ») depuis la copie d'un jet : la place est au jet.
  case "$_leger_who" in producteur*) ;; *) [[ "$PWD" =~ /out/essaim/([a-z0-9-]+)/([a-z0-9-]+)/tree(/|$) ]] && [[ "${BASH_REMATCH[1]}" != dir-* ]] &&
    [[ "$_leger_who" != "${BASH_REMATCH[1]}-${BASH_REMATCH[2]} "* ]] && _leger_who="${BASH_REMATCH[1]}-${BASH_REMATCH[2]} $_leger_who" ;; esac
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
  _leger_note "+ place ${_leger_mine: -6:1} $_leger_who, attendu $((_leger_since - _leger_asked)) s"
}
# Un script qui a déjà son propre « trap … EXIT » l'appelle lui-même.
leger_token_release() {
  local pid="" now
  rm -f "${_leger_ticket:-}"
  [ -n "${_leger_mine:-}" ] || return 0
  read -r pid 2>/dev/null < "$_leger_mine/pid"
  [ "$pid" = "$$" ] || return 0
  printf -v now '%(%s)T' -1; rm -rf "$_leger_mine"; _leger_mine=""
  _leger_note "- $_leger_who, $((now - _leger_since)) s$([ $((now - _leger_since)) -gt 300 ] && echo ', LONG : 5 min au plus')"
}
