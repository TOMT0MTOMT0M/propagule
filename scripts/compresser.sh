#!/usr/bin/env bash
# Compresse une capture, un film ou un extrait AVANT de le ranger sous out/ (décision 162).
#
#   bash scripts/compresser.sh <fichier ou dossier>... [--qualite=92] [--taille=LxH --ips=30] [--essai]
#
#   image  .png, .ppm (300 Ko et plus) -> .jpg, qualité 92, couleur pleine (4:4:4)
#   film   .rgb (brut, --taille dû)   -> .mp4, H.264 crf 16
#   film   .avi (sortie de Godot)     -> .mp4, H.264 crf 16
#   son    .wav (1 Mo et plus)        -> .mp3, qualité 2 (environ 190 kbit/s)
#
# L'original n'est supprimé qu'après relecture du fichier compressé (mêmes dimensions, même nombre d'images,
# même durée). Un dossier est parcouru en entier. Ne touche qu'à ce qui est sous out/ : jamais un fichier du jeu.
#
# Ce qui reste tel quel :
#   - un .png qui a de la transparence, ou de moins de 300 Ko (courbes, schémas : le PNG y est plus petit et net) ;
#   - tout dossier qui contient un fichier GARDER-PNG (mesure au pixel près : y écrire pourquoi, le retirer après) ;
#   - un fichier dont la version compressée existe déjà.
#
# --essai : ne change rien, dit ce qui serait gagné.
# Verdict : « COMPRESSER: PASS n fichier(s), a Mo -> b Mo » ou « COMPRESSER: FAIL … ».
set -u

quality=92; size=""; fps=30; dry=0; targets=()
for a in "$@"; do
  case "$a" in
    --qualite=*) quality="${a#*=}" ;;
    --taille=*) size="${a#*=}" ;;
    --ips=*) fps="${a#*=}" ;;
    --essai) dry=1 ;;
    -*) echo "COMPRESSER: FAIL option inconnue : $a"; exit 2 ;;
    *) targets+=("$a") ;;
  esac
done
[ "${#targets[@]}" -gt 0 ] || { echo "COMPRESSER: FAIL rien à compresser (donner un fichier ou un dossier sous out/)"; exit 2; }
command -v ffmpeg >/dev/null 2>&1 && command -v ffprobe >/dev/null 2>&1 || { echo "COMPRESSER: FAIL ffmpeg absent (ne rien installer : le dire au producteur)"; exit 2; }
PY="$(command -v python 2>/dev/null || true)"

n=0; before=0; after=0; kept=0; failed=0
_bytes() { stat -c %s "$1" 2>/dev/null || echo 0; }
_done() { # original, compressé
  local o c; o=$(_bytes "$1"); c=$(_bytes "$2")
  n=$((n + 1)); before=$((before + o)); after=$((after + c))
  rm -f "$1"
}
_fail() { echo "  échec, original gardé : $1 ($2)"; failed=$((failed + 1)); [ -n "${3:-}" ] && rm -f "$3"; }

_png() {
  local f="$1" out="${1%.*}.jpg" why
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  [ "$(_bytes "$f")" -ge 307200 ] || { kept=$((kept + 1)); return; }
  [ -n "$PY" ] || { _fail "$f" "python absent"; return; }
  if [ "$dry" = 1 ]; then n=$((n + 1)); before=$((before + $(_bytes "$f"))); return; fi
  why=$("$PY" - "$f" "$out" "$quality" <<'PYEOF' 2>&1
import sys
from PIL import Image
src, dst, q = sys.argv[1], sys.argv[2], int(sys.argv[3])
im = Image.open(src); im.load()
if im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info:
    alpha = im.convert("RGBA").getchannel("A")
    if alpha.getextrema()[0] < 255:
        print("TRANSPARENT"); sys.exit(0)
im.convert("RGB").save(dst, "JPEG", quality=q, subsampling=0, optimize=True)
back = Image.open(dst); back.load()
print("OK" if back.size == im.size else "TAILLE")
PYEOF
)
  case "$why" in
    OK) _done "$f" "$out" ;;
    TRANSPARENT) kept=$((kept + 1)) ;;
    *) _fail "$f" "${why##*$'\n'}" "$out" ;;
  esac
}

