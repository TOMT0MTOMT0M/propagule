#!/usr/bin/env bash
# Jeton des fenêtres lourdes (1080p, bancs, parcours) : DEUX places au plus sur la machine.
# À inclure (`. scripts/window-token.sh`), puis `window_token_take <qui> [durée max en s]` :
# attend une place, la prend, la rend tout seul à la sortie du script (même en erreur).
#  - Places : dossiers out/studio/window.lock et window2.lock de l'arbre principal, communs à
#    tous les arbres git. WINDOW_TOKEN_SLOT dit laquelle on a (1 ou 2).
#  - Durée de garde bornée : 180 s par défaut ; au-delà, la place est reprise par le suivant.
#    Seuls la ronde (parcours complet) et les bancs de dir-technique demandent plus.
#  - `window_token_take_all` prend les deux places : mesure au calme, seule sur la machine.
#  - Le porteur rafraîchit sa place toutes les 30 s ; non rafraîchie depuis 5 min (script tué,
#    machine redémarrée), elle est périmée et reprise.
#  - L'attente dit qui tient chaque place et depuis combien de temps, une fois par minute.
#  - `window_photo_take <qui>` : réserve à part pour les CAPTURES (planche, vue.sh, shot.sh, bancs par
#    métier) : trois places, tant qu'il reste assez de mémoire vidéo (une rive prend 2,1 Go sur 8).
#    Une image attend un nombre de trames fixe : la lenteur ne la fausse pas, le manque de mémoire si.
#  - Les places lourdes restent au parcours, à la ronde et aux mesures de coût. Une mesure au calme
#    passe devant tout le monde et attend que les captures en cours soient finies.
#  - Pendant le parcours d'une ronde, rien ne démarre : ni capture, ni autre fenêtre lourde, ni mesure.
# Les fenêtres légères (480x270 du contrôle de rive, sans affichage) ne prennent rien.
# Une copie dans un arbre d'agent se renvoie à celle de l'arbre principal : une seule version fait foi.
_window_token_home="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)/scripts/window-token.sh"
if [ -f "$_window_token_home" ] && ! [ "${BASH_SOURCE[0]}" -ef "$_window_token_home" ]; then
  . "$_window_token_home"; return 0
