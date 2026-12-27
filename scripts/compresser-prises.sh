#!/usr/bin/env bash
# À sourcer AVANT de changer APPDATA (Python y cherche Pillow). Compresse les images qu'un script de capture vient de prendre (décision 162), sans jamais
# changer son verdict : un échec garde les .png et le dit en une ligne.
#   compress_shots <image.png ou dossier>   → SHOT_FILE : le fichier qui reste (.jpg, ou .png s'il est gardé)
# Un fichier GARDER-PNG dans le dossier, ou au-dessus, garde les .png (mesure, comparaison au pixel).
# Hors de out/ : rien n'est compressé.
_shots_appdata="${APPDATA:-}"
compress_shots() {
  local t="$1" d up f said
  SHOT_FILE="$t"
  [ -e "$t" ] || return 0
  if [ -d "$t" ]; then d="$t"; else d="$(dirname "$t")"; fi
  up="$(cd "$d" && pwd)" || return 0
  case "$up/" in */out/*) ;; *) return 0 ;; esac
  while [ -n "$up" ]; do
    [ -e "$up/GARDER-PNG" ] && return 0
    [ "$(basename "$up")" = out ] && break
    up="${up%/*}"
  done
  # Le .jpg d'une prise précédente, au même nom : l'image neuve le remplace.
  if [ -d "$t" ]; then
    for f in "$t"/*.png; do [ "$f" -nt "${f%.png}.jpg" ] && rm -f "${f%.png}.jpg"; done
  else
    rm -f "${t%.png}.jpg"
  fi
  said="$(APPDATA="$_shots_appdata" bash scripts/compresser.sh --images "$t" 2>&1)" || echo "COMPRESSER: .png gardés ($(printf '%s\n' "$said" | tail -n 1))"
  [ -f "$t" ] || { [ -s "${t%.png}.jpg" ] && SHOT_FILE="${t%.png}.jpg"; }
  return 0
}
