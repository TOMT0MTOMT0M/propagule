#!/usr/bin/env bash
# Ménage des copies de travail : supprime celles dont le lot est fini, et dit pourquoi les autres restent.
# Usage : bash scripts/menage.sh            liste, ne supprime rien
#         bash scripts/menage.sh --faire    supprime les copies finies
#         bash scripts/menage.sh --faire <copie>…   la direction rend SES copies tout de suite : le point 3 ne compte plus,
#                                           les trois autres si ; rien d'autre n'est regardé (27/12)
#         bash scripts/menage.sh --auto     comme --faire, une fois toutes les 6 h au plus, journal dans out/studio/menage.log
#                                           (lancé en fond par scripts/machine.sh : personne n'a à y penser)
# Une copie est « finie » quand ces quatre points sont vrais :
#   1. son commit est dans la branche de travail de l'arbre principal ;
#   2. tout ce qui y reste non commité est déjà tel quel dans l'historique de cette branche
#      (les .uid et .import, que Godot refabrique, ne comptent pas) ;
#   3. rien n'y a été modifié depuis MENAGE_AGE_H heures (6 par défaut) ;
#   4. elle n'est pas verrouillée. Pour garder une copie : git worktree lock <chemin>.
# Une copie pas finie mais au repos depuis MENAGE_TARGET_H heures (48) perd seulement son dossier `target`,
# que Cargo refabrique.
# Ensuite, dans out/essaim seulement, ce qui se refabrique tout seul (décision 159) :
#   - le dossier de compilation (reconnu à son .rustc_info.json) d'une copie dont le lot est commité (points 1 et 2),
#     au repos depuis MENAGE_BUILD_H heures (2) ; ailleurs, ou lot pas commité, depuis MENAGE_CACHE_H heures (12) ;
#   - les caches du jeu dans les dossiers d'essai (app_userdata/PROPAGULE : cache, shader_cache, vulkan, audio_cache*,
#     landscape_*.bin), quand rien n'y a été écrit depuis MENAGE_CACHE_H heures. Sauvegardes, journaux et images restent.
#   Pour en garder un : y poser un fichier vide nommé .garder.
# Jamais touchés : l'arbre principal, out/jouable, out/ronde, out/verif, .claude/worktrees.
set -u
MODE="${1:-}"
case "$MODE" in ""|--faire|--auto) ;; *) echo "MÉNAGE: FAIL option inconnue : $MODE (--faire <copie>…)"; exit 2 ;; esac
# Une copie se reconnaît à la ligne de son fichier .git, propre à chacune. Pas à son chemin : le même dossier s'écrit
# T:/propagule/out ou C:/propagule-ssd, et `pwd -P` ne ramène pas l'un à l'autre (27/12).
mark_of() { _mark=""; [ -f "$1/.git" ] && read -r _mark < "$1/.git"; [ -n "$_mark" ]; }
named=$'\n' # copies nommées
for a in "${@:2}"; do
  [ "$MODE" = "--faire" ] || { echo "MÉNAGE: FAIL nommer une copie demande --faire"; exit 2; }
  mark_of "$a" || { echo "MÉNAGE: FAIL pas une copie de travail : $a"; exit 2; }
  case "$(cd "$a" && pwd -P)" in */out/essaim/?*/?*) named="$named$_mark"$'\n' ;; *) echo "MÉNAGE: FAIL hors de out/essaim : $a"; exit 2 ;; esac
done
AGE_H="${MENAGE_AGE_H:-6}"
TARGET_H="${MENAGE_TARGET_H:-48}"
BUILD_H="${MENAGE_BUILD_H:-2}"
CACHE_H="${MENAGE_CACHE_H:-12}"

list="$(git -C "$(dirname "${BASH_SOURCE[0]}")" worktree list --porcelain)" # depuis ce fichier : sous out/, git ne trouve aucun dépôt
main="$(printf '%s\n' "$list" | awk '/^worktree /{print substr($0,10); exit}')"
W="$(git -C "$main" rev-parse --abbrev-ref HEAD)"
studio="$main/out/studio"; mkdir -p "$studio"
now="$(date +%s)"

