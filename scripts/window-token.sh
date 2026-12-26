#!/usr/bin/env bash
# Jeton des fenêtres du jeu.
# LIMITE EN VIGUEUR (décision 156, après le gel du PC du 26/12) : UNE fenêtre lourde à la fois sur la machine
# (monde ouvert ou rive en 1080p, film, mesure : `window_token_take`, `window_photo_take`), plus UNE légère
# (petite fenêtre du profil « preuve », aperçu d'un objet, banc des créatures : `window_small_take`). Chaque
# classe a sa file. Rien sous 8 Go de mémoire libre ni 3 Go de mémoire vidéo libre. Si le PC se fige encore,
# une seule en tout : `_window_together=0`.
# À inclure (`. scripts/window-token.sh`), puis `window_token_take <qui> [durée max en s]` :
# attend une place, la prend, la rend tout seul à la sortie du script (même en erreur).
#  - Places : dossiers out/studio/window.lock et window2.lock de l'arbre principal, communs à
#    tous les arbres git. WINDOW_TOKEN_SLOT dit laquelle on a (1 ou 2).
#  - Durée de garde : 180 s par défaut, 300 au plus, une vue ou une paire par prise, puis retour dans la file.
#    Seuls la ronde (parcours complet) et les bancs de dir-technique demandent plus. Une place dont le script
#    vit encore n'est pas reprise (décision 153) : la garder trop longtemps arrête tout le monde.
#  - `window_token_take_all` prend les deux places : mesure au calme, seule sur la machine.
#  - Le porteur rafraîchit sa place toutes les 30 s ; non rafraîchie depuis 5 min (script tué,
#    machine redémarrée), elle est périmée et reprise.
#  - L'attente dit qui tient chaque place et depuis combien de temps, une fois par minute.
#  - `window_photo_take <qui>` : pour les CAPTURES (planche, vue.sh, shot.sh, bancs par métier) : trois
#    noms de place, une seule fenêtre ouverte, et assez de mémoire vidéo (une rive prend 2,1 Go sur 8).
#    Une image attend un nombre de trames fixe : la lenteur ne la fausse pas, le manque de mémoire si.
#  - Les places lourdes restent au parcours, à la ronde et aux mesures de coût. Une mesure au calme
#    passe devant tout le monde et attend que les captures en cours soient finies.
#  - Pendant le parcours d'une ronde, rien ne démarre : ni capture, ni autre fenêtre lourde, ni mesure.
#  - `window_small_take <qui>` : petites fenêtres (480x270, `shore-check.sh`), trois places à part. Elles
#    chargent les mêmes textures : mêmes règles que les autres (mémoire vidéo, ronde, mesure au calme).
#  - Tom joue (`out/studio/TOM-JOUE` dans l'arbre principal, posé et retiré par le producteur) : aucune
#    place n'est donnée. L'attente le dit une fois par minute, puis au bout de cinq minutes
#    (WINDOW_PLAY_WAIT) le script qui demandait S'ARRÊTE, code 75, ligne « <WINDOW_VERDICT>: REFUSED ».
#    Il s'arrête au lieu de recevoir un code : un appelant qui l'oublierait ouvrirait sa fenêtre quand même.
# Sans affichage (`--headless`), rien n'est pris.
# Une copie dans un arbre d'agent se renvoie à celle de l'arbre principal : une seule version fait foi.
# Cherché depuis ce fichier, pas depuis le dossier courant : sous out/, git ne trouve aucun dépôt.
_window_token_home="$(cd "$(dirname "${BASH_SOURCE[0]}")" && cd "$(git rev-parse --git-common-dir)/.." && pwd)/scripts/window-token.sh"
if [ -f "$_window_token_home" ] && ! [ "${BASH_SOURCE[0]}" -ef "$_window_token_home" ]; then
  . "$_window_token_home"; return 0
