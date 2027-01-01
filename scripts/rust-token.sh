#!/usr/bin/env bash
# Jeton des passages Rust : quatre de front sur la machine (décision 307), moins un par grande fenêtre du jeu ouverte
# (décisions 160, 170 et 171 : les deux gels du 26/12 mêlaient grandes fenêtres et compilations), tous arbres et projets
# confondus. Le quatrième demande 14 Go libres. Un seul pendant une mesure au calme, ou si out/studio/MACHINE-DOUCE existe.
# Appel direct : `bash scripts/rust.sh test -p creature_core` (au lieu de `cargo test …`).
# Dans un script : `. scripts/rust-token.sh`, puis `rust_token_take <qui>` : attend une place, la prend, la rend
# à la sortie du script. `rust_token_release` la rend plus tôt.
#  - UN PASSAGE = un `cargo` qui tourne, quel que soit le nombre de `rustc` qu'il lance (seize au plus) ; un
#    `clippy` compte pour un, même s'il lance un second cargo ; un cargo qui attend le verrou d'un autre compte.
#    `rust-tests.sh` compte pour un du début à la fin, même quand ses programmes de test tournent sans cargo.
#  - Un cargo lancé à la main, sans jeton, n'est pas retenu, mais il est compté : les suivants l'attendent.
#  - Places : dossiers out/studio/rust-1.lock à rust-4.lock de l'arbre principal. Une place dont le script est
#    mort est reprise tout de suite ; sans battement depuis 3 min (machine redémarrée), elle l'est aussi.
#  - File : un tour par direction (aucune ne passe deux fois tant qu'une autre attend), puis les passages courts,
#    puis l'ordre d'arrivée. Court : le dernier passage du même nom a duré moins de 2 min, ou, s'il n'a jamais
#    tourné, `RUST_COURT=1`. Après 20 min d'attente, un long passe comme un court. La direction se lit dans le
#    chemin ou dans le nom (`dir-…`). `cat out/studio/rust.queue/*` ; durées et attentes : out/studio/rust.durees.
#  - `RUST_MINUTES=<n>` annonce la durée d'un passage qui n'a jamais tourné (5 sinon). Au double de la durée prévue,
#    le journal écrit « DÉPASSE ».
#  - `RUST_FIRST=1` passe devant tous, et rien ne part, long ou court, tant qu'il attend : seulement si dir-technique l'a accordé pour ce lot.
#  - Une place de plus, quatre en tout au plus, quand une fenêtre en a retiré une mais que la machine a de la marge :
#    14 Go libres, processeur occupé à moins de 60 % depuis 9 s, et aucun `rustc` en cours.
#  - Journal : out/studio/rust.log.
#  - Sous 80 Go libres sur le disque de out/ (celui de Windows) : le script s'arrête, code 75, « REFUSED ». Attendre ne
#    libère rien, et un disque plein arrêterait la machine sans que Tom puisse la relancer (décision 208, 27/12).
#  - Rien sous 8 Go de mémoire libre. Tom joue : le script s'arrête, code 75, « <RUST_VERDICT>: REFUSED ».
# Une copie dans un arbre d'agent se renvoie à celle de l'arbre principal.
# L'arbre principal se cherche depuis ce fichier, pas depuis le dossier courant : sous out/, qui mène au SSD,
# git ne trouve aucun dépôt et la file partait vers « //out ».
_rust_home="$(cd "$(dirname "${BASH_SOURCE[0]}")" && cd "$(git rev-parse --git-common-dir)/.." && pwd)/scripts/rust-token.sh"
if [ -f "$_rust_home" ] && ! [ "${BASH_SOURCE[0]}" -ef "$_rust_home" ]; then
  . "$_rust_home"; return 0
