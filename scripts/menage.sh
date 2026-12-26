#!/usr/bin/env bash
# Ménage des copies de travail : supprime celles dont le lot est fini, et dit pourquoi les autres restent.
# Usage : bash scripts/menage.sh            liste, ne supprime rien
#         bash scripts/menage.sh --faire    supprime les copies finies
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
# Jamais touchés : l'arbre principal, out/jouable, out/ronde, out/verif, .claude/worktrees.
set -u
MODE="${1:-}"
AGE_H="${MENAGE_AGE_H:-6}"
TARGET_H="${MENAGE_TARGET_H:-48}"

list="$(git worktree list --porcelain)"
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
if ! mkdir "$lock" 2>/dev/null; then
  if [ $(( now - $(stat -c %Y "$lock") )) -gt 3600 ]; then rmdir "$lock" 2>/dev/null; fi
  mkdir "$lock" 2>/dev/null || { echo "MÉNAGE: un autre ménage tourne déjà"; exit 0; }
fi
objs="$studio/menage.objets.$$"
trap 'rm -f "$objs"; rmdir "$lock" 2>/dev/null' EXIT
git -C "$main" rev-list --objects "$W" | cut -d' ' -f1 | sort > "$objs"

removed=0; kept=0; todo=0
while read -r h locked w; do
  [ -z "$w" ] && continue
  [ "$w" = "$main" ] && continue
  case "$w" in */out/jouable|*/out/jouable/*|*/out/ronde|*/out/ronde/*|*/out/verif|*/out/verif/*|*/.claude/worktrees/*) continue;; esac
  short="${w#"$main"/}"
  if [ ! -d "$w" ]; then echo "disparue    $short (git worktree prune la retire)"; continue; fi
  if [ "$locked" = 1 ]; then echo "gardée      $short : verrouillée"; kept=$((kept+1)); continue; fi

  why=""
  git -C "$main" merge-base --is-ancestor "$h" "$W" 2>/dev/null || why="son commit n'est pas dans $W"
  adm="$(git -C "$w" rev-parse --absolute-git-dir 2>/dev/null)"
  newest="$(stat -c %Y "$adm/HEAD" 2>/dev/null || echo 0)"
  out=0; names=""
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    [ -f "$w/$f" ] || continue
    m="$(stat -c %Y "$w/$f" 2>/dev/null || echo 0)"; [ "$m" -gt "$newest" ] && newest="$m"
    case "$f" in *.uid|*.import) continue;; esac
    b="$(git -C "$w" hash-object -- "$f" 2>/dev/null)"
    if ! grep -q -x -F "$b" "$objs"; then out=$((out+1)); [ "$out" -le 3 ] && names="$names $f"; fi
  done < <(git -C "$w" status --porcelain -uall | cut -c4- | sed 's/.* -> //; s/^"//; s/"$//')
  age=$(( (now - newest) / 3600 ))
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
free="$(df -BG "$main" 2>/dev/null | awk 'NR==2{print $4}' | tr -dc 0-9)"
if [ "$MODE" = "--faire" ]; then echo "MÉNAGE: $removed copie(s) supprimée(s), $kept gardée(s), ${free:-?} Go libres sur le disque du projet"
else echo "MÉNAGE: $todo copie(s) à supprimer (bash scripts/menage.sh --faire), $kept gardée(s), ${free:-?} Go libres sur le disque du projet"; fi