if [ "$MODE" = "--auto" ]; then
  stamp="$studio/menage.stamp"
  if [ -e "$stamp" ] && [ $(( now - $(stat -c %Y "$stamp") )) -lt $(( AGE_H * 3600 )) ]; then exit 0; fi
  touch "$stamp"; MODE="--faire"
  exec >>"$studio/menage.log" 2>&1
  echo "=== $(date '+%d/%m %H:%M') ménage automatique"
fi

lock="$studio/menage.lock"
own=1; [ "$named" = $'\n' ] || own=0 # copies nommées : rien de commun avec un ménage complet en cours, pas de verrou
if [ "$own" = 1 ] && ! mkdir "$lock" 2>/dev/null; then
  if [ $(( now - $(stat -c %Y "$lock") )) -gt 3600 ]; then rmdir "$lock" 2>/dev/null; fi
  mkdir "$lock" 2>/dev/null || { echo "MÉNAGE: un autre ménage tourne déjà"; exit 0; }
fi
objs="$studio/menage.objets.$$"
trap 'rm -f "$objs"; [ "$own" = 0 ] || rmdir "$lock" 2>/dev/null' EXIT
git -C "$main" rev-list --objects "$W" | cut -d' ' -f1 | sort > "$objs"

removed=0; kept=0; todo=0; settled=$'\n'
while read -r h locked w; do
  [ -z "$w" ] && continue
  [ "$w" = "$main" ] && continue
  case "$w" in */out/jouable|*/out/jouable/*|*/out/jouable-*|*/out/ronde|*/out/ronde/*|*/out/verif|*/out/verif/*|*/.claude/worktrees/*) continue;; esac
  if [ "$named" != $'\n' ]; then
    mark_of "$w" || continue
    case "$named" in *$'\n'"$_mark"$'\n'*) AGE_H=0 ;; *) continue ;; esac
  fi
  short="${w#"$main"/}"
  if [ ! -d "$w" ]; then echo "disparue    $short (git worktree prune la retire)"; continue; fi
  if [ "$locked" = 1 ]; then echo "gardée      $short : verrouillée"; kept=$((kept+1)); continue; fi

  why=""
  git -C "$main" merge-base --is-ancestor "$h" "$W" 2>/dev/null || why="son commit n'est pas dans $W"
  adm="$(git -C "$w" rev-parse --absolute-git-dir 2>/dev/null)"
  newest="$(stat -c %Y "$adm/HEAD" 2>/dev/null || echo 0)"
  # Un seul appel par outil pour toute la copie : fichier par fichier, il fallait vingt secondes par copie.
  mapfile -t files < <(git -c core.quotepath=off -C "$w" status --porcelain -uall | cut -c4- | sed 's/.* -> //; s/^"//; s/"$//' |
    while IFS= read -r f; do [ -f "$w/$f" ] && printf '%s\n' "$f"; done)
  out=0; names=""; codes=()
  if [ "${#files[@]}" -gt 0 ]; then
    m="$(cd "$w" && printf '%s\0' "${files[@]}" | xargs -0 stat -c %Y -- | sort -n | tail -n 1)"
    [ "${m:-0}" -gt "$newest" ] && newest="$m"
    for f in "${files[@]}"; do case "$f" in *.uid|*.import) ;; *) codes+=("$f");; esac; done
  fi
  if [ "${#codes[@]}" -gt 0 ]; then
    while IFS=$'\t' read -r b f; do
      if [ -z "$b" ] || ! grep -q -x -F "$b" "$objs"; then out=$((out+1)); [ "$out" -le 3 ] && names="$names $f"; fi
    done < <(paste <(printf '%s\n' "${codes[@]}" | git -C "$w" hash-object --stdin-paths 2>/dev/null) <(printf '%s\n' "${codes[@]}"))
  fi
  age=$(( (now - newest) / 3600 ))
  [ -z "$why" ] && [ "$out" -eq 0 ] && mark_of "$w" && settled="$settled$_mark"$'\n'
  if [ "$out" -gt 0 ]; then why="${why:+$why ; }$out fichier(s) pas dans le projet :$names"; fi
  if [ "$age" -lt "$AGE_H" ]; then why="${why:+$why ; }modifiée il y a moins de $AGE_H h"; fi

  if [ -z "$why" ]; then
    if [ "$MODE" = "--faire" ]; then
      if git -C "$main" worktree remove --force "$w" 2>/dev/null && [ ! -d "$w" ]; then
        echo "supprimée   $short (au repos depuis $age h)"; removed=$((removed+1))
      else echo "ÉCHEC       $short : suppression refusée (fichier ouvert ?)"; kept=$((kept+1)); fi
    else echo "à supprimer $short (au repos depuis $age h)"; todo=$((todo+1)); fi
  else
    kept=$((kept+1))
    if [ "$age" -ge "$TARGET_H" ] && [ -d "$w/target" ]; then
      if [ "$MODE" = "--faire" ]; then rm -rf "$w/target"; echo "gardée      $short : $why. Dossier target supprimé (au repos depuis $age h)"
      else echo "gardée      $short : $why. Son dossier target partirait (au repos depuis $age h)"; fi
    else echo "gardée      $short : $why"; fi
  fi
done < <(printf '%s\n\n' "$list" | awk '/^worktree /{w=substr($0,10)} /^HEAD /{h=$2} /^locked/{l=1} /^$/{if(w!=""){print h, l+0, w}; w=""; l=0}')

git -C "$main" worktree prune
if [ "$named" != $'\n' ]; then echo "MÉNAGE: $removed copie(s) supprimée(s), $kept gardée(s)"; [ "$kept" = 0 ]; exit; fi

# Ce qui se refabrique, dans les dossiers des lots. `quiet` : rien d'écrit là depuis tant d'heures.
quiet() { [ -z "$(find "$1" -type f -newermt "-$2 hours" -print -quit 2>/dev/null)" ]; }
builds=0; caches=0; megas=0
drop() { # $1 : ce que c'est ; le reste : les chemins, tous sous out/essaim
  local what="$1" p size; shift
  for p in "$@"; do case "$p" in "$lots"/?*) ;; *) echo "ÉCHEC       $p : hors de out/essaim"; return 1;; esac; done
  size="$(du -scm -- "$@" 2>/dev/null | tail -n 1 | cut -f1)"; megas=$((megas + ${size:-0}))
  if [ "$MODE" = "--faire" ]; then rm -rf -- "$@" && echo "supprimé    $what (${size:-?} Mo)" || echo "ÉCHEC       $what : fichier ouvert ?"
  else echo "partirait   $what (${size:-?} Mo)"; fi
}
if lots="$(cd "$main/out/essaim" 2>/dev/null && pwd -P)"; then
  while IFS= read -r mark; do
    d="${mark%/*}"; [ -e "$d/.garder" ] && continue
    hours="$CACHE_H"; mark_of "${d%/*}" && case "$settled" in *$'\n'"$_mark"$'\n'*) hours="$BUILD_H";; esac
    quiet "$d" "$hours" || continue
    builds=$((builds+1)); drop "compilation ${d#"$lots"/}" "$d"
  done < <(find "$lots" -name .git -prune -o -name .godot -prune -o -name .rustc_info.json -print 2>/dev/null)
  while IFS= read -r d; do
    [ -e "$d/.garder" ] && continue
    found=()
    for p in "$d"/cache "$d"/shader_cache "$d"/vulkan "$d"/audio_cache* "$d"/landscape_*.bin; do [ -e "$p" ] && found+=("$p"); done
    [ "${#found[@]}" -gt 0 ] && quiet "$d" "$CACHE_H" || continue
    caches=$((caches+1)); drop "caches de jeu ${d#"$lots"/}" "${found[@]}"
  done < <(find "$lots" -name target -prune -o -type d -path '*/app_userdata/PROPAGULE' -print -prune 2>/dev/null)
fi
echo "MÉNAGE: $builds dossier(s) de compilation et $caches cache(s) de jeu au repos, $megas Mo $([ "$MODE" = "--faire" ] && echo rendus || echo "à rendre (--faire)")"
free="$(df -BG "$main" 2>/dev/null | awk 'NR==2{print $4}' | tr -dc 0-9)"
if [ "$MODE" = "--faire" ]; then echo "MÉNAGE: $removed copie(s) supprimée(s), $kept gardée(s), ${free:-?} Go libres sur le disque du projet"
else echo "MÉNAGE: $todo copie(s) à supprimer (bash scripts/menage.sh --faire), $kept gardée(s), ${free:-?} Go libres sur le disque du projet"; fi
