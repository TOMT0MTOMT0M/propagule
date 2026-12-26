# À inclure. Où est le dépôt, quel est le projet (même règle que projet.py), et quelle version du jeu est filmée.
# film_projet <valeur de --projet> [neuf] pose P (dossier du projet) ; sinon WHY dit pourquoi, et la fonction échoue.
#   un nom        → out/film/<nom>, créé si « neuf » est donné
#   un chemin     → tel quel ; relatif, il part de l'arbre principal (« out/studio/film » marche depuis une copie de travail)
# film_version <valeur de --version> pose V, le dossier du jeu à filmer :
#   vide          → la version figée que désigne version/ICI du projet
#   un dossier    → celui-là : le godot/ d'une copie de travail, code pas encore commité, ou une version figée d'ailleurs
FILM_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Depuis ce fichier, pas depuis le dossier courant : sous out/, git ne trouve aucun dépôt.
MAIN="$(cd "$FILM_HOME" && cd "$(git rev-parse --git-common-dir)/.." && pwd)"
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
film_projet() {
  case "$1" in
    "") WHY="projet manquant : --projet=<nom sous out/film/, ou dossier>"; return 1 ;;
    /*|[A-Za-z]:*) P="$1" ;;
    */*) P="$MAIN/$1" ;;
    *) P="$MAIN/out/film/$1"; [ "${2:-}" = neuf ] && [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]] && mkdir -p "$P/plans" ;;
  esac
  P="$(cd "$P" 2>/dev/null && pwd)" || { WHY="projet absent : $1 (figer.sh le crée, ou deposer.sh --version=)"; return 1; }
}
film_version() {
  local one="${1:-$P/version/$(cat "$P/version/ICI" 2>/dev/null || echo aucune)}"
  [ -f "$one/project.godot" ] || { WHY="pas de jeu à filmer dans $one : figer.sh, ou --version=<dossier godot>"; return 1; }
  V="$(cd "$one" && pwd)"
  [ -f "$V/addons/propagule/bin/godot_bridge.dll" ] && [ -d "$V/.godot" ] || { WHY="$V n'a pas sa DLL ou n'est pas importé (.godot)"; return 1; }
  # La version de Tom ne reçoit jamais rien, même un instant.
  [ "$V" -ef "$MAIN/out/jouable/godot" ] && { WHY="out/jouable est la version de Tom : figer.sh en fait une copie"; return 1; }
  # Une version figée garde ses scripts de caméra ; un arbre de travail est rendu comme il était.
  case "$V" in */version/g-*) TREE="" ;; *) TREE=1 ;; esac
}
# Les scripts de caméra propres au projet, copiés dans film/ de la version filmée ; aucun fichier du jeu n'est changé.
# outils/ : l'ancienne place de monde.gd, pour que out/studio/film marche tel quel.
film_scripts() {
  local places=("$P/plans"); [ -d "$P/outils" ] && places+=("$P/outils")
  find "${places[@]}" -name '*.gd' "$@"
}
# Dans un arbre de travail, film/ et override.cfg sont à nous le temps d'une prise ou d'un dépôt : film/.usage-<pid> dit
# qui s'en sert, le dernier parti enlève tout (film_ranger, à poser en `trap … EXIT` avant film_poser). Déjà là sans cette marque, ils sont à quelqu'un : on refuse.
FILM_MARK="; posé par scripts/film, retiré après la prise"
# Vrai si $1 est encore un de nos outils : après un redémarrage, Windows redonne le même numéro à n'importe qui.
_film_vivant() { kill -0 "$1" 2>/dev/null && tr '\0' ' ' 2>/dev/null < "/proc/$1/cmdline" | grep -qE '(tourner|deposer)\.sh'; }
_film_users() { # vrai si quelqu'un d'autre, encore en vie, se sert de film/
  local u; for u in "$V"/film/.usage-*; do
    [ -e "$u" ] && [ "${u##*-}" != $$ ] && _film_vivant "${u##*-}" && return 0; done; return 1
}
film_poser() {
  film_balayer
  if [ -n "$TREE" ]; then
    if [ -e "$V/override.cfg" ] && ! grep -qF "$FILM_MARK" "$V/override.cfg"; then WHY="$V a déjà un override.cfg, à garder"; return 1; fi
    if [ -d "$V/film" ] && [ -z "$(find "$V/film" -maxdepth 1 -name '.usage-*')" ]; then WHY="$V a déjà un dossier film/, à garder"; return 1; fi
    mkdir -p "$V/film" && : > "$V/film/.usage-$$" || { WHY="écriture impossible dans $V/film"; return 1; }
  fi
  WHY="copie impossible dans $V/film"
  mkdir -p "$V/film" && film_scripts -exec cp -f -t "$V/film" {} +
}
film_ranger() {
  [ -n "${TREE:-}" ] && [ -e "$V/film/.usage-$$" ] || return 0
  if _film_users; then rm -f "$V/film/.usage-$$"; else _film_oter; fi
}
# Ce qu'un arrêt brutal a laissé dans l'arbre : marqué par nous, et plus personne en vie ne s'en sert.
film_balayer() {
  [ -n "${TREE:-}" ] && [ -n "$(find "$V/film" -maxdepth 1 -name '.usage-*' 2>/dev/null)" ] && ! _film_users && _film_oter
  return 0
}
_film_oter() {
  rm -rf "${V:?}/film"
  [ ! -e "$V/film" ] || echo "FILM: attention, $V/film reste, à supprimer à la main" >&2
  [ -e "$V/override.cfg" ] || return 0
  if grep -qF "$FILM_MARK" "$V/override.cfg"; then rm -f "$V/override.cfg"
  else echo "FILM: attention, $V/override.cfg n'est pas de nous, laissé en place" >&2; fi
}
# Secondes de fenêtre : avec la marge de 60 s, on reste dans les 300 s du jeton.
film_garde() { [[ "$1" =~ ^[1-9][0-9]{0,2}$ ]] && [ "$1" -le 240 ] || { WHY="garde de 1 à 240 secondes, pas « $1 »"; return 1; }; }
# Chemin à donner à un programme Windows.
win() { (cd "$(dirname "$1")" && echo "$(pwd -W)/$(basename "$1")"); }
