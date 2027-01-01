#!/usr/bin/env bash
# Y a-t-il de la place sur la machine ? Ne prend ni place, ni verrou, n'arrête rien.
# Au passage, lance en fond le ménage des copies de travail finies, une fois toutes les 6 h au plus (scripts/menage.sh).
# Usage : bash scripts/machine.sh          (à lire avant une compilation, une suite de tests ou une fenêtre)
# Rend l'état, puis deux verdicts : « RUST: OUI|NON » et « IMAGE: OUI|ATTENTE|NON », avec la raison d'un non.
# Les passages Rust se comptent sur toute la machine, projets confondus : ils partagent disque et mémoire.
# « RUST: OUI » ne réserve rien : `bash scripts/rust.sh test -p <crate>` attend et prend sa place (26/12/2026).
# « IMAGE: OUI » ne remplace pas le jeton : vue.sh, tour.sh et les bancs prennent leur place eux-mêmes.
# « COPIE: OUI|NON » : peut-on ouvrir une copie de travail ou un agent de plus (décision 208) ?
# Drapeau : out/studio/TOM-JOUE dans l'arbre principal, posé et retiré par le producteur.
# Deux fenêtres en tout, jamais deux pleines en « ultra », surveillées (décisions 171 et 308) : règle et seuils en tête de scripts/window-token.sh, qui les tient.
# Limites : docs/studio/README.md, « La machine ».
set -u
# Passages cargo de front : quatre, moins un par grande fenêtre ouverte (décisions 170 et 171), réglé dans scripts/rust-token.sh.
RAM_MIN="${MACHINE_RAM_MIN:-8}"           # Go libres pour lancer une compilation ou une fenêtre (décision 153)
DISK_MIN="${MACHINE_DISK_MIN:-80}"        # Go libres sur le disque qui porte out/ (le SSD, décisions 144 et 159)
COPY_DISK_MIN=90                         # Go libres pour ouvrir une copie qui compile (1 à 5 Go) : 10 de marge avant l'arrêt des compilations
COPY_LIGHT_MIN=82                        # Go libres pour une copie de jet sans compilation (0,5 Go au plus ; décision 349)
COPY_RAM_MIN=12                          # Go de mémoire libre pour ouvrir une copie ou un agent
COPY_MAX=5                               # copies par direction
VIDEO_MIN="${WINDOW_PHOTO_NEED:-3000}"    # Mo libres pour ouvrir une fenêtre (même seuil que window-token.sh)

# Depuis ce fichier, pas depuis le dossier courant : sous out/, git ne trouve aucun dépôt, et ni TOM-JOUE ni l'alerte n'étaient vus.
main="$(cd "$(dirname "${BASH_SOURCE[0]}")" && cd "$(git rev-parse --git-common-dir)/.." && pwd)"
play=non; [ -e "$main/out/studio/TOM-JOUE" ] && { play=oui; }

