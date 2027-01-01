#!/usr/bin/env bash
# Échoue si du GDScript qui tourne sur un fil contient un calcul dont un terme n'a pas de type connu : sous Godot 4.8, son
# premier passage sur plusieurs fils peut fermer le jeu net (docs/technique/gdscript-et-fils.md). Sans fenêtre.
#   bash scripts/verif-fils.sh                      tout le jeu, depuis la liste scripts/fils.txt
#   bash scripts/verif-fils.sh godot/x/y.gd         les défauts d'un seul script (mêmes fils, même durée)
#   bash scripts/verif-fils.sh --notes              en plus : appels non suivis, divisions entières
#   bash scripts/verif-fils.sh godot/x/y.gd --source <fichier>   le script tel qu'il est dans ce fichier (git show …)
#   bash scripts/verif-fils.sh --releve             n'échoue que si un script dépasse scripts/fils-releve.txt (verify-commit.sh)
#   bash scripts/verif-fils.sh --baisser            abaisse ce relevé à ce qui reste ; il ne remonte jamais
#   bash scripts/verif-fils.sh --essai              l'outil contre ses cas connus (scripts/sonde/fils-cas.gd)
# Rend « FILS: PASS (<n> scripts, <n> calculs) » ou « FILS: FAIL (<n> calculs sans type) » puis une ligne par défaut :
# chemin:ligne  terme  dans <expression>. « FILS: REFUSED », code 75, si Tom joue. Un lancement de fil neuf s'ajoute à scripts/fils.txt.
# Prend une place légère le temps de Godot. Comment il marche, et ce qu'il ne voit pas : en tête de scripts/verif-fils.py.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -W 2>/dev/null || pwd)"
exec python "$HERE/verif-fils.py" --bash "$(cygpath -m "$BASH" 2>/dev/null || echo "$BASH")" "$@"