fi
# Lancer un programme (git, date, cat, find) coûte 0,3 à 1 s sur cette machine chargée (26/12/2026). Une prise en
# lançait une trentaine, le verrou tenu dix secondes et plus : une place libre attendait. L'essai d'une
# place n'en lance donc que le strict nécessaire ; `_window_dir` et `_window_now` écrivent dans _dir et _now.
# Le calque de capture de Twitch Studio se charge dans toute fenêtre Vulkan et fausse une mesure : écarté pour
# les seuls programmes lancés par ces scripts (26/12/2026). Celui d'OBS reste : aucune variable ne l'écarte.
export DISABLE_TWITCH_VULKAN_OVERLAY=1
_window_studio="${_window_token_home%/scripts/*}/out/studio"
mkdir -p "$_window_studio"
_window_dir() {
  case "$1" in
    1) _dir="$_window_studio/window.lock" ;;
    2) _dir="$_window_studio/window2.lock" ;;
    *) _dir="$_window_studio/window-$1.lock" ;; # photo1 à photo3 (photo4 : ancienne), small1 à small3
  esac
}
_window_now() { printf -v _now '%(%s)T' -1; }
# $1 existe et n'a pas été touché depuis $2 minutes.
_window_stale() { [ -e "$1" ] && [ -n "$(find "$1" -maxdepth 0 -mmin "+$2" 2>/dev/null)" ]; }
# $1 existe et a été touché depuis moins de $2 minutes.
_window_fresh() { [ -e "$1" ] && [ -n "$(find "$1" -maxdepth 0 -mmin "-$2" 2>/dev/null)" ]; }
# « qui, depuis 4 min 10 s »
_window_token_who() {
  local since now
  since="$(cat "$1/since" 2>/dev/null)"; now="$(date +%s)"
  if [ -n "$since" ]; then
    echo "$(cat "$1/owner" 2>/dev/null), depuis $(((now - since) / 60)) min $(((now - since) % 60)) s"
  else
    echo "$(cat "$1/owner" 2>/dev/null || echo inconnu)"
  fi
}
# Journal des fenêtres, out/studio/window.log : heure, + prise ou - rendue, place, qui, mémoire libre. Il dit après
# coup ce qui était ouvert quand la machine s'est figée. Aucun programme lancé.
_window_note() {
  local name value rest free="?"
  while read -r name value rest; do [ "$name" = MemFree: ] && { free=$((value / 1048576)); break; }; done 2>/dev/null < /proc/meminfo
  printf '%(%F %T)T %s, %s Go libres\n' -1 "$1" "$free" >> "$_window_studio/window.log" 2>/dev/null
}
# Essaie la place $1 pour $2, garde $3 s. Reprend une place périmée ou gardée trop longtemps.
_window_token_try() {
  local dir="$1" until="" _now
  # Un fichier à la place du dossier n'est tenu par personne.
  if [ -f "$dir" ]; then rm -f "$dir"; fi
  if [ -d "$dir" ]; then
    read -r until 2>/dev/null < "$dir/until"
    _window_now
    if _window_stale "$dir" 5; then
      echo "jeton: place périmée ($(_window_token_who "$dir")), reprise" >&2; rm -rf "$dir"
    elif [ -n "$until" ] && [ "$_now" -gt "$until" ]; then
      echo "jeton: durée de garde dépassée ($(_window_token_who "$dir")), place reprise" >&2; rm -rf "$dir"
    fi
  fi
  mkdir "$dir" 2>/dev/null || return 1
  local id="$$-$RANDOM"
  _window_now
  echo "$id" > "$dir/id"; printf '%s (pris à %(%H:%M:%S)T)\n' "$2" -1 > "$dir/owner"
  _window_note "+ ${dir##*/} $2, garde $3 s"
  echo "$_now" > "$dir/since"; echo "$((_now + $3 + 20))" > "$dir/until"
  WINDOW_TOKENS="${WINDOW_TOKENS:-} $dir"; WINDOW_TOKEN_IDS="${WINDOW_TOKEN_IDS:-} $id"
  # Sorties fermées : sinon une tâche de fond attendrait ce sous-processus pour finir.
  ( while sleep 30 && kill -0 "$$" 2>/dev/null && [ "$(cat "$dir/id" 2>/dev/null)" = "$id" ]; do
      # -c : ne jamais créer. Sans lui, un battement tombé juste après la libération laissait un
      # fichier vide à la place du dossier, et la place était perdue pour tous (23/12/2026).
      touch -c "$dir" 2>/dev/null || exit
    done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"
  trap window_token_release EXIT
}
# Ne rend que ses propres places : une place reprise par un autre n'est pas touchée.
window_token_release() {
  local dir id i=1
  for dir in ${WINDOW_TOKENS:-}; do
    id="$(echo $WINDOW_TOKEN_IDS | cut -d' ' -f$i)"; i=$((i + 1))
    [ "$(cat "$dir/id" 2>/dev/null)" = "$id" ] && { _window_note "- ${dir##*/} $(cat "$dir/owner" 2>/dev/null)"; rm -rf "$dir"; }
  done
  [ -n "${WINDOW_TOKEN_BEATS:-}" ] && kill $WINDOW_TOKEN_BEATS 2>/dev/null
  [ -n "${WINDOW_TOKEN_WANTED:-}" ] && rm -f "$WINDOW_TOKEN_WANTED"
  if [ -n "${WINDOW_TOKEN_ROUND:-}" ] && [ "$(cat "$WINDOW_TOKEN_ROUND" 2>/dev/null)" = "$$" ]; then rm -f "$WINDOW_TOKEN_ROUND"; fi
  WINDOW_TOKEN_ROUND=""; WINDOW_TOKEN_WANTED=""; WINDOW_TOKENS=""; WINDOW_TOKEN_IDS=""; WINDOW_TOKEN_BEATS=""
  return 0
}
# --- Limite par classe (décisions 153, 156 et 160) ---
_window_together=0  # 1 : une légère peut tourner à côté d'une lourde ; 0 : une seule fenêtre en tout (décision 160, gel du 26/12 à 16 h 10)
_window_ram_min=8   # Go de mémoire libre pour en ouvrir une
_window_heavy="1 2 photo1 photo2 photo3 photo4"
_window_light="small1 small2 small3"
# Vrai si aucune fenêtre de la classe $1 (lourde, legere, ou toutes : mesure au calme) ne doit partir ; `_why`
# dit pourquoi. Une place dont le script vit encore compte même si sa durée de garde est passée : sa fenêtre est
# peut-être toujours là. Un script mort ne rafraîchit plus sa place, qui cesse de compter au bout de cinq
# minutes. Les siennes ne comptent pas.
_window_full() {
  local k name value rest _dir slots="$_window_heavy $_window_light"
  if [ "$_window_together" = 1 ]; then
    case "$1" in lourde) slots="$_window_heavy" ;; legere) slots="$_window_light" ;; esac
  fi
  _why=""
  for k in $slots; do
    _window_dir $k
    [ -d "$_dir" ] || continue
    case " ${WINDOW_TOKENS:-} " in *" $_dir "*) continue ;; esac
    _window_stale "$_dir" 5 && continue
    _why="$_why${_why:+ ; }$(_window_token_who "$_dir")"
  done
  if [ -n "$_why" ]; then _why="fenêtre déjà ouverte : $_why"; return 0; fi
  # Sans programme à lancer : le MemFree de Git Bash est la mémoire libre de Windows.
  while read -r name value rest; do
    if [ "$name" = MemFree: ]; then
      if [ "$value" -lt $((_window_ram_min * 1048576)) ]; then _why="moins de $_window_ram_min Go de mémoire libre"; return 0; fi
      break
    fi
  done 2>/dev/null < /proc/meminfo
  return 1
}
_window_token_wait() {
  if [ $(($1 % 60)) -eq 0 ]; then
    _window_full lourde
    echo "jeton: j'attends depuis $1 s (${_why:-mon tour, mémoire vidéo, ou mesure ou ronde en cours})" >&2
  fi
  sleep 5
}
# Une mesure au calme demande les deux places : sans annonce, les prises ordinaires lui passaient
# toujours devant. Son annonce (rafraîchie à chaque essai) les fait patienter, 4 min au plus.
_window_token_announced() {
  local file="$_window_studio/window.wanted" since="" _now
  _window_fresh "$file" 1 || return 1
  read -r since 2>/dev/null < "$file"; _window_now
  [ -n "$since" ] && [ $((_now - since)) -lt 240 ]
}
# Le parcours d'une ronde passe avant tout (23/12) : tant qu'il attend ou tourne, aucune capture ni autre
# fenêtre lourde ne démarre. `tour.sh` lancé par la ronde (TOUR_ROUND=1) pose et rafraîchit l'annonce ;
# elle tombe à la fin du script, ou après deux minutes sans battement.
_window_round_on() { [ "${TOUR_ROUND:-0}" != 1 ] && _window_fresh "$_window_studio/window.round" 2; }
_window_round_start() {
  local file="$_window_studio/window.round"
  echo "$$" > "$file"; WINDOW_TOKEN_ROUND="$file"
  ( while sleep 20 && kill -0 "$$" 2>/dev/null && [ "$(cat "$file" 2>/dev/null)" = "$$" ]; do touch -c "$file" 2>/dev/null || exit; done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"
  trap window_token_release EXIT
}
# Tom joue : rien ne part. Vrai si la voie est libre ; sinon le dit une fois par minute, et arrête le
# script au bout de cinq minutes, ses places et son ticket rendus.
WINDOW_PLAY_WAIT="${WINDOW_PLAY_WAIT:-300}"
_window_play_clear() {
  local flag="$_window_studio/TOM-JOUE" waited _now
  if [ ! -e "$flag" ]; then WINDOW_PLAY_SINCE=""; return 0; fi
  _window_now
  [ -n "${WINDOW_PLAY_SINCE:-}" ] || { WINDOW_PLAY_SINCE="$_now"; WINDOW_PLAY_SAID=0; }
  waited=$((_now - WINDOW_PLAY_SINCE))
  if [ "$waited" -ge "$WINDOW_PLAY_WAIT" ]; then
    [ -n "${WINDOW_TICKET:-}" ] && rm -f "$WINDOW_TICKET"
    window_token_release
    echo "${WINDOW_VERDICT:-JETON}: REFUSED (Tom joue, aucune fenêtre lancée ; relancer quand $flag aura disparu)"
    exit 75
  fi
  if [ "$waited" -ge $((WINDOW_PLAY_SAID * 60)) ]; then
    WINDOW_PLAY_SAID=$((waited / 60 + 1))
    echo "jeton: Tom joue, aucune fenêtre ne part ; j'attends depuis $waited s, j'abandonne à $WINDOW_PLAY_WAIT s" >&2
  fi
  return 1
}
window_token_take() {
  local waited=0
  WINDOW_TICKET=""; WINDOW_ASKER="${1:-?}"
  [ "${TOUR_ROUND:-0}" = 1 ] && _window_round_start
  while true; do
    if ! _window_play_clear; then sleep 5; continue; fi
    if { [ "${TOUR_ROUND:-0}" = 1 ] || _window_my_turn; } && ! _window_round_on && ! _window_token_announced && _window_gate "${1:-?}" "${2:-180}" "1 2"; then
      _window_ticket_end; return 0
    fi
    _window_token_wait "$waited"; waited=$((waited + 5))
  done
}
# Petites fenêtres : pas de sauvegarde par place, WINDOW_TOKEN_SLOT ne sert qu'à les nommer.
window_small_take() {
  local waited=0
  WINDOW_TICKET=""; WINDOW_ASKER="${1:-?}"
  while true; do
    if ! _window_play_clear; then sleep 5; continue; fi
    if _window_my_turn legere && ! _window_round_on && ! _window_token_announced && _window_gate "${1:-?}" "${2:-180}" "small1 small2 small3"; then
      _window_ticket_end; return 0
    fi
    if [ $((waited % 60)) -eq 0 ] && [ "$waited" -gt 0 ]; then
      _window_full legere
      echo "jeton: petite fenêtre en attente depuis $waited s (${_why:-mon tour, mémoire vidéo, ou mesure ou ronde en cours})" >&2
    fi
    sleep 5; waited=$((waited + 5))
  done
}
WINDOW_PHOTO_NEED="${WINDOW_PHOTO_NEED:-3000}" # Mo de mémoire vidéo libre exigés par capture
# Reste-t-il la place d'une capture de plus ? Celles parties depuis moins de 30 s n'ont pas encore
# pris leur mémoire : on la leur compte.
_window_photo_room() {
  local free since k need="$WINDOW_PHOTO_NEED" _now _dir
  free="$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null)"
  free="${free%%$'\n'*}"; free="${free//[!0-9]/}"
  [ -n "$free" ] || return 0 # sans outil de mesure, le nombre de places suffit
  _window_now
  for k in 1 2 photo1 photo2 photo3 photo4 small1 small2 small3; do
    _window_dir $k; since=""
    [ -d "$_dir" ] && read -r since 2>/dev/null < "$_dir/since"
    [ -n "$since" ] && [ $((_now - since)) -lt 30 ] && need=$((need + 2300))
  done
  [ "$free" -ge "$need" ]
}
# Contrôle de la mémoire et prise de la place d'un seul tenant : sans ce verrou, trois captures parties
# dans la même seconde se croyaient chacune seule, et la carte a lâché le parcours de la ronde (23/12, 13 h 20).
# Une des places $1 semble-t-elle libre ? Vu avant le verrou : ceux qui attendent ne le gardent pas pour rien.
_window_maybe_free() {
  local k until _now _dir; _window_now
  for k in $1; do
    _window_dir $k; until=""
    [ -d "$_dir" ] || return 0
    read -r until 2>/dev/null < "$_dir/until"
    [ -n "$until" ] && [ "$_now" -gt "$until" ] && return 0
    _window_stale "$_dir" 5 && return 0
  done
  return 1
}
_window_gate() {
  _window_maybe_free "$3" || return 1
  local class=lourde; case "$3" in small*) class=legere ;; esac
  _window_full $class && return 1
  local gate="$_window_studio/window.gate" _dir
  _window_stale "$gate" 1 && rmdir "$gate" 2>/dev/null
  mkdir "$gate" 2>/dev/null || return 1
  local got=1 k
  if ! _window_full $class && _window_photo_room; then
    for k in $3; do
      _window_dir $k
      if _window_token_try "$_dir" "$1" "$2"; then WINDOW_TOKEN_SLOT="${k#photo}"; got=0; break; fi
    done
  fi
  rmdir "$gate" 2>/dev/null
  return $got
}
# Ordre d'arrivée, une file par classe (`$1` : « legere », vide pour les lourdes) : un ticket par demandeur, rafraîchi à chaque essai. Sans lui, une série de
# captures doublait sans fin une demande seule (dix minutes d'attente, 23/12). Un ticket sans battement
# depuis plus d'une minute ne compte plus.
_window_my_turn() {
  local queue="$_window_studio/window.queue${1:+-$1}" first _now
  if [ -z "${WINDOW_TICKET:-}" ]; then
    mkdir -p "$queue"; find "$queue" -type f -mmin +5 -delete 2>/dev/null
    _window_now; WINDOW_TICKET="$queue/$_now-$$-$RANDOM"
  fi
  echo "${WINDOW_ASKER:-?}" > "$WINDOW_TICKET" # qui attend : `cat out/studio/window.queue/*`
  first="$(find "$queue" -type f -mmin -2 2>/dev/null | sort)"; first="${first%%$'\n'*}"
  [ "$first" = "$WINDOW_TICKET" ]
}
_window_ticket_end() { [ -n "${WINDOW_TICKET:-}" ] && rm -f "$WINDOW_TICKET"; WINDOW_TICKET=""; return 0; }
# WINDOW_TOKEN_SLOT rend 1 à 3 : une sauvegarde à part par place (`tour-appdata-photo<n>`).
window_photo_take() {
  local waited=0
  WINDOW_TICKET=""; WINDOW_ASKER="${1:-?}"
  while true; do
    if ! _window_play_clear; then sleep 3; continue; fi
    if _window_my_turn && ! _window_round_on && ! _window_token_announced && _window_gate "${1:-?}" "${2:-180}" "photo1 photo2 photo3"; then
      _window_ticket_end; return 0
    fi
    if [ $((waited % 60)) -lt 3 ] && [ "$waited" -ge 3 ]; then
      _window_full lourde
      echo "jeton: capture en attente depuis $waited s (${_why:-mon tour, mémoire vidéo, ou mesure ou ronde en cours})" >&2
    fi
    sleep 3; waited=$((waited + 3))
  done
}
# Toujours dans le même ordre (1 puis 2) : deux demandeurs ne se bloquent pas l'un l'autre.
window_token_take_all() {
  local slot waited=0 wanted="$_window_studio/window.wanted" _dir
  while ! _window_play_clear; do sleep 5; done
  while _window_round_on; do _window_token_wait "$waited"; waited=$((waited + 5)); done
  waited=0
  _window_token_announced || { date +%s > "$wanted"; WINDOW_TOKEN_WANTED="$wanted"; }
  for slot in 1 2; do
    until _window_play_clear && ! _window_full toutes && _window_dir $slot && _window_token_try "$_dir" "${1:-?}" "${2:-180}"; do
      touch -c "$wanted"
      _window_token_wait "$waited"; waited=$((waited + 5))
    done
  done
  # Une mesure est seule, sans légère non plus : on attend la fin de celles qui tournent, sans limite de temps.
  while ! _window_play_clear || _window_full toutes; do touch -c "$wanted"; sleep 2; done
  # L'annonce reste : tant que la mesure tourne, aucune capture ne part (240 s au plus).
  ( while sleep 20 && kill -0 "$$" 2>/dev/null && [ -d "$_window_studio/window.lock" ]; do touch -c "$wanted" 2>/dev/null || exit; done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"; WINDOW_TOKEN_WANTED="$wanted"
  WINDOW_TOKEN_SLOT=1
}
