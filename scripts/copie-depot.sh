#!/usr/bin/env bash
# Copie locale du dépôt entier (toutes les branches) sur l'autre disque : un seul fichier, out/studio/depot/propagule.bundle.
# L'ancienne copie n'est remplacée qu'une fois la neuve relue. Rien ne sort de la machine ; ne remplace pas la poussée vers origin.
# À lancer par dir-technique après chaque ronde réussie, hors mesure. Relire : git clone out/studio/depot/propagule.bundle <dossier>
cd "$(dirname "$0")/.." || exit 1
D=out/studio/depot; N="$D/propagule.bundle"; mkdir -p "$D"; rm -f "$N.neuf"
nice -n 10 git bundle create -q "$N.neuf" --all || { echo "COPIE-DEPOT: FAIL (création)"; rm -f "$N.neuf"; exit 1; }
nice -n 10 git bundle verify -q "$N.neuf" >/dev/null 2>&1 || { echo "COPIE-DEPOT: FAIL (relecture)"; rm -f "$N.neuf"; exit 1; }
H=$(git rev-parse HEAD); git bundle list-heads "$N.neuf" | grep -q "^$H " || { echo "COPIE-DEPOT: FAIL (HEAD absent, un commit est entré entre-temps : relancer)"; rm -f "$N.neuf"; exit 1; }
mv -f "$N.neuf" "$N"
echo "COPIE-DEPOT: PASS ($N, $(du -m "$N" | cut -f1) Mo, $(git bundle list-heads "$N" | wc -l) têtes, HEAD ${H:0:8}, $(date '+%d/%m %H:%M'))"