_frames() { ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$1" 2>/dev/null | tr -d '\r'; }

_rgb() {
  local f="$1" out="${1%.*}.mp4" w h want got
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  [ -n "$size" ] || { _fail "$f" "film brut : donner --taille=LxH"; return; }
  w="${size%x*}"; h="${size#*x}"
  want=$(($(_bytes "$f") / (w * h * 3)))
  [ "$want" -gt 0 ] && [ $((want * w * h * 3)) -eq "$(_bytes "$f")" ] || { _fail "$f" "la taille $size ne tombe pas juste"; return; }
  if [ "$dry" = 1 ]; then n=$((n + 1)); before=$((before + $(_bytes "$f"))); return; fi
  ffmpeg -v error -y -f rawvideo -pix_fmt rgb24 -s "$size" -r "$fps" -i "$f" -c:v libx264 -crf 16 -preset slow -pix_fmt yuv420p "$out" </dev/null \
    || { _fail "$f" "ffmpeg" "$out"; return; }
  got=$(_frames "$out")
  [ "$got" = "$want" ] && _done "$f" "$out" || _fail "$f" "$got images au lieu de $want" "$out"
}

_avi() {
  local f="$1" out="${1%.*}.mp4" want got
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  if [ "$dry" = 1 ]; then n=$((n + 1)); before=$((before + $(_bytes "$f"))); return; fi
  want=$(_frames "$f")
  ffmpeg -v error -y -i "$f" -c:v libx264 -crf 16 -preset slow -pix_fmt yuv420p -c:a aac -b:a 192k "$out" </dev/null \
    || { _fail "$f" "ffmpeg" "$out"; return; }
  got=$(_frames "$out")
  [ -n "$want" ] && [ "$got" = "$want" ] && _done "$f" "$out" || _fail "$f" "$got images au lieu de $want" "$out"
}

_seconds() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2>/dev/null | tr -d '\r' | awk '{printf "%d", $1 * 10}'; }

_wav() {
  local f="$1" out="${1%.*}.mp3" want got d
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  [ "$(_bytes "$f")" -ge 1048576 ] || { kept=$((kept + 1)); return; }
  if [ "$dry" = 1 ]; then n=$((n + 1)); before=$((before + $(_bytes "$f"))); return; fi
  want=$(_seconds "$f")
  ffmpeg -v error -y -i "$f" -codec:a libmp3lame -q:a 2 "$out" </dev/null || { _fail "$f" "ffmpeg" "$out"; return; }
  got=$(_seconds "$out"); d=$((got - want)); [ "$d" -lt 0 ] && d=$((-d))
  [ -n "$want" ] && [ "$d" -le 2 ] && _done "$f" "$out" || _fail "$f" "durée ${got} au lieu de ${want} (dixièmes de s)" "$out"
}

_one() {
  local f="$1" dir
  dir="$(dirname "$f")"
  case "$f" in
    *.png | *.PNG | *.ppm) [ -e "$dir/GARDER-PNG" ] && { kept=$((kept + 1)); return; }; _png "$f" ;;
    *.rgb) _rgb "$f" ;;
    *.avi) _avi "$f" ;;
    *.wav | *.WAV) _wav "$f" ;;
    *) kept=$((kept + 1)) ;;
  esac
}

for t in "${targets[@]}"; do
  [ -e "$t" ] || { echo "COMPRESSER: FAIL introuvable : $t"; exit 2; }
  full="$(cd "$(dirname "$t")" && pwd -P)/$(basename "$t")"
  case "$full/" in
    */out/* | */propagule-ssd/out/*) ;;
    *) echo "COMPRESSER: FAIL hors de out/ : $t (on ne compresse jamais un fichier du jeu)"; exit 2 ;;
  esac
  if [ -d "$t" ]; then
    while IFS= read -r -d '' f; do _one "$f"; done < <(find "$t" -type f \( -iname '*.png' -o -name '*.ppm' -o -name '*.rgb' -o -name '*.avi' -o -iname '*.wav' \) -not -path '*/tree/*' -not -path '*/.godot/*' -not -path '*/target/*' -print0)
  else
    _one "$t"
  fi
done

mo() { awk -v b="$1" 'BEGIN { printf "%.1f", b / 1048576 }'; }
if [ "$dry" = 1 ]; then
  echo "COMPRESSER: ESSAI $n fichier(s) à compresser, $(mo "$before") Mo aujourd'hui, $kept laissé(s) tel(s) quel(s) ; rien n'a changé"
  exit 0
fi
if [ "$failed" -gt 0 ]; then
  echo "COMPRESSER: FAIL $failed échec(s), originaux gardés ; $n fichier(s) compressé(s), $(mo "$before") Mo -> $(mo "$after") Mo"
  exit 1
fi
echo "COMPRESSER: PASS $n fichier(s), $(mo "$before") Mo -> $(mo "$after") Mo, $kept laissé(s) tel(s) quel(s)"