fi
_window_token_dir() {
  local main
  main="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
  mkdir -p "$main/out/studio"
  case "$1" in
    1) echo "$main/out/studio/window.lock" ;;
    2) echo "$main/out/studio/window2.lock" ;;
    *) echo "$main/out/studio/window-$1.lock" ;; # photo1 à photo3 (photo4 : ancienne)
  esac
}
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
# Essaie la place $1 pour $2, garde $3 s. Reprend une place périmée ou gardée trop longtemps.
_window_token_try() {
  local dir="$1" until
  # Un fichier à la place du dossier n'est tenu par personne.
  if [ -f "$dir" ]; then rm -f "$dir"; fi
  if [ -d "$dir" ]; then
    until="$(cat "$dir/until" 2>/dev/null)"
    if [ -n "$(find "$dir" -maxdepth 0 -mmin +5 2>/dev/null)" ]; then
      echo "jeton: place périmée ($(_window_token_who "$dir")), reprise" >&2; rm -rf "$dir"
    elif [ -n "$until" ] && [ "$(date +%s)" -gt "$until" ]; then
      echo "jeton: durée de garde dépassée ($(_window_token_who "$dir")), place reprise" >&2; rm -rf "$dir"
    fi
  fi
  mkdir "$dir" 2>/dev/null || return 1
  local id="$$-$RANDOM"
  echo "$id" > "$dir/id"; echo "$2 (pris à $(date +%H:%M:%S))" > "$dir/owner"
  date +%s > "$dir/since"; echo "$(($(date +%s) + $3 + 20))" > "$dir/until"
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
    [ "$(cat "$dir/id" 2>/dev/null)" = "$id" ] && rm -rf "$dir"
  done
  [ -n "${WINDOW_TOKEN_BEATS:-}" ] && kill $WINDOW_TOKEN_BEATS 2>/dev/null
  [ -n "${WINDOW_TOKEN_WANTED:-}" ] && rm -f "$WINDOW_TOKEN_WANTED"
  if [ -n "${WINDOW_TOKEN_ROUND:-}" ] && [ "$(cat "$WINDOW_TOKEN_ROUND" 2>/dev/null)" = "$$" ]; then rm -f "$WINDOW_TOKEN_ROUND"; fi
  WINDOW_TOKEN_ROUND=""; WINDOW_TOKEN_WANTED=""; WINDOW_TOKENS=""; WINDOW_TOKEN_IDS=""; WINDOW_TOKEN_BEATS=""
  return 0
}
_window_token_wait() {
  if [ $(($1 % 60)) -eq 0 ]; then
    echo "jeton: j'attends depuis $1 s. Place 1 : $(_window_token_who "$(_window_token_dir 1)"). Place 2 : $(_window_token_who "$(_window_token_dir 2)")" >&2
  fi
  sleep 5
}
# Une mesure au calme demande les deux places : sans annonce, les prises ordinaires lui passaient
# toujours devant. Son annonce (rafraîchie à chaque essai) les fait patienter, 4 min au plus.
_window_token_wanted() { echo "$(dirname "$(_window_token_dir 1)")/window.wanted"; }
_window_token_announced() {
  local file since; file="$(_window_token_wanted)"
  [ -n "$(find "$file" -mmin -1 2>/dev/null)" ] || return 1
  since="$(cat "$file" 2>/dev/null)"
  [ -n "$since" ] && [ "$(($(date +%s) - since))" -lt 240 ]
}
# Le parcours d'une ronde passe avant tout (23/12) : tant qu'il attend ou tourne, aucune capture ni autre
# fenêtre lourde ne démarre. `tour.sh` lancé par la ronde (TOUR_ROUND=1) pose et rafraîchit l'annonce ;
# elle tombe à la fin du script, ou après deux minutes sans battement.
_window_round_file() { echo "$(dirname "$(_window_token_dir 1)")/window.round"; }
_window_round_on() {
  [ "${TOUR_ROUND:-0}" != 1 ] && [ -n "$(find "$(_window_round_file)" -mmin -2 2>/dev/null)" ]
}
_window_round_start() {
  local file; file="$(_window_round_file)"
  echo "$$" > "$file"; WINDOW_TOKEN_ROUND="$file"
  ( while sleep 20 && kill -0 "$$" 2>/dev/null && [ "$(cat "$file" 2>/dev/null)" = "$$" ]; do touch -c "$file" 2>/dev/null || exit; done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"
  trap window_token_release EXIT
}
window_token_take() {
  local waited=0
  [ "${TOUR_ROUND:-0}" = 1 ] && _window_round_start
  while true; do
    if ! _window_round_on && ! _window_token_announced && _window_gate "${1:-?}" "${2:-180}" "1 2"; then return 0; fi
    _window_token_wait "$waited"; waited=$((waited + 5))
  done
}
WINDOW_PHOTO_NEED="${WINDOW_PHOTO_NEED:-3000}" # Mo de mémoire vidéo libre exigés par capture
# Reste-t-il la place d'une capture de plus ? Celles parties depuis moins de 30 s n'ont pas encore
# pris leur mémoire : on la leur compte.
_window_photo_room() {
  local free now since k need="$WINDOW_PHOTO_NEED"
  free="$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -n 1 | tr -dc 0-9)"
  [ -n "$free" ] || return 0 # sans outil de mesure, le nombre de places suffit
  now="$(date +%s)"
  for k in 1 2 photo1 photo2 photo3 photo4; do
    since="$(cat "$(_window_token_dir $k)/since" 2>/dev/null)"
    [ -n "$since" ] && [ $((now - since)) -lt 30 ] && need=$((need + 2300))
  done
  [ "$free" -ge "$need" ]
}
_window_photo_busy() {
  local k dir
  for k in 1 2 3 4; do
    dir="$(_window_token_dir photo$k)"
    [ -d "$dir" ] && [ -z "$(find "$dir" -maxdepth 0 -mmin +5 2>/dev/null)" ] && return 0
  done
  return 1
}
# Contrôle de la mémoire et prise de la place d'un seul tenant : sans ce verrou, trois captures parties
# dans la même seconde se croyaient chacune seule, et la carte a lâché le parcours de la ronde (23/12, 13 h 20).
# Une des places $1 semble-t-elle libre ? Vu avant le verrou : ceux qui attendent ne le gardent pas pour rien.
_window_maybe_free() {
  local k dir until now; now="$(date +%s)"
  for k in $1; do
    dir="$(_window_token_dir $k)"; until=""
    [ -d "$dir" ] || return 0
    read -r until 2>/dev/null < "$dir/until"
    [ -n "$until" ] && [ "$now" -gt "$until" ] && return 0
    [ -n "$(find "$dir" -maxdepth 0 -mmin +5 2>/dev/null)" ] && return 0
  done
  return 1
}
_window_gate() {
  _window_maybe_free "$3" || return 1
  local gate; gate="$(dirname "$(_window_token_dir 1)")/window.gate"
  [ -n "$(find "$gate" -maxdepth 0 -mmin +1 2>/dev/null)" ] && rmdir "$gate" 2>/dev/null
  mkdir "$gate" 2>/dev/null || return 1
  local got=1 k
  if _window_photo_room; then
    for k in $3; do
      if _window_token_try "$(_window_token_dir $k)" "$1" "$2"; then WINDOW_TOKEN_SLOT="${k#photo}"; got=0; break; fi
    done
  fi
  rmdir "$gate" 2>/dev/null
  return $got
}
# Ordre d'arrivée des captures : un ticket par demandeur, rafraîchi à chaque essai. Sans lui, une série de
# captures doublait sans fin une demande seule (dix minutes d'attente, 23/12). Un ticket sans battement
# depuis plus d'une minute ne compte plus.
_window_my_turn() {
  local queue="$(dirname "$(_window_token_dir 1)")/window.queue" first
  mkdir -p "$queue"
  [ -n "${WINDOW_TICKET:-}" ] || WINDOW_TICKET="$queue/$(date +%s)-$$-$RANDOM"
  : > "$WINDOW_TICKET"
  first="$(find "$queue" -type f -mmin -2 2>/dev/null | sort | head -n 1)"
  find "$queue" -type f -mmin +5 -delete 2>/dev/null
  [ "$first" = "$WINDOW_TICKET" ]
}
# WINDOW_TOKEN_SLOT rend 1 à 3 : une sauvegarde à part par place (`tour-appdata-photo<n>`).
window_photo_take() {
  local waited=0
  WINDOW_TICKET=""
  while true; do
    if _window_my_turn && ! _window_round_on && ! _window_token_announced && _window_gate "${1:-?}" "${2:-180}" "photo1 photo2 photo3"; then
      rm -f "$WINDOW_TICKET"; WINDOW_TICKET=""; return 0
    fi
    if [ $((waited % 60)) -lt 3 ] && [ "$waited" -ge 3 ]; then
      echo "jeton: capture en attente depuis $waited s (places photo prises, mémoire vidéo pleine, mesure ou parcours de ronde en cours)" >&2
    fi
    sleep 3; waited=$((waited + 3))
  done
}
# Toujours dans le même ordre (1 puis 2) : deux demandeurs ne se bloquent pas l'un l'autre.
window_token_take_all() {
  local slot waited=0 wanted; wanted="$(_window_token_wanted)"
  while _window_round_on; do _window_token_wait "$waited"; waited=$((waited + 5)); done
  waited=0
  _window_token_announced || date +%s > "$wanted"
  for slot in 1 2; do
    until _window_token_try "$(_window_token_dir $slot)" "${1:-?}" "${2:-180}"; do
      touch -c "$wanted"
      _window_token_wait "$waited"; waited=$((waited + 5))
    done
  done
  waited=0
  while _window_photo_busy && [ "$waited" -lt 200 ]; do touch -c "$wanted"; sleep 2; waited=$((waited + 2)); done
  # L'annonce reste : tant que la mesure tourne, aucune capture ne part (240 s au plus).
  ( while sleep 20 && kill -0 "$$" 2>/dev/null && [ -d "$(_window_token_dir 1)" ]; do touch -c "$wanted" 2>/dev/null || exit; done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"; WINDOW_TOKEN_WANTED="$wanted"
  WINDOW_TOKEN_SLOT=1
}
