#!/usr/bin/env bash
# Tourne UN plan d'un projet : 1920x1080, ultra, 60 images/s, son compris. D'habitude, c'est file.sh qui l'appelle.
# Usage : bash scripts/film/tourner.sh --projet=<p> [--version=<dossier godot>] [--garde=<s, 240>] <n°-nom> -- <arguments de Godot…>
#   ex. : … tourner.sh --projet=automne 7a-taiga -- --script res://tools/film/monde.gd -- --world=open --seed=1 --at=… --cles="…"
# Fait : prend la fenêtre par le jeton, lance la version figée du projet, enregistre, coupe entre les lignes
# `FILM: DEBUT <image>` et `FILM: FIN <image>` écrites par le script du plan (sans elles : tout le film), écrit
# plans/<n°-nom>.mp4, sa piste .wav et trois images (…-1.jpg, -2, -3), supprime le brut. Essai rapide : ESSAI=1 (moyen, 960x540).
# La prise se prépare dans prise/<n°-nom>/ et ne remplace la précédente que si tout est bon ; ratée, elle reste là, à regarder.
# Rend « FILM: PASS <mp4> <durée> » ou « FILM: FAIL … » (« FILM: REFUSED », code 75 : Tom joue). Journal : plans/journaux/<n°-nom>.log
# --version : ce jeu-là au lieu de la version figée du projet ; film/ et override.cfg en sont retirés après la prise.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/projet.sh"
fail() { echo "FILM: FAIL $*"; exit 1; }
DIT=""; VERS=""; NAME=""; HOLD=240
while [ $# -gt 0 ]; do case "$1" in
  --projet=*) DIT="${1#*=}" ;; --version=*) VERS="${1#*=}" ;; --garde=*) HOLD="${1#*=}" ;; --) shift; break ;;
  -*) fail "option inconnue : $1" ;; *) NAME="$1" ;; esac; shift; done
