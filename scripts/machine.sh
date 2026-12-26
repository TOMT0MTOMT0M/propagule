#!/usr/bin/env bash
# Y a-t-il de la place sur la machine ? Ne prend ni place, ni verrou, n'arrête rien.
# Au passage, lance en fond le ménage des copies de travail finies, une fois toutes les 6 h au plus (scripts/menage.sh).
# Usage : bash scripts/machine.sh          (à lire avant une compilation, une suite de tests ou une fenêtre)
# Rend l'état, puis deux verdicts : « RUST: OUI|NON » et « IMAGE: OUI|NON », avec la raison d'un non.
# Les passages Rust se comptent sur toute la machine, projets confondus : ils partagent disque et mémoire.
# « RUST: OUI » ne réserve rien : `bash scripts/rust.sh test -p <crate>` attend et prend sa place (26/12/2026).
# « IMAGE: OUI » ne remplace pas le jeton : vue.sh, tour.sh et les bancs prennent leur place eux-mêmes.
# Drapeau : out/studio/TOM-JOUE dans l'arbre principal, posé et retiré par le producteur.
# Une seule fenêtre à la fois, lourde ou légère (décision 160) : le jeton la tient, « IMAGE: OUI » ne dit pas que la place est libre.
# Limites : docs/studio/README.md, « La machine ».
set -u
RUST_MAX="${MACHINE_RUST_MAX:-2}"         # passages cargo de front (décision 160 : deux ; trois selon la décision 153, après le crash du 26/12 ; quatre avant, mesuré)
RAM_MIN="${MACHINE_RAM_MIN:-8}"           # Go libres pour lancer une compilation ou une fenêtre (décision 153)
DISK_MIN="${MACHINE_DISK_MIN:-80}"        # Go libres sur le disque qui porte out/ (le SSD, décisions 144 et 159)
VIDEO_MIN="${WINDOW_PHOTO_NEED:-3000}"    # Mo libres pour ouvrir une fenêtre (même seuil que window-token.sh)

main="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
play=non; [ -e "$main/out/studio/TOM-JOUE" ] && { play=oui; }

# Passages Rust : places du jeton, plus les cargo lancés sans lui (règle de compte : scripts/rust-token.sh).
. "$(dirname "$0")/rust-token.sh"
rust_token_count; cargo="$_used"
# ram en Go entiers ; disque de out/ (le SSD C:, décision 144) en % de temps occupé.
read -r ram disk <<<"$(powershell -NoProfile -Command '
  $r = [math]::Floor((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB)
  $i = (Get-CimInstance Win32_PerfFormattedData_PerfDisk_LogicalDisk | Where-Object Name -eq "C:").PercentIdleTime
  if ($null -eq $i) { $d = "?" } else { $d = 100 - [math]::Min(100, $i) }
  "$r $d"' | tr -d '\r')"
video="$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -n 1 | tr -dc 0-9)"

room="$(df -BG "$main/out" 2>/dev/null | awk 'NR==2{print $4}' | tr -dc 0-9)"
echo "MACHINE: $cargo passage(s) Rust sur $RUST_MAX (dont $_raw sans jeton), ${ram:-?} Go de mémoire libre, ${room:-?} Go libres pour out/, disque de out/ (C:) occupé à ${disk:-?} %, ${video:-?} Mo de mémoire vidéo libre, Tom joue : $play"
[ "$play" = non ] && ( bash "$(dirname "$0")/menage.sh" --auto >/dev/null 2>&1 & )
if [ -z "${ram:-}" ]; then echo "RUST: NON (état de la machine illisible)"
elif [ "$play" = oui ]; then echo "RUST: NON (Tom joue : ni compilation, ni test, ni Godot, même sans affichage)"
elif [ "$cargo" -ge "$RUST_MAX" ]; then echo "RUST: NON ($cargo passages déjà en cours)"
elif [ "$ram" -lt "$RAM_MIN" ]; then echo "RUST: NON (moins de $RAM_MIN Go de mémoire libre)"
elif [ -n "$room" ] && [ "$room" -lt "$DISK_MIN" ]; then echo "RUST: NON (moins de $DISK_MIN Go libres sur le disque de out/ : bash scripts/menage.sh --faire, puis le producteur)"
else echo "RUST: OUI"; fi
if [ "$play" = oui ]; then echo "IMAGE: NON (Tom joue)"
elif [ -n "${ram:-}" ] && [ "$ram" -lt "$RAM_MIN" ]; then echo "IMAGE: NON (moins de $RAM_MIN Go de mémoire libre)"
elif [ -z "$video" ]; then echo "IMAGE: NON (mémoire vidéo illisible)"
elif [ "$video" -lt "$VIDEO_MIN" ]; then echo "IMAGE: NON (moins de $VIDEO_MIN Mo de mémoire vidéo libre)"
else echo "IMAGE: OUI"; fi
