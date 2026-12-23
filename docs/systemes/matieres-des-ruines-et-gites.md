# Matières des ruines et des gîtes

Béton, brique, mortier, tôle et fer rouillés du paysage. Décor seulement : aucune règle n'en lit rien. La forme des pièces est ailleurs (`remains.gd`, `shelter.gd`).

## Ce qu'il fait

| Matière | Shader | Appel | Porte sur |
|---|---|---|---|
| Béton vieilli, brique érodée, mortier | `landscape/shaders/ruin.gdshader` | `remains.material(5, …)` | dalles, murs, socles, gravats, débris semés |
| Tôle et fer rouillés | `landscape/shaders/rust.gdshader` | `remains.metal(tiles, moss, wear)` | conduites (`_pipes`), voies et ferrailles de mine (`_mine`) |
| Roche, terre, écorce | `landscape/shaders/solid.gdshader` | `remains.material(couche, …)` | tout le reste |

**Béton.** Peau de coffrage sur les faces planes et d'équerre (planches décalées, joints, trous de tige) ; cailloux à nu sur les cassures ; coulures d'algues sous les arêtes ; lichens en rosettes là où le ciel donne ; mousse en coussins qui ont une épaisseur ; pied sombre, humide et verdi. L'acier a disparu à la date du jeu : seules ses traces restent (`imprint`).

**Rouille.** Restes de peinture ou de calamine au bord écaillé, croûte brune à ocre, piqûres, métal nu sur les parties frottées, coulures sur les faces debout.

**Bruit.** Les motifs ne sont pas des images : ils se calculent à partir d'un volume de tirages de 32 cases de côté (`_roll()`, uniforme `dice`), fabriqué une fois au chargement. Les premiers essais tiraient chaque case dans le shader et coûtaient cinq à six fois plus.

## Réglages

- Béton : `moss`, `stains` (coulures), `bury` (terre remontée), `relief`, `facets` (arêtes vives des cassures, 0 sur le socle), `variant` (0 béton, 1 brique, 2 mortier), `imprint` (1 et 3 barres, 2 profilé), `tint`, `glow` (lieu irradié).
- Rouille : `wear` de 0 (peinture presque entière) à 1 (rouille et métal nu), `tint`, `moss`, `bury`.
- Tout ce qui passe par `_ground.bind()` (pluie, neige, givre, teintes du lieu) vaut aussi pour ces deux matières.

## Voir et mesurer

- Image : `bash scripts/vue.sh ruine <sortie.png> --site=low_streets` (autres lieux à ruines : `iridescent_slick`, `silent_ring`).
- Avant et après : `bash scripts/planche-textures.sh <dossier> --seul=low_streets --vues=ruine --avant=<dossier>`.
- Coût : `bash scripts/paire-shader.sh`. Béton contre l'ancien `solid.gdshader`, « élevé », vue `ruine` de `low_streets`, 23/12/2026 : **+0,23 ms** (de +0,16 à +0,30).

## Limites

- Les bords cassés n'ont pas d'épaisseur et font papier déchiré : c'est la forme de la pièce, pas la matière. À reprendre dans `remains.gd`.
- Coulures noires un peu trop droites ; disques de rouille trop nets aux coins.
- Coût de `rust.gdshader` jamais mesuré seul.
- Les gîtes de métal (`adit`, `wreck`, `tank`, `ruin` de `shelter.gd`) utilisent encore la terre teintée de la couche 5, donc le shader du béton : à passer à `metal()` avec le lot des gîtes.
