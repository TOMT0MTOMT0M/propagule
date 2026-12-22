# Preuve de peau des créatures : coût

**Date :** 22/12/2026. **État : performance à auditer.** Aucune mesure d'images par seconde : d'autres fenêtres Godot tournaient en même temps.

Voir : `bash godot/creature/tools/shoot.sh <0..2> <wide|close|macro> <sortie.png>`, ou ouvrir `godot/scenes/creature_proof.tscn` (flèches : créature, Tab : vue).

## Ce qui coûte, par conception

- **Shader de peau** : par pixel, 1 à 4 Voronoï 3D de 27 cellules et 3 à 6 bruits de gradient. Le grain fin est sauté quand il passe sous le pixel ; les autres couches sont toujours calculées. Premier gisement : couper les couches selon la distance.
- **Maillage** : 144 000 à 158 000 triangles (corps cuit subdivisé une fois). Réglage de photo, pas de jeu : il faudra des LOD.
- **Duvet** : jusqu'à 18 000 brins de 10 triangles, une seule créature, un seul appel de dessin.
- **Studio** : 3 `AreaLight3D` dont 2 avec ombres, SSAO, SSIL, diffusion sous la surface en qualité haute, profondeur de champ, TAA et MSAA 4x. Réglages de studio, à ne pas reprendre tels quels en jeu.

## Cuisson hors ligne

`python godot/creature/tools/bake_skin.py` : 4 min 46 s pour les trois créatures (numpy, scipy, machine chargée), surtout 6 000 à 7 000 pas de réaction-diffusion sur 72 000 à 79 000 sommets. Trop lent pour l'éditeur : à porter en Rust ou sur GPU, sur une grille plus grossière. Fichiers `.skin` : environ 4 Mo chacun.
