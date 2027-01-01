#!/usr/bin/env bash
# Jeton des fenêtres du jeu.
# LIMITE EN VIGUEUR (décision 308, Tom, 31/12) : DEUX fenêtres en tout sur la machine, si la mémoire vidéo le permet : une pleine et une
# petite, ou deux petites, ou deux pleines dont une au moins sous « ultra » (elle le dit : `WINDOW_REDUCED=1` avant de prendre sa place).
#  - pleine LONGUE (`window_token_take` : ronde, parcours, film, banc) : une seule, donc jamais deux rondes ni deux films ;
#  - pleine CAPTURE (`window_photo_take`) ;
#  - PETITE (`window_small_take` : 480x270, profil « preuve »).
# Rien sous 8 Go de mémoire libre ni 3 Go de mémoire vidéo libre ; 4,3 Go pour ouvrir à côté d'une autre. Une pleine
# attend aussi que les passages Rust soient au plus quatre moins le nombre de pleines, elle comprise (rust-token.sh).
# SURVEILLANCE, avant chaque prise puis toutes les 30 s tant qu'une fenêtre est ouverte : nouveau rapport de Windows
# (LiveKernelReports), erreur du pilote de la carte ou arrêt brutal au journal de Windows, carte qui ne répond plus,
# mémoire vidéo sous 1,5 Go à plusieurs fenêtres ou sous 0,5 Go à une seule.
# Au premier signe, `out/studio/UNE-FENETRE` est écrit avec la raison et la limite retombe à UNE fenêtre, toutes
# sortes confondues. Seule `dir-technique` lève l'alerte (`window_alarm_clear`), une fois la cause regardée.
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
#    noms de place, et assez de mémoire vidéo (une rive prend 2,1 Go sur 8).
#    Une image attend un nombre de trames fixe : la lenteur ne la fausse pas, le manque de mémoire si.
#  - Les places longues restent au parcours, à la ronde et aux mesures de coût. Une mesure au calme
#    passe devant tout le monde et attend que les captures en cours soient finies.
#  - Pendant le parcours d'une ronde, rien ne démarre : ni capture, ni autre fenêtre, ni mesure.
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
. "${_window_token_home%/*}/promise.sh"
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
# coup ce qui était ouvert quand la machine s'est figée.
_window_note() {
  local name value rest free="?"
  while read -r name value rest; do [ "$name" = MemFree: ] && { free=$((value / 1048576)); break; }; done 2>/dev/null < /proc/meminfo
  _window_video
  printf '%(%F %T)T %s, %s Go libres, vidéo %s Mo libres\n' -1 "$1" "$free" "${_video:-?}" >> "$_window_studio/window.log" 2>/dev/null
}
# Mo de mémoire vidéo libre, dans _video ; vide sans outil de mesure ou s'il ne répond plus.
_window_video() {
  _video="$(timeout 10 nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null)"
  _video="${_video%%$'\n'*}"; _video="${_video//[!0-9]/}"
}
# --- Surveillance (décision 171) ---
_window_video_low=1500   # Mo libres : au-dessous, plusieurs fenêtres ouvertes, on revient à une seule
_window_video_floor=500  # la même chose avec une seule fenêtre ouverte
_window_alarm() {
  [ -e "$_window_studio/UNE-FENETRE" ] && return 0
  printf '%(%F %T)T %s\n' -1 "$1" > "$_window_studio/UNE-FENETRE"
  _window_note "! UNE SEULE FENÊTRE : $1"
  echo "jeton: ALERTE, une seule fenêtre désormais : $1. Prévenir dir-technique." >&2
}
# Réservé à dir-technique, la cause une fois regardée : `. scripts/window-token.sh; window_alarm_clear <ce qui a été vu>`.
# Tout signe antérieur est tenu pour vu (date du fichier window.vu).
window_alarm_clear() {
  touch "$_window_studio/window.vu"; rm -f "$_window_studio/UNE-FENETRE" "$_window_studio/window.signes"
  _window_note "! alerte levée : ${1:-sans raison donnée}"
}
# Un signe de malaise de la machine depuis window.vu ? Lu au plus une fois par minute, alerte déjà posée ou non : chaque
# signe est écrit une fois, et ajouté à UNE-FENETRE.
_window_signs() {
  local seen="$_window_studio/window.signes" since="$_window_studio/window.vu" sign
  _window_fresh "$seen" 1 && return 0
  touch "$seen"; [ -e "$since" ] || touch "$since"
  sign="$(find /c/Windows/LiveKernelReports -type f -newer "$since" 2>/dev/null)"
  if [ -n "$sign" ]; then _window_sign "nouveau rapport de Windows : ${sign%%$'\n'*}"; return 0; fi
  sign="$(WATCH_FROM="$(date -r "$since" +%FT%T)" timeout 30 powershell -NoProfile -Command '
    $r = [datetime]$env:WATCH_FROM
    foreach ($f in @{LogName="System";ProviderName="nvlddmkm";StartTime=$r}, @{LogName="System";ProviderName="Microsoft-Windows-Kernel-Power";Id=41;StartTime=$r}) {
      Get-WinEvent -FilterHashtable $f -MaxEvents 1 -ErrorAction SilentlyContinue |
        ForEach-Object { "{0} {1}, {2:dd/MM HH:mm:ss}" -f $_.ProviderName, $_.Id, $_.TimeCreated } }
    "LU"' 2>/dev/null | tr -d '\r')"
  case "$sign" in
    LU) ;;
    *LU) _window_sign "journal de Windows : ${sign%%$'\n'*}" ;;
    *) _window_note "! journal de Windows illisible, surveillance incomplète" ;;
  esac
}
_window_sign() {
  touch "$_window_studio/window.vu"
  if [ ! -e "$_window_studio/UNE-FENETRE" ]; then _window_alarm "$1"; return 0; fi
  printf '%(%F %T)T %s\n' -1 "$1" >> "$_window_studio/UNE-FENETRE"
  _window_note "! nouveau signe, alerte déjà en place : $1"
  echo "jeton: ALERTE, nouveau signe : $1. Prévenir dir-technique." >&2
}
# Un contrôle pendant qu'une fenêtre est ouverte. $1 : qui. _mute compte les silences de suite de la carte.
_window_watch() {
  _window_video
  if [ -z "$_video" ]; then
    _mute=$((${_mute:-0} + 1)); [ "$_mute" -lt 2 ] || _window_alarm "la carte graphique ne répond plus à nvidia-smi pendant $1"
  else
    _mute=0; _window_full toutes || :
    if [ "$_video" -lt "$_window_video_floor" ] || { [ "$_open" -gt 0 ] && [ "$_video" -lt "$_window_video_low" ]; }; then
      _window_alarm "$_video Mo de mémoire vidéo libres pendant $1"
    fi
  fi
  _window_signs
}
# Essaie la place $1 pour $2, garde $3 s. Reprend une place sans battement depuis 5 min, jamais celle d'un script vivant,
# même au-delà de sa garde : sa fenêtre est toujours là.
_window_token_try() {
  local dir="$1" _now
  # Un fichier à la place du dossier n'est tenu par personne.
  if [ -f "$dir" ]; then rm -f "$dir"; fi
  if [ -d "$dir" ]; then
    if _window_stale "$dir" 5; then
      echo "jeton: place périmée ($(_window_token_who "$dir")), reprise" >&2; rm -rf "$dir"
    fi
  fi
  mkdir "$dir" 2>/dev/null || return 1
  [ "${WINDOW_REDUCED:-0}" = 1 ] && touch "$dir/reduite" # sous « ultra » : une autre pleine peut s'ouvrir à côté
  local id="$$-$RANDOM"
  _window_now
  echo "$id" > "$dir/id"; printf '%s (pris à %(%H:%M:%S)T)\n' "$2" -1 > "$dir/owner"
  echo "$_now" > "$dir/since"; echo "$((_now + $3 + 20))" > "$dir/until"
  WINDOW_TOKENS="${WINDOW_TOKENS:-} $dir"; WINDOW_TOKEN_IDS="${WINDOW_TOKEN_IDS:-} $id"
  # Sorties fermées : sinon une tâche de fond attendrait ce sous-processus pour finir.
  ( while sleep 30 && kill -0 "$$" 2>/dev/null && [ "$(cat "$dir/id" 2>/dev/null)" = "$id" ]; do
      # -c : ne jamais créer. Sans lui, un battement tombé juste après la libération laissait un
      # fichier vide à la place du dossier, et la place était perdue pour tous (23/12/2026).
      touch -c "$dir" 2>/dev/null || exit
      _window_watch "$2"
    done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"
  trap window_token_release EXIT
  _window_note "+ ${dir##*/} $2, garde $3 s"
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
  # WINDOW_ROUND_KEEP=1 : la ronde enchaîne un autre parcours ; son annonce reste, deux minutes au plus.
  if [ "${WINDOW_ROUND_KEEP:-0}" != 1 ] && [ -n "${WINDOW_TOKEN_ROUND:-}" ] && [ "$(cat "$WINDOW_TOKEN_ROUND" 2>/dev/null)" = "$$" ]; then rm -f "$WINDOW_TOKEN_ROUND"; fi
  WINDOW_TOKEN_ROUND=""; WINDOW_TOKEN_WANTED=""; WINDOW_TOKENS=""; WINDOW_TOKEN_IDS=""; WINDOW_TOKEN_BEATS=""
  return 0
}
# --- Limite (décisions 171 et 308) ---
_window_max=2       # fenêtres en tout, petites comprises ; une seule si out/studio/UNE-FENETRE ou MACHINE-DOUCE existe
_window_ram_min=8   # Go de mémoire libre pour en ouvrir une
_window_all="1 2 photo1 photo2 photo3 photo4 small1 small2 small3"
# Vrai si aucune fenêtre de la classe $1 (longue, photo, legere, ou toutes : mesure au calme) ne doit partir ; `_why`
# dit pourquoi, `_open` combien sont ouvertes, `_large` combien de pleines. Une place dont le script vit encore compte même si sa durée de garde
# est passée : sa fenêtre est peut-être toujours là. Un script mort ne rafraîchit plus sa place, qui cesse de compter
# au bout de cinq minutes. Les siennes ne comptent pas.
_window_full() {
  local k name value rest _dir same=0 alone=0 heavy=0
  { [ -e "$_window_studio/UNE-FENETRE" ] || [ -e "$_window_studio/MACHINE-DOUCE" ] || [ "$1" = toutes ]; } && alone=1
  _why=""; _open=0; _large=0
  for k in $_window_all; do
    _window_dir $k
    [ -d "$_dir" ] || continue
    case " ${WINDOW_TOKENS:-} " in *" $_dir "*) continue ;; esac
    _window_stale "$_dir" 5 && continue
    _open=$((_open + 1)); case "$k" in small*) ;; *) _large=$((_large + 1)); [ -e "$_dir/reduite" ] || heavy=1 ;; esac
    case "$1:$k" in longue:[12]) same=1 ;; esac
    [ -e "$_dir/seule" ] && same=1 # mesure au calme : rien à côté
    _why="$_why${_why:+ ; }$(_window_token_who "$_dir")"
  done
  [ "$alone" = 1 ] && [ "$_open" -gt 0 ] && same=1
  [ "$_open" -ge "$_window_max" ] && same=1
  # Jamais deux pleines en « ultra » de front.
  [ "$1" != legere ] && [ "$heavy" = 1 ] && [ "${WINDOW_REDUCED:-0}" != 1 ] && same=1
  if [ "$same" = 1 ]; then _why="fenêtre déjà ouverte : $_why"; return 0; fi
  _why=""
  # Sans programme à lancer : le MemFree de Git Bash est la mémoire libre de Windows.
  while read -r name value rest; do
    if [ "$name" = MemFree: ]; then
      if [ "$value" -lt $((_window_ram_min * 1048576)) ]; then _why="moins de $_window_ram_min Go de mémoire libre"; return 0; fi
      break
    fi
  done 2>/dev/null < /proc/meminfo
  return 1
}
# Pleine de plus : les passages Rust doivent tenir dans quatre (RUST_BASE de rust-token.sh) moins les pleines, elle comprise (les deux gels du 26/12
# mêlaient grandes fenêtres et compilations). Un cargo lancé sans jeton n'est pas vu ici.
# En mode doux (MACHINE-DOUCE), une fenêtre et un cargo s'excluent, petites fenêtres comprises : la mémoire promise ne tient
# pas les deux (01/01/2027). La place Rust du script appelant ne compte pas.
_window_rust_ok() {
  local dir pid held=0 most="${1:-$((4 - ${_large:-0} - 1))}" # $1 : une autre limite
  local own=""; [ -e "$_window_studio/MACHINE-DOUCE" ] && { own="${PROPAGULE_RUST_PLACE:-}"; own="${own%|*}"; }
  [ "$most" -ge 1 ] || most=1
  [ -e "$_window_studio/MACHINE-DOUCE" ] && most=0
  for dir in "$_window_studio"/rust-[0-9].lock; do
    [ -n "$own" ] && [ "${dir##*/}" = "${own##*/}" ] && continue
    _window_stale "$dir" 3 && continue # sans battement : script mort, son numéro repris par un autre
    pid=""; read -r pid 2>/dev/null < "$dir/pid"
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && held=$((held + 1))
  done
  [ "$held" -le "$most" ] && return 0
  _why="$held passages Rust en cours, $most au plus avec cette fenêtre"; return 1
}
# $1 : secondes attendues ; $2 : classe demandée.
_window_token_wait() {
  if [ $(($1 % 60)) -eq 0 ]; then
    _window_full "${2:-longue}" || _window_rust_ok || :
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
# fenêtre ne démarre. `tour.sh` lancé par la ronde (TOUR_ROUND=1) pose et rafraîchit l'annonce ;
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
      _window_full legere || :
      echo "jeton: petite fenêtre en attente depuis $waited s (${_why:-mon tour, mémoire vidéo, ou mesure ou ronde en cours})" >&2
    fi
    sleep 5; waited=$((waited + 5))
  done
}
WINDOW_PHOTO_NEED="${WINDOW_PHOTO_NEED:-3000}" # Mo de mémoire vidéo libre exigés par capture
WINDOW_BESIDE_NEED=4300 # Mo exigés à côté d'une fenêtre déjà là : un monde ouvert prend 2,6 Go, il en reste 1,7
# Reste-t-il la place d'une capture de plus ? Celles parties depuis moins de 75 s n'ont pas encore
# pris leur mémoire : on la leur compte.
_window_photo_room() {
  local free since k need="$WINDOW_PHOTO_NEED" _now _dir _video
  [ "${_open:-0}" -gt 0 ] && [ "$need" -lt "$WINDOW_BESIDE_NEED" ] && need="$WINDOW_BESIDE_NEED"
  _window_video; free="$_video"
  if [ -z "$free" ]; then # sans outil de mesure, le nombre de places suffit ; un outil muet, lui, est un mauvais signe
    command -v nvidia-smi >/dev/null 2>&1 || return 0
    _why="nvidia-smi ne répond pas"; return 1
  fi
  _window_now
  for k in $_window_all; do
    _window_dir $k; since=""
    case " ${WINDOW_TOKENS:-} " in *" $_dir "*) continue ;; esac
    [ -d "$_dir" ] && read -r since 2>/dev/null < "$_dir/since"
    [ -n "$since" ] && [ $((_now - since)) -lt 75 ] && need=$((need + 2300))
  done
  [ "$free" -ge "$need" ]
}
# Contrôle de la mémoire et prise de la place d'un seul tenant : sans ce verrou, trois captures parties
# dans la même seconde se croyaient chacune seule, et la carte a lâché le parcours de la ronde (23/12, 13 h 20).
# Une des places $1 semble-t-elle libre ? Vu avant le verrou : ceux qui attendent ne le gardent pas pour rien.
_window_maybe_free() {
  local k _dir
  for k in $1; do
    _window_dir $k
    [ -d "$_dir" ] || return 0
    _window_stale "$_dir" 5 && return 0
  done
  return 1
}
# Une petite fenêtre n'attend pas cargo, sauf en mode doux.
_window_rust_free() { { [ "$1" = legere ] && [ ! -e "$_window_studio/MACHINE-DOUCE" ]; } || _window_rust_ok; }
# Reste-t-il la mémoire promise d'une fenêtre (promise.sh) ? Au bout de 20 min de refus de suite, le script rend la main :
# la mémoire ne redescendra pas toute seule. Jamais appelé sous un verrou.
WINDOW_MEMORY_WAIT="${WINDOW_MEMORY_WAIT:-1200}"
_window_own() { local d; _own=""; for d in ${WINDOW_TOKENS:-}; do _own="$_own ${d##*/}"; done; d="${PROPAGULE_RUST_PLACE:-}"; d="${d%|*}"; _own="$_own ${d##*/}"; }
_window_memory() {
  local _now _own _why=""; _window_own
  if promise_allow "$_window_studio" "$PROMISE_WINDOW" "$_own"; then promise_calm; return 0; fi
  _window_now
  # Un passage Rust ou une autre fenêtre tourne : sa fin rendra de la mémoire, ce refus-là ne compte pas.
  # Une mesure qui tient déjà sa place (« attend ») compte toujours : la machine entière attend derrière elle.
  if [ ! -e "$_window_studio/window.lock/attend" ] && promise_busy "$_window_studio" "$_own"; then promise_calm
  elif promise_tired "$WINDOW_MEMORY_WAIT"; then
    _window_ticket_end; window_token_release
    _window_note "! refusé, $_why (${WINDOW_ASKER:-?})"
    echo "${WINDOW_VERDICT:-JETON}: REFUSED ($_why ; $((WINDOW_MEMORY_WAIT / 60)) min d'attente, aucune fenêtre lancée)"; exit 75
  fi
  [ $((_now - ${WINDOW_MEMORY_SAID:-0})) -lt 60 ] || { WINDOW_MEMORY_SAID="$_now"; echo "jeton: fenêtre en attente, $_why" >&2; }
  return 1
}
# Mesure seule, ses places déjà prises : dernier contrôle sous le verrou de cargo, et sa place redevient jeune, pour qu'un cargo parti
# avant que le jeu ait pris sa mémoire la lui compte.
_window_reserve() {
  local rust="$_window_studio/rust.gate" _own got=1; _window_own
  _window_stale "$rust" 1 && { rm -f "$rust/pid"; rmdir "$rust" 2>/dev/null; }
  mkdir "$rust" 2>/dev/null || return 1
  echo "$$" > "$rust/pid"
  promise_allow "$_window_studio" "$PROMISE_WINDOW" "$_own" && { touch -c "$_window_studio/window.lock/owner"; rm -f "$_window_studio/window.lock/attend"; got=0; }
  rm -f "$rust/pid"; rmdir "$rust" 2>/dev/null
  return $got
}
_window_gate() {
  _window_maybe_free "$3" || return 1
  local class=longue; case "$3" in small*) class=legere ;; photo*) class=photo ;; esac
  _window_full $class && return 1
  _window_rust_free $class || return 1
  _window_photo_room || return 1 # avant le verrou, que cargo attend aussi
  _window_memory || return 1
  _window_signs
  local gate="$_window_studio/window.gate" _dir
  _window_stale "$gate" 1 && rmdir "$gate" 2>/dev/null
  mkdir "$gate" 2>/dev/null || return 1
  # Le verrou de prise de cargo aussi, sinon une fenêtre et un cargo partis au même instant ne se voient pas.
  local got=1 k rust="$_window_studio/rust.gate" _own; _window_own
  _window_stale "$rust" 1 && { rm -f "$rust/pid"; rmdir "$rust" 2>/dev/null; }
  mkdir "$rust" 2>/dev/null || { rmdir "$gate" 2>/dev/null; return 1; }
  echo "$$" > "$rust/pid"
  if ! _window_round_on && ! _window_token_announced && ! _window_full $class && _window_rust_free $class && _window_photo_room && promise_allow "$_window_studio" "$PROMISE_WINDOW" "$_own"; then
    for k in $3; do
      _window_dir $k
      if _window_token_try "$_dir" "$1" "$2"; then WINDOW_TOKEN_SLOT="${k#photo}"; got=0; break; fi
    done
  fi
  rm -f "$rust/pid"; rmdir "$rust" 2>/dev/null
  rmdir "$gate" 2>/dev/null
  return $got
}
# Ordre d'arrivée, une file par classe (`$1` : « photo », « legere », vide pour les longues) : un ticket par demandeur, rafraîchi à chaque essai. Sans lui, une série de
# captures doublait sans fin une demande seule (dix minutes d'attente, 23/12). Un ticket sans battement
# depuis plus d'une minute ne compte plus.
_window_my_turn() {
  local queue="$_window_studio/window.queue${1:+-$1}" first _now
  if [ -z "${WINDOW_TICKET:-}" ]; then
    mkdir -p "$queue"; find "$queue" -type f -mmin +5 -delete 2>/dev/null
    _window_now
    # Vérification d'une ronde (posé par ronde.sh seul) : premier de la file. Son parcours a déjà sa propre annonce.
    [ "${WINDOW_FIRST:-0}" = 1 ] && _now=0
    WINDOW_TICKET="$queue/$_now-$$-$RANDOM"
  fi
  echo "${WINDOW_ASKER:-?}" > "$WINDOW_TICKET" # qui attend : `cat out/studio/window.queue*/*`
  first="$(find "$queue" -type f -mmin -2 2>/dev/null | sort)"; first="${first%%$'\n'*}"
  [ "$first" = "$WINDOW_TICKET" ] || return 1
  local mine="${WINDOW_TICKET##*/}" k _dir _first_at
  # Une seule fenêtre en tout : une seule file aussi, dans l'ordre d'arrivée, toutes sortes confondues. Une petite ne
  # reste pas derrière une pleine que les passages Rust retiennent.
  if [ -e "$_window_studio/UNE-FENETRE" ] || [ -e "$_window_studio/MACHINE-DOUCE" ]; then
    for k in "" -photo -legere; do
      [ "$_window_studio/window.queue$k" = "$queue" ] && continue
      _window_before "$_window_studio/window.queue$k" || continue
      [ "${1:-}" = legere ] && ! _window_rust_ok && continue
      # Une légère est courte : elle passe devant une pleine, sauf si celle-ci attend depuis plus de cinq minutes
      # (demande de Tom, 27/12 : que les petits rendus n'attendent pas derrière les gros).
      _window_now; [ "${1:-}" = legere ] && [ "$_first_at" -gt 0 ] && [ $((_now - _first_at)) -lt 300 ] && continue
      return 1
    done
    return 0
  fi
  # Une plus grande arrivée avant moi passe d'abord, sauf si une longue déjà ouverte ou les passages Rust la retiennent.
  case "${1:-}" in
    photo) _window_before "$_window_studio/window.queue" || return 0 ;;
    legere)
      if ! _window_before "$_window_studio/window.queue"; then
        _window_before "$_window_studio/window.queue-photo" || return 0
        _window_full photo || _window_rust_ok || return 0
        return 1
      fi ;;
    *) return 0 ;;
  esac
  for k in 1 2; do _window_dir $k; [ -d "$_dir" ] && ! _window_stale "$_dir" 5 && return 0; done
  _window_full longue || _window_rust_ok || return 0
  return 1
}
# La file $1 a-t-elle une demande plus ancienne que la mienne ?
_window_before() {
  local first; first="$(find "$1" -type f -mmin -2 2>/dev/null | sort)"; first="${first%%$'\n'*}"; first="${first##*/}"
  _first_at="${first%%-*}"; _first_at="${_first_at:-0}" # heure d'arrivée ; 0 : prioritaire (ronde), ou file vide
  [ -n "$first" ] && [ "$_first_at" -lt "${mine%%-*}" ]
}
_window_ticket_end() { [ -n "${WINDOW_TICKET:-}" ] && rm -f "$WINDOW_TICKET"; WINDOW_TICKET=""; return 0; }
# WINDOW_TOKEN_SLOT rend 1 à 3 : une sauvegarde à part par place (`tour-appdata-photo<n>`).
window_photo_take() {
  local waited=0
  WINDOW_TICKET=""; WINDOW_ASKER="${1:-?}"
  while true; do
    if ! _window_play_clear; then sleep 3; continue; fi
    if _window_my_turn photo && ! _window_round_on && ! _window_token_announced && _window_gate "${1:-?}" "${2:-180}" "photo1 photo2 photo3"; then
      _window_ticket_end; return 0
    fi
    if [ $((waited % 60)) -lt 3 ] && [ "$waited" -ge 3 ]; then
      _window_full photo || _window_rust_ok || :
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
    until _window_play_clear && _window_dir $slot && _window_token_try "$_dir" "${1:-?}" "${2:-180}"; do
      touch -c "$wanted"
      _window_token_wait "$waited" toutes; waited=$((waited + 5))
    done
    touch "$_dir/seule" # plus rien ne part à côté, petites comprises, tant que cette place est tenue
  done
  _window_signs
  # Une mesure est seule, sans légère non plus : on attend la fin de celles qui tournent, sans limite de temps.
  while ! _window_play_clear || _window_full toutes || ! _window_photo_room; do touch -c "$wanted"; sleep 2; done
  # Ni à côté de plusieurs compilations : aucune ne part plus (rust-token.sh), une au plus finit à côté, cinq minutes au plus.
  # En mode doux, aucune à côté : sa fin est attendue, une demi-heure au plus (les tests d'une ronde durent 20 min).
  waited=0; slot=300; [ -e "$_window_studio/MACHINE-DOUCE" ] && slot=1800
  while [ "$waited" -lt "$slot" ] && { ! _window_play_clear || ! _window_rust_ok 1; }; do touch -c "$wanted" "$_window_studio"/window.lock "$_window_studio"/window2.lock; sleep 5; waited=$((waited + 5)); done
  # Mémoire promise : les voisins sont finis, elle est au plus bas. Dix minutes au plus, la machine entière attend derrière.
  touch "$_window_studio/window.lock/attend"
  promise_calm; WINDOW_ASKER="${1:-?}"; [ "$WINDOW_MEMORY_WAIT" -le 600 ] || WINDOW_MEMORY_WAIT=600
  until _window_memory && _window_reserve; do touch -c "$wanted" "$_window_studio"/window.lock "$_window_studio"/window2.lock; sleep 5; done
  # La place est prise avant que les voisins aient fini : cette ligne dit quand la mesure commence.
  _window_note "= ${1:-?} : seule, la mesure commence"
  # L'annonce reste : tant que la mesure tourne, aucune capture ne part (240 s au plus).
  ( while sleep 20 && kill -0 "$$" 2>/dev/null && [ -d "$_window_studio/window.lock" ]; do touch -c "$wanted" 2>/dev/null || exit; done ) >/dev/null 2>&1 &
  WINDOW_TOKEN_BEATS="${WINDOW_TOKEN_BEATS:-} $!"; WINDOW_TOKEN_WANTED="$wanted"
  WINDOW_TOKEN_SLOT=1
}
