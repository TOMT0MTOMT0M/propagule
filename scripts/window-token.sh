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
# Les fenêtres légères (480x270 du contrôle de rive, sans affichage) ne prennent rien.
_window_token_dir() {
  local main
  main="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
  mkdir -p "$main/out/studio"
  if [ "$1" = 1 ]; then echo "$main/out/studio/window.lock"; else echo "$main/out/studio/window2.lock"; fi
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
  WINDOW_TOKENS=""; WINDOW_TOKEN_IDS=""; WINDOW_TOKEN_BEATS=""
  return 0
}
_window_token_wait() {
  if [ $(($1 % 60)) -eq 0 ]; then
    echo "jeton: j'attends depuis $1 s. Place 1 : $(_window_token_who "$(_window_token_dir 1)"). Place 2 : $(_window_token_who "$(_window_token_dir 2)")" >&2
  fi
  sleep 5
}
window_token_take() {
  local one two waited=0
  one="$(_window_token_dir 1)"; two="$(_window_token_dir 2)"
  while true; do
    if _window_token_try "$one" "${1:-?}" "${2:-180}"; then WINDOW_TOKEN_SLOT=1; return 0; fi
    if _window_token_try "$two" "${1:-?}" "${2:-180}"; then WINDOW_TOKEN_SLOT=2; return 0; fi
    _window_token_wait "$waited"; waited=$((waited + 5))
  done
}
# Toujours dans le même ordre (1 puis 2) : deux demandeurs ne se bloquent pas l'un l'autre.
window_token_take_all() {
  local slot waited=0
  for slot in 1 2; do
    until _window_token_try "$(_window_token_dir $slot)" "${1:-?}" "${2:-180}"; do
      _window_token_wait "$waited"; waited=$((waited + 5))
    done
  done
  WINDOW_TOKEN_SLOT=1
}
