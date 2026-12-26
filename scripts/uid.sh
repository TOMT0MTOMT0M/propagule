#!/usr/bin/env bash
# Écrit le `.uid` des scripts et shaders de godot/ qui n'en ont pas, sans relire le projet ni ouvrir de fenêtre (10 s).
# Usage : bash scripts/uid.sh [fichier…]   sans fichier : tous ceux que git suit. Dans l'arbre d'où il est lancé.
# Ne remplace jamais un `.uid` présent, ne commite rien : il liste ce qu'il a écrit, à commiter avec la source.
set -u
cd "$(dirname "$0")/.." || exit 2
[ $# -gt 0 ] || mapfile -t all < <(git ls-files 'godot/*.gd' 'godot/*.gdshader' 'godot/*.gdshaderinc')
[ $# -gt 0 ] && all=("$@")
need=()
for f in "${all[@]}"; do
  case "$f" in *.gd | *.gdshader | *.gdshaderinc) ;; *) echo "UID: FAIL ni script ni shader : $f"; exit 2 ;; esac
  [ -e "$f" ] || { echo "UID: FAIL absent : $f"; exit 2; }
  [ -e "$f.uid" ] || need+=("$f")
done
[ ${#need[@]} -gt 0 ] || { echo "UID: PASS rien à écrire"; exit 0; }
mapfile -t ids < <(bash scripts/sonde/sonde.sh uid.gd -- ${#need[@]} 2>/dev/null | tr -d '\r' | sed -n 's/^UID \(uid:\/\/[a-z0-9]*\)$/\1/p')
[ ${#ids[@]} -eq ${#need[@]} ] || { echo "UID: FAIL ${#ids[@]} identifiants rendus pour ${#need[@]} fichiers (bash scripts/sonde/sonde.sh uid.gd -- 1)"; exit 1; }
for i in "${!need[@]}"; do
  if grep -rqF --include='*.uid' "${ids[$i]}" godot; then echo "UID: FAIL identifiant déjà pris, relancer"; exit 1; fi
  (set -o noclobber; printf '%s\n' "${ids[$i]}" > "${need[$i]}.uid") 2>/dev/null && echo "${need[$i]}.uid"
done
echo "UID: PASS ${#need[@]} fichier(s), à commiter avec leur source"
