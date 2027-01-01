#!/usr/bin/env bash
# À sourcer. Mémoire PROMISE par Windows aux programmes (vive et fichier d'échange), à ne pas confondre avec la mémoire
# libre : près de sa limite, Windows agrandit le fichier d'échange de T:, un disque lent. Piste du gel du 01/01/2027
# (fichier de 26 à 38 Go dans l'heure, pic à 68 Go promis), docs/studio/dir-technique.md.
# Lu par machine.sh et par les trois files (fenêtres, cargo, sans affichage) avant chaque prise (décision 327).
PROMISE_MAX="${PROMISE_MAX:-57}"            # Go : 32 de mémoire vive, 2 sur C:, 23 sur T: ; ne suit pas un fichier déjà agrandi
PROMISE_WINDOW="${PROMISE_WINDOW:-8}"       # Go de marge pour une fenêtre de jeu (relevé : 7 à 9)
PROMISE_RUST="${PROMISE_RUST:-5}"           # pour un passage cargo
PROMISE_LEGER="${PROMISE_LEGER:-1}"         # pour un moteur sans affichage (relevé : 0,3 à 0,7)
PROMISE_YOUNG="${PROMISE_YOUNG:-90}"        # s : une place plus jeune n'a pas encore pris sa mémoire, sa part lui est comptée
# Dans _promised, _limit et _margin, en Go entiers ; vides si illisible. La marge se calcule en octets, puis s'arrondit
# vers le bas. PROMISE_TEST="promis limite", en Mo : pour les essais.
promise_read() {
  _promised=""; _limit=""; _margin=""
  read -r _promised _limit _margin <<<"$(timeout 10 python -I -S -c '
import ctypes as c, sys
cap=int(sys.argv[1])*1024
if len(sys.argv)>2 and sys.argv[2]: used,top=map(int,sys.argv[2].split())
else:
    class M(c.Structure): _fields_=[("l",c.c_ulong),("q",c.c_ulong)]+[(n,c.c_ulonglong) for n in ("tp","ap","tpf","apf","tv","av","x")]
    m=M(); m.l=c.sizeof(m)
    if not c.windll.kernel32.GlobalMemoryStatusEx(c.byref(m)): sys.exit(1)
    used,top=(m.tpf-m.apf)//2**20, m.tpf//2**20
if top>cap-1024: top=cap  # 56,x Go annoncés : c est la limite ordinaire
print(round(used/1024), round(top/1024), max(0,(top-used)//1024))' "$PROMISE_MAX" "${PROMISE_TEST:-}" 2>/dev/null | tr -d '\r')"
  [ -n "$_margin" ]
}
# Vrai s'il reste $1 Go de marge ; sinon _why dit pourquoi. Illisible : faux, c'est quand la machine rame que la lecture tarde.
promise_room() {
  [ -n "${_margin:-}" ] || { _why="mémoire promise illisible"; return 1; }
  [ "$_margin" -ge "$1" ] && return 0
  _why="mémoire promise : $_promised Go sur $_limit, marge $_margin, il en faut $1"; return 1
}
# Une charge de plus tient-elle ? $1 : out/studio de l'arbre principal ; $2 : sa part, en Go ; $3 : ses propres places
# (noms de dossiers), qui ne comptent pas ; $4 : heure de sa demande (s), pour laisser aussi la part d'une fenêtre qui attend, 0 :
# ne rien laisser. On cède à toute fenêtre demandée avant soi, et aux suivantes pendant dix minutes. Sinon _why dit pourquoi.
promise_allow() {
  local studio="$1" need="$2" own=" ${3:-} " asked="${4:-0}" f dir at now wait=0
  promise_read || { _why="mémoire promise illisible"; return 1; }
  while IFS= read -r f; do
    dir="${f%/owner}"; dir="${dir##*/}"
    case "$own" in *" $dir "*) continue ;; esac
    case "$dir" in
      window*) need=$((need + PROMISE_WINDOW)) ;;
      rust-*) need=$((need + PROMISE_RUST)) ;;
      leger-*) need=$((need + PROMISE_LEGER)) ;;
    esac
  done < <(find "$studio"/window*.lock "$studio"/rust-*.lock "$studio"/leger-*.lock -maxdepth 1 -name owner -newermt "-$PROMISE_YOUNG seconds" 2>/dev/null)
  # Pendant le parcours d'une ronde, aucune capture ne part : rien à leur garder.
  if [ -d "$studio/window.lock" ] && [ ! -e "$studio/window.lock/attend" ] && [ -n "$(find "$studio/window.round" -mmin -2 2>/dev/null)" ]; then asked=0; fi
  if [ "$asked" != 0 ]; then
    printf -v now '%(%s)T' -1
    while IFS= read -r f; do
      at="${f##*/}"; at="${at%%-*}"
      case "$at" in
        # Annonce d'une ronde ou d'une mesure : elle reste fraîche une fois la fenêtre ouverte. « attend » : place tenue, jeu pas encore lancé.
        window.*) if [ ! -d "$studio/window.lock" ] || [ -e "$studio/window.lock/attend" ]; then wait=1; fi ;;
        ''|*[!0-9]*) ;;
        *) if [ "$at" -le "$asked" ] || [ $((now - asked)) -lt 600 ]; then wait=1; fi ;;
      esac
    done < <(find "$studio"/window.queue "$studio"/window.queue-photo "$studio"/window.queue-legere "$studio"/window.round "$studio"/window.wanted -type f -mmin -2 2>/dev/null)
    need=$((need + wait * PROMISE_WINDOW))
  fi
  promise_room "$need"
}
# Compte une suite de refus, dans _promise_since et _promise_last : vrai si elle dure depuis $1 s. Plus d'une minute sans refus : à zéro
# (la ronde est passée devant, ou c'était le tour d'un autre). promise_calm : plus de refus en cours.
promise_tired() {
  local now; printf -v now '%(%s)T' -1
  [ $((now - ${_promise_last:-0})) -le 60 ] || _promise_since="$now"
  _promise_last="$now"
  [ $((now - _promise_since)) -ge "$1" ]
}
promise_calm() { _promise_last=0; }
# Un passage Rust ou une fenêtre d'un autre tourne ($1 : out/studio ; $2 : ses propres places) ? Sa fin rendra de la mémoire : un
# refus ne compte pas dans la suite pendant ce temps.
promise_busy() {
  local d
  while IFS= read -r d; do case " ${2:-} " in *" ${d##*/} "*) ;; *) return 0 ;; esac
  done < <(find "$1" -maxdepth 1 -type d \( -name 'rust-[0-9].lock' -o -name 'window*.lock' \) -mmin -3 2>/dev/null)
  return 1
}
