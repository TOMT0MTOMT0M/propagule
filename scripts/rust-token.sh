#!/usr/bin/env bash
# Jeton des passages Rust : trois de front sur la machine, moins un par grande fenêtre du jeu ouverte (décisions 160,
# 170 et 171 : les deux gels du 26/12 mêlaient grandes fenêtres et compilations), tous arbres et projets confondus.
# Appel direct : `bash scripts/rust.sh test -p creature_core` (au lieu de `cargo test …`).
# Dans un script : `. scripts/rust-token.sh`, puis `rust_token_take <qui>` : attend une place, la prend, la rend
# à la sortie du script. `rust_token_release` la rend plus tôt.
#  - UN PASSAGE = un `cargo` qui tourne, quel que soit le nombre de `rustc` qu'il lance (seize au plus) ; un
#    `clippy` compte pour un, même s'il lance un second cargo ; un cargo qui attend le verrou d'un autre compte.
#    `rust-tests.sh` compte pour un du début à la fin, même quand ses programmes de test tournent sans cargo.
#  - Un cargo lancé à la main, sans jeton, n'est pas retenu, mais il est compté : les suivants l'attendent.
#  - Places : dossiers out/studio/rust-1.lock à rust-3.lock de l'arbre principal. Une place dont le script est
#    mort est reprise tout de suite ; sans battement depuis 3 min (machine redémarrée), elle l'est aussi.
#  - File par ordre d'arrivée : `cat out/studio/rust.queue/*`. `RUST_FIRST=1` passe devant : seulement si
#    dir-technique l'a accordé pour ce lot. Journal : out/studio/rust.log.
#  - Rien sous 8 Go de mémoire libre. Tom joue : le script s'arrête, code 75, « <RUST_VERDICT>: REFUSED ».
# Une copie dans un arbre d'agent se renvoie à celle de l'arbre principal.
# L'arbre principal se cherche depuis ce fichier, pas depuis le dossier courant : sous out/, qui mène au SSD,
# git ne trouve aucun dépôt et la file partait vers « //out ».
_rust_home="$(cd "$(dirname "${BASH_SOURCE[0]}")" && cd "$(git rev-parse --git-common-dir)/.." && pwd)/scripts/rust-token.sh"
if [ -f "$_rust_home" ] && ! [ "${BASH_SOURCE[0]}" -ef "$_rust_home" ]; then
  . "$_rust_home"; return 0