[[ "$NAME" =~ ^[A-Za-z0-9_-]+$ ]] && [ $# -gt 0 ] || fail "usage : tourner.sh --projet=<p> [--version=<dossier godot>] [--garde=s] <n°-nom> -- <arguments>, nom sans espace ni accent"
film_garde "$HOLD" && film_projet "$DIT" && film_version "$VERS" || fail "$WHY"
SIZE=1920x1080; PRESET=ultra; [ "${ESSAI:-0}" = 1 ] && { SIZE=960x540; PRESET=moyen; NAME="essai-$NAME"; }
LOG="$P/plans/journaux/$NAME.log"; RAW="$P/brut/$NAME.avi"; TAKE="$P/prise/$NAME"; OUT="$TAKE/$NAME.mp4"
mkdir -p "$P/plans/journaux" "$P/brut"
SET=("$NAME.mp4" "$NAME.wav" "$NAME-1.jpg" "$NAME-2.jpg" "$NAME-3.jpg")
# L'ancienne prise, écartée pendant la pose de la neuve, reprend sa place si la pose n'est pas allée au bout.
retablir() {
  local f; for f in "$TAKE/avant"/*; do [ ! -e "$f" ] || mv -f "$f" "$P/plans/" || return 1; done
}
# Un arrêt brutal pendant une pose : tant qu'un fichier neuf attend encore, elle n'est pas finie.
for f in "${SET[@]}"; do
  [ ! -e "$TAKE/$f" ] || { retablir || fail "$NAME l'ancienne prise est encore dans $TAKE/avant : la remettre dans plans/"; break; }
done
WINDOW_VERDICT=FILM
. "$FILM_HOME/../window-token.sh"
window_token_take "film $NAME" $((HOLD + 60))
# Interrompu, l'outil ferme le jeu avant de rendre la fenêtre.
JOB=""; trap '[ -z "$JOB" ] || { kill $JOB; wait $JOB; } 2>/dev/null; film_ranger; window_token_release' EXIT
film_poser || fail "$WHY"
# Réglages et caches à part : ni la partie ni les réglages de Tom. Ce dossier garde aussi les parties enregistrées
# par les plans joués : ce n'est pas qu'un cache.
USER="$P/appdata/Godot/app_userdata/PROPAGULE"; mkdir -p "$USER"
printf '[video]\n\npreset="%s"\nscale=1.0\nmax_fps=0\nvsync=false\nfullscreen=false\n' "$PRESET" > "$USER/settings.cfg"
APPDATA="$(win "$P/appdata")"; export APPDATA DISABLE_TWITCH_VULKAN_OVERLAY=1
# L'enregistrement prend la taille du projet, pas celle de --resolution ; images brutes en qualité haute.
# Sans bordure : sinon la barre des tâches rogne la fenêtre à 1061 pixels de haut, et l’image s’étire.
printf '%s\n[display]\n\nwindow/size/borderless=true\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\n\n[editor]\n\nmovie_writer/video_quality=0.92\n' "$FILM_MARK" "${SIZE%x*}" "${SIZE#*x}" > "$V/override.cfg"
rm -f "$RAW"
timeout -k 10 "$HOLD" "$GODOT" --path "$(win "$V")" --windowed --resolution "$SIZE" \
  --write-movie "$(win "$RAW")" --fixed-fps 60 "$@" > "$LOG" 2>&1 &
JOB=$!
# Un .avi s'arrête à 4 Go : au-delà il est illisible.
while kill -0 $JOB 2>/dev/null; do
  sleep 3
  [ "$(stat -c %s "$RAW" 2>/dev/null || echo 0)" -gt 3900000000 ] && { kill $JOB; echo "BRUT TROP GROS" >> "$LOG"; }
  # Un script de caméra qui casse n'atteint jamais sa fin : ne pas tenir la fenêtre pour rien.
  grep -aqE '^SCRIPT ERROR|Parse Error' "$LOG" && { sleep 2; kill $JOB 2>/dev/null; }
done
wait $JOB; CODE=$?; JOB=""
film_ranger
window_token_release
BAD="$(grep -aE '^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error|^FILM: FAIL|BRUT TROP GROS' "$LOG" | grep -avE 'leaked at exit|still in use at exit|Leaked instance|Pages in use exist at exit' | head -4 | tr '\r\n' '  ')"
[ -s "$RAW" ] || { tail -n 5 "$LOG"; fail "$NAME aucun film (code $CODE) $BAD"; }
# Avant d'encoder : une fenêtre rognée donne une hauteur impaire, que l'encodage refuse sans dire pourquoi.
DIM="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$RAW" 2>/dev/null | tr -d '\r')"
[ -n "$DIM" ] || fail "$NAME le film brut ne se lit pas (code $CODE), gardé : $RAW $BAD"
[ "$DIM" = "$SIZE" ] || { rm -f "$RAW"; fail "$NAME taille $DIM au lieu de $SIZE $BAD"; }
A="$(grep -aoE '^FILM: DEBUT [0-9]+' "$LOG" | tail -n 1 | grep -oE '[0-9]+$')"
B="$(grep -aoE '^FILM: FIN [0-9]+' "$LOG" | tail -n 1 | grep -oE '[0-9]+$')"
[ -n "$A" ] && [ -z "$B" ] && BAD="$BAD FILM: DEBUT sans FILM: FIN"
[ -z "$A" ] && [ -n "$B" ] && BAD="$BAD FILM: FIN sans FILM: DEBUT"
[ -n "$A" ] && [ -n "$B" ] && [ "$B" -le "$A" ] && { rm -f "$RAW"; fail "$NAME plan vide : DEBUT $A, FIN $B $BAD"; }
CUT=(); [ -n "$A" ] && CUT+=(-ss "$(awk "BEGIN{print $A/60}")")
[ -n "$A" ] && [ -n "$B" ] && CUT+=(-t "$(awk "BEGIN{print ($B-$A)/60}")")
rm -rf "$TAKE"; mkdir -p "$TAKE" && [ -z "$(ls -A "$TAKE")" ] || fail "$NAME $TAKE est tenu par un autre programme"
ffmpeg -v error -y ${CUT[@]+"${CUT[@]}"} -i "$RAW" -c:v libx264 -crf 14 -preset medium -pix_fmt yuv420p -c:a aac -b:a 256k -movflags +faststart "$OUT" </dev/null \
  || fail "$NAME encodage refusé (code $CODE), film brut gardé : $RAW $BAD"
LEN="$(ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "$OUT" 2>/dev/null | tr -d '\r')"
awk "BEGIN{exit !(\"$LEN\"+0 > 0)}" || { rm -f "$RAW"; fail "$NAME film vide, durée « $LEN » $BAD"; }
# Jamais plus loin que les dernières images : un plan très court en a quand même trois.
i=0; for part in 0.05 0.5 0.95; do i=$((i + 1))
  ffmpeg -v error -y -ss "$(awk "BEGIN{t=$LEN*$part; m=$LEN-0.05; if (t>m) t=m; print (t>0 ? t : 0)}")" -i "$OUT" -frames:v 1 -vf scale=1280:-2 -q:v 3 "$TAKE/$NAME-$i.jpg" </dev/null; done
# Piste sans perte, à côté du film.
ffmpeg -v error -y ${CUT[@]+"${CUT[@]}"} -i "$RAW" -vn -c:a pcm_s16le "$TAKE/$NAME.wav" </dev/null || BAD="$BAD pas de son"
rm -f "$RAW"
for f in "${SET[@]}"; do [ -s "$TAKE/$f" ] || BAD="$BAD il manque $f"; done
[ "$CODE" = 0 ] || BAD="$BAD code $CODE (124 : garde dépassée)"
[ -z "$BAD" ] || fail "$NAME $LEN s : $BAD ; prise ratée gardée à part : $TAKE"
# Tout ou rien : si Windows tient un des anciens fichiers (film ouvert dans un lecteur), l'ancienne prise revient entière.
mkdir "$TAKE/avant"
for f in "${SET[@]}"; do
  [ ! -e "$P/plans/$f" ] || mv -f "$P/plans/$f" "$TAKE/avant/" || {
    retablir; fail "$NAME l'ancienne prise est ouverte ailleurs ($f), gardée ; la nouvelle est dans $TAKE"; }
done
(cd "$TAKE" && mv -f "${SET[@]}" "$P/plans/") || {
  # Ce qui est déjà posé revient à côté : les deux prises restent entières.
  for f in "${SET[@]}"; do [ -e "$TAKE/$f" ] || mv -f "$P/plans/$f" "$TAKE/"; done
  retablir && fail "$NAME prise bonne, mais pas posée : elle est dans $TAKE, l'ancienne est gardée"
  fail "$NAME prise bonne, mais pas posée : elle est dans $TAKE, l'ancienne dans $TAKE/avant"; }
rm -rf "$TAKE"
echo "FILM: PASS $P/plans/$NAME.mp4 $LEN s$([ -z "$A" ] && echo ', non coupé (pas de FILM: DEBUT)')"
