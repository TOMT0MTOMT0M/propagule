#!/usr/bin/env bash
# À sourcer. Mémoire PROMISE par Windows aux programmes (vive et fichier d'échange), à ne pas confondre avec la mémoire
# libre : près de sa limite, Windows agrandit le fichier d'échange de T:, un disque lent. Piste du gel du 01/01/2027
# (fichier de 26 à 38 Go dans l'heure, pic à 68 Go promis), docs/studio/dir-technique.md.
# Lu par machine.sh seul pour l'instant : les files n'en tiennent pas encore compte.
PROMISE_MAX="${PROMISE_MAX:-57}"            # Go : 32 de mémoire vive, 2 sur C:, 23 sur T: ; ne suit pas un fichier déjà agrandi
PROMISE_WINDOW="${PROMISE_WINDOW:-8}"       # Go de marge pour une fenêtre de jeu (relevé : 7 à 9)
PROMISE_RUST="${PROMISE_RUST:-5}"           # pour un passage cargo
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