fi
RUST_MAX="${MACHINE_RUST_MAX:-3}"
RUST_RAM_MIN="${MACHINE_RAM_MIN:-8}"
_rust_studio="${_rust_home%/scripts/*}/out/studio"
mkdir -p "$_rust_studio"
# Marque les cargo lancés sous jeton : un alias sans effet, visible dans leur ligne de commande.
_rust_mark='alias.propagule-place="version"'
cargo() {
  if [ -n "${PROPAGULE_RUST_PLACE:-}" ]; then command cargo --config "$_rust_mark" "$@"; else command cargo "$@"; fi
}
_rust_free_ram() { # Go entiers de mémoire libre, dans _ram ; sans programme à lancer
  local name value rest; _ram=""
  while read -r name value rest; do [ "$name" = MemFree: ] && { _ram=$((value / 1048576)); break; }; done 2>/dev/null < /proc/meminfo
}
_rust_note() {
  local _ram; _rust_free_ram
  printf '%(%F %T)T %s, %s Go libres\n' -1 "$1" "${_ram:-?}" >> "$_rust_studio/rust.log" 2>/dev/null
}
# La place $1 est-elle tenue par un script vivant ?
_rust_held() {
  [ -d "$1" ] || return 1
  [ -z "$(find "$1" -maxdepth 0 -mmin +3 2>/dev/null)" ] || return 1
  local pid=""; read -r pid 2>/dev/null < "$1/pid"
  [ -z "$pid" ] || kill -0 "$pid" 2>/dev/null
}
# Écrit dans _marked et _raw les passages qui tournent avec et sans jeton. RUST_TOKEN_RUNNING="m r" : pour les essais.
_rust_running() {
  _marked=0; _raw=0
  if [ -n "${RUST_TOKEN_RUNNING:-}" ]; then read -r _marked _raw <<<"$RUST_TOKEN_RUNNING"; return; fi
  read -r _marked _raw <<<"$(powershell -NoProfile -Command '
    $all = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -in "cargo.exe", "cargo-clippy.exe" })
    $c = @($all | Where-Object { $_.Name -eq "cargo.exe" })
    $m = @($c | Where-Object { $_.CommandLine -like "*propagule-place*" }).Count
    $r = $c.Count - $m - @($all | Where-Object { $_.Name -eq "cargo-clippy.exe" }).Count
    "$m $([math]::Max(0, $r))"' 2>/dev/null | tr -d '\r')"
  _marked="${_marked:-0}"; _raw="${_raw:-0}"
}
# Passages permis en ce moment, dans _cap : un de moins par grande fenêtre ouverte, et un pour celle qui attend (sinon
# les passages la feraient attendre sans fin), sans dépasser le nombre de fenêtres permises (deux, une seule si
# UNE-FENETRE existe) ; un au moins. Une place de fenêtre
# sans battement depuis 3 min ne compte pas ; les petites (window-small*) non plus, elles chargent peu la carte.
rust_token_cap() {
  local open most=2
  [ -e "$_rust_studio/UNE-FENETRE" ] && most=1
  open="$(find "$_rust_studio" -maxdepth 1 -type d -name 'window*.lock' ! -name 'window-small*' -mmin -3 2>/dev/null | wc -l)"
  if [ -n "$(find "$_rust_studio/window.queue" "$_rust_studio/window.queue-photo" -type f -mmin -2 2>/dev/null)" ] ||
    { [ ! -d "$_rust_studio/window.lock" ] && [ -n "$(find "$_rust_studio/window.round" -mmin -2 2>/dev/null)" ]; }; then [ "$open" -ge "$most" ] || open=$((open + 1)); fi
  _cap=$((RUST_MAX - open)); [ "$_cap" -ge 1 ] || _cap=1
}
# Places tenues, dans _held.
_rust_places() {
  local k; _held=0
  for ((k = 1; k <= RUST_MAX; k++)); do _rust_held "$_rust_studio/rust-$k.lock" && _held=$((_held + 1)); done
}
# Passages en cours, dans _used. Un cargo qui survit à son script tué garde sa marque : il compte encore.
rust_token_count() {
  local _marked _held; _rust_running; _rust_places
  _used=$(((_marked > _held ? _marked : _held) + _raw))
}
_rust_try() {
  local gate="$_rust_studio/rust.gate" k dir id _held _ram _cap got=1
  _rust_free_ram
  if [ -n "$_ram" ] && [ "$_ram" -lt "$RUST_RAM_MIN" ]; then _why="moins de $RUST_RAM_MIN Go de mémoire libre"; return 1; fi
  _rust_places; rust_token_cap
  if [ "$_held" -ge "$_cap" ]; then
    _why="$_held places prises : $(cat "$_rust_studio"/rust-*.lock/owner 2>/dev/null | tr '\n' ';')"; return 1
  fi
  _rust_running # coûte une seconde ou deux : avant le verrou
  # Verrou d'un script mort pendant sa prise : repris tout de suite.
  k=""; read -r k 2>/dev/null < "$gate/pid"
  if [ -n "$(find "$gate" -maxdepth 0 -mmin +1 2>/dev/null)" ] || { [ -n "$k" ] && ! kill -0 "$k" 2>/dev/null; }; then
    rm -f "$gate/pid"; rmdir "$gate" 2>/dev/null
  fi
  mkdir "$gate" 2>/dev/null || { _why="une autre prise en cours"; return 1; }
  echo "$$" > "$gate/pid"
  _rust_places; rust_token_cap
  if [ $(((_marked > _held ? _marked : _held) + _raw)) -lt "$_cap" ]; then
    for ((k = 1; k <= RUST_MAX; k++)); do
      dir="$_rust_studio/rust-$k.lock"
      _rust_held "$dir" && continue
      [ -e "$dir" ] && { _rust_note "x rust-$k reprise, script mort : $(cat "$dir/owner" 2>/dev/null)"; rm -rf "$dir"; }
      mkdir "$dir" 2>/dev/null || continue
      id="$$-$RANDOM"; echo "$$" > "$dir/pid"; echo "$id" > "$dir/id"
      printf '%s (pris à %(%H:%M:%S)T)\n' "$1" -1 > "$dir/owner"
      _rust_note "+ rust-$k $1"
      export PROPAGULE_RUST_PLACE="$dir|$id"; _rust_mine="$dir|$id"
      got=0; break
    done
  else
    _why="$_held place(s) prise(s), $_raw cargo sans jeton, $_cap au plus : $(cat "$_rust_studio"/rust-*.lock/owner 2>/dev/null | tr '\n' ';')"
  fi
  rm -f "$gate/pid"; rmdir "$gate" 2>/dev/null
  return $got
}
rust_token_take() {
  local who="${1:-?}" waited=0 ticket="" first _why="mon tour" _marked=0 _raw=0 now dir id f pid
  # Déjà sous une place (script appelé par un script) : la même sert, elle n'est ni reprise ni rendue ici.
  if [ -n "${PROPAGULE_RUST_PLACE:-}" ]; then
    dir="${PROPAGULE_RUST_PLACE%|*}"
    [ "$(cat "$dir/id" 2>/dev/null)" = "${PROPAGULE_RUST_PLACE##*|}" ] && return 0
    unset PROPAGULE_RUST_PLACE
  fi
  [ -n "$(trap -p EXIT)" ] || trap rust_token_release EXIT
  mkdir -p "$_rust_studio/rust.queue"; find "$_rust_studio/rust.queue" -type f -mmin +5 -delete 2>/dev/null
  printf -v now '%(%s)T' -1; ticket="$_rust_studio/rust.queue/$now-$$-$RANDOM"
  # Passage prioritaire, accordé au cas par cas par dir-technique : premier de la file.
  [ "${RUST_FIRST:-0}" = 1 ] && ticket="$_rust_studio/rust.queue/0-$$-$RANDOM"
  _rust_ticket="$ticket"
  while true; do
    if [ -e "$_rust_studio/TOM-JOUE" ]; then
      rm -f "$ticket"
      echo "${RUST_VERDICT:-RUST}: REFUSED (Tom joue, rien lancé)"; exit 75
    fi
    echo "$who" > "$ticket"
    # Le premier ticket dont le script vit encore : son numéro est dans le nom du ticket.
    first=""
    for f in "$_rust_studio"/rust.queue/*; do
      pid="${f##*/}"; pid="${pid#*-}"; pid="${pid%%-*}"
      if kill -0 "$pid" 2>/dev/null; then first="$f"; break; fi
      rm -f "$f"
    done
    if [ "$first" != "$ticket" ]; then _why="mon tour"
    elif _rust_try "$who"; then break; fi
    [ $((waited % 60)) -eq 0 ] && echo "jeton Rust: $who attend depuis $waited s ($_why)" >&2
    sleep 3; waited=$((waited + 3))
  done
  rm -f "$ticket"; _rust_ticket=""
  dir="${_rust_mine%|*}"; id="${_rust_mine##*|}"
  # Sorties fermées : sinon une tâche de fond attendrait ce sous-processus pour finir. -c : ne jamais créer.
  ( while sleep 30 && kill -0 "$$" 2>/dev/null && [ "$(cat "$dir/id" 2>/dev/null)" = "$id" ]; do
      touch -c "$dir" 2>/dev/null || exit
    done ) >/dev/null 2>&1 &
  _rust_beat=$!
}
# Ne rend que la place prise par ce script-ci, jamais celle d'un autre.
rust_token_release() {
  [ -n "${_rust_ticket:-}" ] && rm -f "$_rust_ticket"; _rust_ticket=""
  [ -n "${_rust_mine:-}" ] || return 0
  local dir="${_rust_mine%|*}"
  if [ "$(cat "$dir/id" 2>/dev/null)" = "${_rust_mine##*|}" ]; then
    _rust_note "- ${dir##*/} $(cat "$dir/owner" 2>/dev/null)"; rm -rf "$dir"
  fi
  [ -n "${_rust_beat:-}" ] && kill "$_rust_beat" 2>/dev/null
  _rust_mine=""; unset PROPAGULE_RUST_PLACE
  return 0
}
