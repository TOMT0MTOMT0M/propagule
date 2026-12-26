#!/usr/bin/env bash
# Compresse une capture, un film ou un extrait AVANT de le ranger sous out/ (décision 162).
#
#   bash scripts/compresser.sh <fichier ou dossier>... [--qualite=92] [--taille=LxH --ips=30] [--age=H] [--images] [--essai]
#
#   image  .png, .ppm (300 Ko et plus) -> .jpg, qualité 92, couleur pleine (4:4:4)
#   film   .rgb (brut, --taille dû)    -> .mp4, H.264 crf 16
#   film   .avi (sortie de Godot)      -> .mp4, H.264 crf 16
#   son    .wav (1 Mo et plus)         -> .mp3, qualité 2 (environ 190 kbit/s)
#
# L'original n'est supprimé qu'après relecture du fichier compressé (mêmes dimensions, même nombre d'images,
# même durée). Un dossier est parcouru en entier. Ne touche qu'à ce qui est sous out/ : jamais un fichier du jeu.
#
# Ce qui reste tel quel :
#   - un .png qui a de la transparence, ou de moins de 300 Ko (courbes, schémas : le PNG y est plus petit et net) ;
#   - tout dossier qui contient un fichier GARDER-PNG, et tous ses sous-dossiers (mesure au pixel près : y écrire
#     pourquoi, le retirer après) ;
#   - un fichier dont la version compressée existe déjà ;
#   - dans un dossier parcouru : les copies du projet (dossier qui contient .git), les caches de Godot, les
#     dossiers de compilation, les dossiers de jeu d'essai (appdata, data-*), la version jouable.
#
# --age=H : ne prend que les fichiers qui n'ont pas changé depuis H heures (ménage d'anciens lots sans gêner un
#           lot en cours). --images : laisse les films et les sons. --essai : ne change rien, dit ce qui serait gagné.
# Verdict : « COMPRESSER: PASS n fichier(s), a Mo -> b Mo » ou « COMPRESSER: FAIL … ».
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
quality=92; size=""; fps=30; dry=0; age=0; only_images=0; targets=()
for a in "$@"; do
  case "$a" in
    --qualite=*) quality="${a#*=}" ;;
    --taille=*) size="${a#*=}" ;;
    --ips=*) fps="${a#*=}" ;;
    --age=*) age="${a#*=}" ;;
    --essai) dry=1 ;;
    --images) only_images=1 ;;
    -*) echo "COMPRESSER: FAIL option inconnue : $a"; exit 2 ;;
    *) targets+=("$a") ;;
  esac
done
[ "${#targets[@]}" -gt 0 ] || { echo "COMPRESSER: FAIL rien à compresser (donner un fichier ou un dossier sous out/)"; exit 2; }
command -v ffmpeg >/dev/null 2>&1 && command -v ffprobe >/dev/null 2>&1 || { echo "COMPRESSER: FAIL ffmpeg absent (ne rien installer : le dire au producteur)"; exit 2; }
PY="$(command -v python 2>/dev/null || true)"
[ -n "$PY" ] && "$PY" -c "import PIL" 2>/dev/null || { echo "COMPRESSER: FAIL Python ou Pillow absent (ne rien installer : le dire au producteur)"; exit 2; }