fi
. "${_rust_home%/*}/promise.sh"
# Quatre places d'office ; deux de plus au mieux, l'une après l'autre, si rien ne compile, le processeur est sous
# RUST_CPU_MORE et la mémoire libre au-dessus de RUST_RAM_MORE (Tom, 01/01/2027). Six compilations de front vident la mémoire vive
# (mesure du 26/12) : des essais qui tournent, non.
RUST_BASE="${MACHINE_RUST_BASE:-4}"
RUST_MAX="${MACHINE_RUST_MAX:-6}"
RUST_EXTRA=$((RUST_MAX - RUST_BASE))
RUST_RAM_MIN="${MACHINE_RAM_MIN:-8}"
RUST_DISK_MIN="${MACHINE_DISK_MIN:-80}" # Go libres, le même seuil que machine.sh
RUST_RAM_MORE=14   # Go libres pour une place de plus (5 et 6)
RUST_RAM_FOURTH=12 # pour la quatrième : 8 de plancher, 4 pour un passage ; relevé à quatre places : 11 libres au pire, 16 au milieu
RUST_CPU_MORE=60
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
# Écrit dans _marked et _raw les passages qui tournent avec et sans jeton, dans _rustc les compilateurs en cours.
# RUST_TOKEN_RUNNING="m r c" : pour les essais.
# « cargo fmt » ne compte pas : une seconde, aucune compilation.
_rust_running() {
  _marked=0; _raw=0; _rustc=0
  if [ -n "${RUST_TOKEN_RUNNING:-}" ]; then read -r _marked _raw _rustc <<<"$RUST_TOKEN_RUNNING"; return; fi
  read -r _marked _raw _rustc <<<"$(timeout 30 powershell -NoProfile -Command '
    $all = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -in "cargo.exe", "cargo-clippy.exe", "rustc.exe", "clippy-driver.exe", "link.exe" })
    $c = @($all | Where-Object { $_.Name -eq "cargo.exe" -and "$($_.CommandLine)" -notmatch "cargo\.exe\S*\s+fmt(\s|$)" })
    $m = @($c | Where-Object { $_.CommandLine -like "*propagule-place*" }).Count
    $r = $c.Count - $m - @($all | Where-Object { $_.Name -eq "cargo-clippy.exe" }).Count
    "$m $([math]::Max(0, $r)) $(@($all | Where-Object { $_.Name -in "rustc.exe", "clippy-driver.exe", "link.exe" }).Count)"' 2>/dev/null | tr -d '\r')"
  _marked="${_marked:-0}"; _raw="${_raw:-0}"; _rustc="${_rustc:-1}"
}
# Passages permis en ce moment, dans _cap : un de moins par grande fenêtre ouverte, et un pour celle qui attend (sinon
# les passages la feraient attendre sans fin), sans dépasser le nombre de fenêtres permises (deux, une seule si
# UNE-FENETRE existe) ; un au moins. Une place de fenêtre
# sans battement depuis 3 min ne compte pas ; les petites (window-small*) non plus, elles chargent peu la carte.
rust_token_cap() {
  local open most=2; _wanted=0
  [ -e "$_rust_studio/UNE-FENETRE" ] && most=1
  open="$(find "$_rust_studio" -maxdepth 1 -type d -name 'window*.lock' ! -name 'window-small*' -mmin -3 2>/dev/null | wc -l)"
  if [ -n "$(find "$_rust_studio/window.queue" "$_rust_studio/window.queue-photo" -type f -mmin -2 2>/dev/null)" ] ||
    { [ ! -d "$_rust_studio/window.lock" ] && [ -n "$(find "$_rust_studio/window.round" -mmin -2 2>/dev/null)" ]; }; then
    _wanted=1; [ "$open" -ge "$most" ] || open=$((open + 1))
  fi
  _cap=$((RUST_BASE - open)); [ "$_cap" -ge 1 ] || _cap=1
  # Mode doux : ni à côté d'une fenêtre, petite comprise, ni devant une qui attend, sauf la ronde (RUST_FIRST) ou après 15 min.
  if [ -e "$_rust_studio/MACHINE-DOUCE" ]; then
    local now; printf -v now '%(%s)T' -1
    if [ -n "$(find "$_rust_studio" -maxdepth 1 -type d -name 'window*.lock' -mmin -5 2>/dev/null)" ] ||
      { [ "${RUST_FIRST:-0}" != 1 ] && [ $((now - ${_rust_asked:-$now})) -lt 900 ] &&
        [ -n "$(find "$_rust_studio"/window.queue "$_rust_studio"/window.queue-photo "$_rust_studio"/window.queue-legere "$_rust_studio"/window.round "$_rust_studio"/window.wanted -type f -mmin -2 2>/dev/null)" ]; }; then
      _cap=0; _wanted=1; return
    fi
  fi
  # Mesure au calme, ou alerte : un seul, et pas de place de plus (_wanted l'interdit).
  if [ -e "$_rust_studio/MACHINE-DOUCE" ] || [ -n "$(find "$_rust_studio"/window*.lock -maxdepth 1 -name seule 2>/dev/null)" ]; then
    _cap=1; _wanted=1
  fi
  # Une ronde tourne (ronde.sh note son numéro) : elle et un seul autre passage, sans place de plus. Le 01/01/2027, 2,6 passages
  # de front en moyenne ont allongé ses essais jusqu'à dépasser un délai.
  local pid=""; read -r pid 2>/dev/null < "$_rust_studio/ronde.pid"
  if [ "${RUST_FIRST:-0}" != 1 ] && [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    _wanted=1; [ "$_cap" -le 2 ] || _cap=2
  fi
}
# Places tenues, dans _held.
_rust_places() {
  local k; _held=0
  for ((k = 1; k <= RUST_MAX; k++)); do _rust_held "$_rust_studio/rust-$k.lock" && _held=$((_held + 1)); done
}
# Passages en cours, dans _used. Un cargo qui survit à son script tué garde sa marque : il compte encore.
rust_token_count() {
  local _marked _held _rustc; _rust_running; _rust_places
  _used=$(((_marked > _held ? _marked : _held) + _raw))
}
# Occupation du processeur (%) entre deux relevés distants de 9 s au moins, dans _busy ; vide si on ne sait pas encore.
_rust_cpu() {
  local tag user nice sys idle rest now; _busy=""
  [ -n "${RUST_TOKEN_CPU:-}" ] && { _busy="$RUST_TOKEN_CPU"; return; } # pour les essais
  read -r tag user nice sys idle rest 2>/dev/null < /proc/stat || return
  printf -v now '%(%s)T' -1; user=$((user + nice + sys))
  if [ -z "${_cpu_at:-}" ] || [ $((now - _cpu_at)) -gt 60 ]; then _cpu_at=$now; _cpu_u=$user; _cpu_i=$idle; return; fi
  [ $((now - _cpu_at)) -ge 9 ] || return
  [ $((user + idle - _cpu_u - _cpu_i)) -gt 0 ] && _busy=$((100 * (user - _cpu_u) / (user + idle - _cpu_u - _cpu_i)))
  _cpu_at=$now; _cpu_u=$user; _cpu_i=$idle
}
# Aucune place prise depuis moins de 30 s.
_rust_settled() {
  [ -z "$(find "$_rust_studio"/rust-*.lock -maxdepth 1 -name id -newermt '-30 seconds' 2>/dev/null)" ]
}
# À qui est le passage $1, dans _dir : « <chantier>-<jet> » s'il se nomme ainsi ou part de out/essaim/<chantier>/<jet>/tree
# (décision 349), sinon l'ancienne direction. Un jet compte comme une direction dans le tour de file.
_rust_dir() {
  _dir=autre
  local from
  [[ "$1" == producteur* ]] && { _dir=producteur; return 0; }
  [[ "$1" != dir-* && "$1" =~ ^([a-z0-9]+(-[a-z0-9]+)+)([^a-z0-9-]|$) && "${BASH_REMATCH[1]}" != *-tree ]] && { _dir="${BASH_REMATCH[1]}"; return 0; }
  for from in "$PWD" "$0"; do
    [[ "$from" =~ /out/essaim/([a-z0-9-]+)/([a-z0-9-]+)/tree(/|$) ]] && [[ "${BASH_REMATCH[1]}" != dir-* ]] &&
      { _dir="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}"; [[ "$_dir" == producteur-* ]] && _dir=producteur; return 0; }
  done
  for from in "$PWD" "$0" "$1"; do
    [[ "$from" =~ dir-(son|jeu|monde|creatures|technique) ]] && { _dir="${BASH_REMATCH[1]}"; break; }
  done
  return 0
}
# À qui le tour, dans _next (nom du ticket) ; _round=1 si un nouveau tour commence avec lui.
# Un ticket sans seconde ligne vient d'un script lancé avant le 26/12, 23 h : il suit l'ancienne règle, tout seul.
_rust_next() {
  local f name pid who dir short at now start=0 last best="" fresh="" key; _next=""; _round=0
  printf -v now '%(%s)T' -1
  read -r start 2>/dev/null < "$_rust_studio/rust.tour/debut"
  for f in "$_rust_studio"/rust.queue/*; do
    name="${f##*/}"; pid="${name#*-}"; pid="${pid%%-*}"; at="${name%%-*}"
    if ! kill -0 "$pid" 2>/dev/null; then rm -f "$f"; continue; fi
    who=""; dir=""; short=""
    { read -r who; read -r dir short; } 2>/dev/null < "$f"
    [ -n "$short" ] || continue
    if [ "$at" = 0 ]; then _next="$name"; return; fi
    [ $((now - at)) -ge 1200 ] && short=0
    key="$short $at $name" # 0 : court, 1 : long
    last=-1; read -r last 2>/dev/null < "$_rust_studio/rust.tour/$dir"
    if [[ -z "$best" || "$key" < "$best" ]]; then best="$key"; fi
    if [ "${last:--1}" -lt "${start:-0}" ] && [[ -z "$fresh" || "$key" < "$fresh" ]]; then fresh="$key"; fi
  done
  [ -n "$fresh" ] || { fresh="$best"; _round=1; }
  _next="${fresh##* }"
}
# Go libres sur le disque de out/, dans _room ; vide s'il est illisible.
_rust_disk() {
  _room="$(df -BG "$_rust_studio" 2>/dev/null)"; _room="${_room##*$'\n'}"
  read -r _ _ _ _room _ <<< "$_room"; _room="${_room//[!0-9]/}"
}
# Reste-t-il la mémoire promise d'un passage (promise.sh) ? Une fenêtre qui attend garde la sienne dix minutes, sauf contre la ronde
# (RUST_FIRST). Au bout de 20 min de refus de suite, le script rend la main. $1=sec : sans délai ni message, sous le verrou.
RUST_MEMORY_WAIT="${RUST_MEMORY_WAIT:-1200}"
_rust_memory() {
  local d own="" yield="${_rust_asked:-0}"
  for d in ${WINDOW_TOKENS:-}; do own="$own ${d##*/}"; done
  { [ "${RUST_FIRST:-0}" = 1 ] || [ -n "$own" ]; } && yield=0
  promise_allow "$_rust_studio" "$PROMISE_RUST" "$own" "$yield" && { promise_calm; return 0; }
  [ "${1:-}" = sec ] && return 1
  promise_busy "$_rust_studio" "$own" && { promise_calm; return 1; }
  promise_tired "$RUST_MEMORY_WAIT" || return 1
  rm -f "${_rust_ticket:-}"; _rust_note "! refusé, $_why (${who:-?})"
  echo "${RUST_VERDICT:-RUST}: REFUSED ($_why ; $((RUST_MEMORY_WAIT / 60)) min d'attente, rien lancé)"; exit 75
}
_rust_try() {
  local gate="$_rust_studio/rust.gate" k dir id _held _ram _cap _wanted=0 _busy _rustc=1 more=0 got=1
  _rust_free_ram
  if [ -n "$_ram" ] && [ "$_ram" -lt "$RUST_RAM_MIN" ]; then _why="moins de $RUST_RAM_MIN Go de mémoire libre"; return 1; fi
  _rust_places; rust_token_cap; _rust_cpu
  if [ "$_held" -ge 3 ] && [ "${_ram:-0}" -lt "$RUST_RAM_FOURTH" ]; then _why="quatrième place : moins de $RUST_RAM_FOURTH Go libres"; return 1; fi
  # Jamais quand une fenêtre attend (elle ne s'ouvrirait pas), ni dans les 30 s d'une prise (son rustc n'est pas parti).
  if [ "$_held" -ge "$_cap" ] && [ $((_held - _cap)) -lt "$RUST_EXTRA" ] && [ "$_held" -lt "$RUST_MAX" ] && [ "$_wanted" = 0 ] && _rust_settled && [ "${_ram:-0}" -ge "$RUST_RAM_MORE" ] &&
    [ -n "$_busy" ] && [ "$_busy" -lt "$RUST_CPU_MORE" ]; then
    _rust_running; [ "$_rustc" -eq 0 ] && { more=$((_held - _cap + 1)); _cap=$((_cap + more)); }
  fi
  if [ "$_held" -ge "$_cap" ]; then
    _why="$([ "$_cap" = 0 ] && echo "mode doux, une fenêtre est ouverte ou attend ; ")$_held places prises : $(cat "$_rust_studio"/rust-*.lock/owner 2>/dev/null | tr '\n' ';')"; return 1
  fi
  _rust_memory || return 1
  [ "$more" -gt 0 ] || _rust_running # coûte une seconde ou deux : avant le verrou
  # Verrou d'un script mort pendant sa prise : repris tout de suite.
  k=""; read -r k 2>/dev/null < "$gate/pid"
  if [ -n "$(find "$gate" -maxdepth 0 -mmin +1 2>/dev/null)" ] || { [ -n "$k" ] && ! kill -0 "$k" 2>/dev/null; }; then
    rm -f "$gate/pid"; rmdir "$gate" 2>/dev/null
  fi
  mkdir "$gate" 2>/dev/null || { _why="une autre prise en cours"; return 1; }
  echo "$$" > "$gate/pid"
  _rust_places; rust_token_cap; [ "$_wanted" = 1 ] && more=0
  [ "$more" -gt 0 ] && ! _rust_settled && more=0
  _cap=$((_cap + more)); [ "$_cap" -le "$RUST_MAX" ] || _cap=$RUST_MAX
  if [ $(((_marked > _held ? _marked : _held) + _raw)) -lt "$_cap" ]; then
   if _rust_memory sec; then # sinon _why le dit déjà
    for ((k = 1; k <= RUST_MAX; k++)); do
      dir="$_rust_studio/rust-$k.lock"
      _rust_held "$dir" && continue
      [ -e "$dir" ] && { _rust_note "x rust-$k reprise, script mort : $(cat "$dir/owner" 2>/dev/null)"; rm -rf "$dir"; }
      mkdir "$dir" 2>/dev/null || continue
      id="$$-$RANDOM"; echo "$$" > "$dir/pid"; echo "$id" > "$dir/id"
      printf '%s (pris à %(%H:%M:%S)T)\n' "$1" -1 > "$dir/owner"
      printf -v _rust_since '%(%s)T' -1
      mkdir -p "$_rust_studio/rust.tour"
      [ "$_round" = 1 ] && echo "$_rust_since" > "$_rust_studio/rust.tour/debut"
      echo "$_rust_since" > "$_rust_studio/rust.tour/$_dir"; _rust_mydir="$_dir"
      _rust_waited=$((_rust_since - _rust_asked)); [ "$more" -gt 0 ] && more=", place de plus" || more=""
      _rust_note "+ rust-$k $1 [$_dir, attendu $_rust_waited s$more]"
      export PROPAGULE_RUST_PLACE="$dir|$id"; _rust_mine="$dir|$id"
      got=0; break
    done
   fi
  else
    _why="$_held place(s) prise(s), $_raw cargo sans jeton, $_cap au plus : $(cat "$_rust_studio"/rust-*.lock/owner 2>/dev/null | tr '\n' ';')"
  fi
  rm -f "$gate/pid"; rmdir "$gate" 2>/dev/null
  return $got
}
rust_token_take() {
  local _room who="${1:-?}" beat=0 look=0 waited=0 ticket="" short=1 last _dir _next _round=0 _why="mon tour" _marked=0 _raw=0 now dir id
  who="${who//[$'\t\r\n']/ }"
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
  _rust_ticket="$ticket"; _rust_asked=$now; _rust_dir "$who"
  # Durée du dernier passage du même nom : elle compte plus que l'annonce.
  last="$(grep -aF "	$_dir	$who	" "$_rust_studio/rust.durees" 2>/dev/null | tail -n 1 | cut -f 3)"
  if [ -n "$last" ]; then [ "$last" -lt 120 ] && short=0; elif [ "${RUST_COURT:-0}" = 1 ]; then short=0; fi
  while true; do
    if [ -e "$_rust_studio/TOM-JOUE" ]; then
      rm -f "$ticket"
      echo "${RUST_VERDICT:-RUST}: REFUSED (Tom joue, rien lancé)"; exit 75
    fi
    # Écrit une fois : le réécrire à chaque tour le viderait un instant sous les yeux d'un autre.
    if [ ! -e "$ticket" ]; then printf '%s\n%s %s\n' "$who" "$_dir" "$short" > "$ticket"
    # Rafraîchi à l'heure réelle, par une ligne vide de plus, sans programme à lancer : compté en tours de boucle, il
    # passait pour figé sur une machine lente (27/12). Seules les deux premières lignes sont lues.
    elif printf -v now '%(%s)T' -1 && [ $((now - beat)) -ge 15 ]; then echo >> "$ticket"; beat=$now; fi
    _rust_next
    if [ "$_next" != "${ticket##*/}" ]; then
      _why="mon tour"
      # Ticket de tête sans signe depuis deux minutes : on le retire. S'il se
      # réveille, son propriétaire le récrit sous le même nom, donc à la même place.
      printf -v now '%(%s)T' -1
      if [ $((now - look)) -ge 30 ] && look=$now && [ -n "$_next" ] &&
        [ -n "$(find "$_rust_studio/rust.queue/$_next" -mmin +2 -delete -print 2>/dev/null)" ]; then
        _rust_note "! ticket de tête figé depuis deux minutes, passé : $_next ($who)"
      fi
    else
      _rust_disk
      if [ -n "$_room" ] && [ "$_room" -lt "$RUST_DISK_MIN" ]; then
        rm -f "$ticket"; _rust_note "! refusé, disque : $_room Go libres, $RUST_DISK_MIN au moins ($who)"
        echo "${RUST_VERDICT:-RUST}: REFUSED ($_room Go libres sur le disque de out/, $RUST_DISK_MIN au moins : bash scripts/menage.sh --faire, puis prévenir dir-technique)"; exit 75
      fi
      _rust_try "$who" && break
    fi
    [ $((waited % 60)) -eq 0 ] && echo "jeton Rust: $who attend depuis $waited s ($_why)" >&2
    sleep 3; waited=$((waited + 3))
  done
  rm -f "$ticket"; _rust_ticket=""
  dir="${_rust_mine%|*}"; id="${_rust_mine##*|}"
  # Sorties fermées : sinon une tâche de fond attendrait ce sous-processus pour finir. -c : ne jamais créer.
  # Durée prévue : celle du dernier passage du même nom, sinon l'annonce RUST_MINUTES, sinon 5 min. Au double, le
  # journal le dit une fois ; le passage n'est pas arrêté.
  local due="${last:-$((${RUST_MINUTES:-5} * 60))}" beats=0; [ "$due" -ge 60 ] || due=60
  ( while sleep 30 && kill -0 "$$" 2>/dev/null && [ "$(cat "$dir/id" 2>/dev/null)" = "$id" ]; do
      touch -c "$dir" 2>/dev/null || exit
      beats=$((beats + 30))
      if [ "$beats" -ge $((2 * due)) ]; then
        _rust_note "! ${dir##*/} DÉPASSE : $who tourne depuis $((beats / 60)) min, prévu $(((due + 59) / 60)) min"; due=999999
      fi
    done ) >/dev/null 2>&1 &
  _rust_beat=$!
}
# Ne rend que la place prise par ce script-ci, jamais celle d'un autre.
rust_token_release() {
  [ -n "${_rust_ticket:-}" ] && rm -f "$_rust_ticket"; _rust_ticket=""
  [ -n "${_rust_mine:-}" ] || return 0
  local dir="${_rust_mine%|*}"
  if [ "$(cat "$dir/id" 2>/dev/null)" = "${_rust_mine##*|}" ]; then
    local now who long=""; printf -v now '%(%s)T' -1; who="$(cat "$dir/owner" 2>/dev/null)"; now=$((now - ${_rust_since:-$now}))
    [ "$now" -ge 300 ] && long=", LONG : à couper en passages de 5 min au plus"
    _rust_note "- ${dir##*/} $who, $now s$long"; rm -rf "$dir"
    # heure, attente (s), durée (s), direction, nom : une ligne par passage
    printf '%(%F %T)T\t%s\t%s\t%s\t%s\t\n' -1 "${_rust_waited:-0}" "$now" "${_rust_mydir:-autre}" "${who% (pris*}" >> "$_rust_studio/rust.durees"
  fi
  [ -n "${_rust_beat:-}" ] && kill "$_rust_beat" 2>/dev/null
  _rust_mine=""; unset PROPAGULE_RUST_PLACE
  return 0
}