# Passages Rust : places du jeton, plus les cargo lancés sans lui (règle de compte : scripts/rust-token.sh).
. "$(dirname "$0")/rust-token.sh"
rust_token_count; cargo="$_used"; rust_token_cap
# ram en Go entiers ; disque de out/ (le SSD C:, décision 144) en % de temps occupé.
read -r ram disk <<<"$(powershell -NoProfile -Command '
  $r = [math]::Floor((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB)
  $i = (Get-CimInstance Win32_PerfFormattedData_PerfDisk_LogicalDisk | Where-Object Name -eq "C:").PercentIdleTime
  if ($null -eq $i) { $d = "?" } else { $d = 100 - [math]::Min(100, $i) }
  "$r $d"' | tr -d '\r')"
# Fenêtres ouvertes et signes d'alerte : même lecture que le jeton.
. "$(dirname "$0")/window-token.sh"
_window_signs; full=0; _window_full photo && full=1; windows="$_open"; most="$_window_max"; alarm=""
[ -e "$main/out/studio/UNE-FENETRE" ] && { most=1; windows="$_open"; alarm="$(tail -n 1 "$main/out/studio/UNE-FENETRE")"; alarm="${alarm:-raison non écrite}"; }
[ "$_open" -gt 0 ] && [ "$VIDEO_MIN" -lt "$WINDOW_BESIDE_NEED" ] && VIDEO_MIN="$WINDOW_BESIDE_NEED"
video="$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -n 1 | tr -dc 0-9)"

. "$(dirname "$0")/promise.sh"; promise_read || :
room="$(df -BG "$main/out" 2>/dev/null | awk 'NR==2{print $4}' | tr -dc 0-9)"
echo "MACHINE: $cargo passage(s) Rust sur $_cap (dont $_raw sans jeton), ${ram:-?} Go de mémoire libre, ${_promised:-?} Go promis sur ${_limit:-?} (marge ${_margin:-?}), ${room:-?} Go libres pour out/, disque de out/ (C:) occupé à ${disk:-?} %, ${video:-?} Mo de mémoire vidéo libre, fenêtres pleines : $windows sur $most (petites : $((_open - _large))), Tom joue : $play"
[ -z "$alarm" ] || echo "ALERTE: une seule fenêtre, $alarm"
soft=; most_light=4; [ -e "$main/out/studio/MACHINE-DOUCE" ] && { soft=" (MACHINE-DOUCE : une seule de chaque)"; most_light=1; }
light=0; for f in "$main"/out/studio/leger-*.lock/pid; do pid=; read -r pid 2>/dev/null < "$f"; [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && light=$((light + 1)); done
echo "SANS FENÊTRE: $light place(s) prise(s) sur $most_light$soft"
[ -n "${ram:-}" ] && [ "$ram" -lt 6 ] && echo "MÉMOIRE: sous 6 Go libres, prévenir dir-technique (décision 307)"
[ "$play" = non ] && ( bash "$(dirname "$0")/menage.sh" --auto >/dev/null 2>&1 & )
if [ -z "${ram:-}" ]; then echo "RUST: NON (état de la machine illisible)"
elif [ "$play" = oui ]; then echo "RUST: NON (Tom joue : ni compilation, ni test, ni Godot, même sans affichage)"
elif [ "$_cap" = 0 ]; then echo "RUST: NON (mode doux : une fenêtre est ouverte ou attend)"
elif [ "$cargo" -ge "$_cap" ]; then if [ "$_wanted" = 0 ] && [ "$cargo" -lt "$RUST_MAX" ] && [ $((cargo - _cap)) -lt "$RUST_EXTRA" ] && [ "$ram" -ge "$RUST_RAM_MORE" ]; then
    echo "RUST: OUI, place de plus si rien ne compile et le processeur est sous $RUST_CPU_MORE % (la file décide)"
  else echo "RUST: NON ($cargo passages déjà en cours)"; fi
elif [ "$ram" -lt "$RAM_MIN" ]; then echo "RUST: NON (moins de $RAM_MIN Go de mémoire libre)"
elif ! promise_allow "$main/out/studio" "$PROMISE_RUST" "" "$(date +%s)"; then echo "RUST: NON ($_why)"
elif [ -n "$room" ] && [ "$room" -lt "$DISK_MIN" ]; then echo "RUST: NON (moins de $DISK_MIN Go libres sur le disque de out/ : bash scripts/menage.sh --faire, puis le producteur)"
else echo "RUST: OUI"; fi
if [ "$play" = oui ]; then echo "IMAGE: NON (Tom joue)"
elif [ -n "${ram:-}" ] && [ "$ram" -lt "$RAM_MIN" ]; then echo "IMAGE: NON (moins de $RAM_MIN Go de mémoire libre)"
elif [ -z "$video" ]; then echo "IMAGE: NON (mémoire vidéo illisible)"
elif [ "$video" -lt "$VIDEO_MIN" ]; then echo "IMAGE: NON (moins de $VIDEO_MIN Mo de mémoire vidéo libre)"
elif [ "$windows" -ge "$most" ] || { [ "$full" = 1 ] && [ "$windows" -gt 0 ]; }; then echo "IMAGE: ATTENTE ($windows fenêtre(s) ouverte(s) sur $most : le jeton fait patienter)"
elif [ -n "$soft" ] && [ "$cargo" -gt 0 ]; then echo "IMAGE: ATTENTE (mode doux : un passage Rust tourne)"
elif ! promise_allow "$main/out/studio" "$PROMISE_WINDOW"; then echo "IMAGE: NON ($_why)"
else echo "IMAGE: OUI"; fi
# Copies de travail par direction, ou par chantier depuis la décision 349 : « dir-monde 4, morsure 3 ».
copies="$(git -C "$main" worktree list --porcelain 2>/dev/null | sed -n 's#^worktree .*/out/essaim/\([^/]*\)/.*#\1#p' | sort | uniq -c | sort -rn | awk '{printf "%s%s %s", (NR>1?", ":""), $2, $1}')"
if [ -n "$room" ] && [ "$room" -lt "$COPY_LIGHT_MIN" ]; then echo "COPIE: NON (moins de $COPY_LIGHT_MIN Go libres ; ouvertes : ${copies:-aucune})"
elif [ -n "${ram:-}" ] && [ "$ram" -lt "$COPY_RAM_MIN" ]; then echo "COPIE: NON (moins de $COPY_RAM_MIN Go de mémoire libre ; ouvertes : ${copies:-aucune})"
elif [ -n "$room" ] && [ "$room" -lt "$COPY_DISK_MIN" ]; then echo "COPIE: OUI sans compilation, NON pour du Rust (moins de $COPY_DISK_MIN Go libres ; ouvertes : ${copies:-aucune})"
else echo "COPIE: OUI, sous $COPY_MAX par direction ou chantier (ouvertes : ${copies:-aucune})"; fi