for t in "${targets[@]}"; do
  [ -e "$t" ] || { echo "COMPRESSER: FAIL introuvable : $t"; exit 2; }
  full="$(cd "$(dirname "$t")" && pwd -P)/$(basename "$t")"
  case "$full/" in
    */out/*) ;;
    *) echo "COMPRESSER: FAIL hors de out/ : $t (on ne compresse jamais un fichier du jeu)"; exit 2 ;;
  esac
done

n=0; before=0; after=0; kept=0; failed=0
_bytes() { stat -c %s "$1" 2>/dev/null || echo 0; }
_done() { # original, compressé
  local o c; o=$(_bytes "$1"); c=$(_bytes "$2")
  n=$((n + 1)); before=$((before + o)); after=$((after + c))
  rm -f "$1"
}
_fail() { echo "  échec, original gardé : $1 ($2)"; failed=$((failed + 1)); [ -n "${3:-}" ] && rm -f "$3"; }
_count() { n=$((n + 1)); before=$((before + $(_bytes "$1"))); }

# Images, et liste des films et des sons trouvés.
media="$(mktemp)"; report="$(mktemp)"
"$PY" "$here/compresser.py" "$quality" "$age" "$dry" "$media" "${targets[@]}" >"$report" 2>&1
grep -v '^BILAN ' "$report"
if read -r _ i_n i_before i_after i_kept i_failed < <(grep '^BILAN ' "$report"); then
  n=$i_n; before=$i_before; after=$i_after; kept=$i_kept; failed=$i_failed
else
  echo "COMPRESSER: FAIL le passage des images s'est arrêté avant la fin (voir ci-dessus)"; rm -f "$media" "$report"; exit 1
fi

_frames() { ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$1" 2>/dev/null | tr -d '\r'; }
_tenths() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2>/dev/null | tr -d '\r' | awk '{printf "%d", $1 * 10}'; }

_rgb() {
  local f="$1" out="${1%.*}.mp4" w h want got
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  [ -n "$size" ] || { _fail "$f" "film brut : donner --taille=LxH"; return; }
  w="${size%x*}"; h="${size#*x}"
  want=$(($(_bytes "$f") / (w * h * 3)))
  [ "$want" -gt 0 ] && [ $((want * w * h * 3)) -eq "$(_bytes "$f")" ] || { _fail "$f" "la taille $size ne tombe pas juste"; return; }
  [ "$dry" = 1 ] && { _count "$f"; return; }
  ffmpeg -v error -y -f rawvideo -pix_fmt rgb24 -s "$size" -r "$fps" -i "$f" -c:v libx264 -crf 16 -preset slow -pix_fmt yuv420p "$out" </dev/null \
    || { _fail "$f" "ffmpeg" "$out"; return; }
  got=$(_frames "$out")
  [ "$got" = "$want" ] && _done "$f" "$out" || _fail "$f" "$got images au lieu de $want" "$out"
}

_avi() {
  local f="$1" out="${1%.*}.mp4" want got
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  [ "$dry" = 1 ] && { _count "$f"; return; }
  want=$(_frames "$f")
  ffmpeg -v error -y -i "$f" -c:v libx264 -crf 16 -preset slow -pix_fmt yuv420p -c:a aac -b:a 192k "$out" </dev/null \
    || { _fail "$f" "ffmpeg" "$out"; return; }
  got=$(_frames "$out")
  [ -n "$want" ] && [ "$got" = "$want" ] && _done "$f" "$out" || _fail "$f" "$got images au lieu de $want" "$out"
}

_wav() {
  local f="$1" out="${1%.*}.mp3" want got d
  [ -e "$out" ] && { kept=$((kept + 1)); return; }
  [ "$(_bytes "$f")" -ge 1048576 ] || { kept=$((kept + 1)); return; }
  [ "$dry" = 1 ] && { _count "$f"; return; }
  want=$(_tenths "$f")
  ffmpeg -v error -y -i "$f" -codec:a libmp3lame -q:a 2 "$out" </dev/null || { _fail "$f" "ffmpeg" "$out"; return; }
  got=$(_tenths "$out"); d=$((got - want)); [ "$d" -lt 0 ] && d=$((-d))
  [ -n "$want" ] && [ "$d" -le 2 ] && _done "$f" "$out" || _fail "$f" "durée ${got} au lieu de ${want} (dixièmes de s)" "$out"
}

while IFS= read -r f; do
  [ -n "$f" ] && [ "$only_images" = 0 ] || continue
  case "$f" in
    *.rgb) _rgb "$f" ;;
    *.avi | *.AVI) _avi "$f" ;;
    *.wav | *.WAV) _wav "$f" ;;
  esac
done <"$media"
rm -f "$media" "$report"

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
