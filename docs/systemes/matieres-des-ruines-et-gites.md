# Matières des ruines et des gîtes

Béton, brique, mortier, tôle et fer rouillés du paysage. Décor seulement : aucune règle n'en lit rien. La forme des pièces est ailleurs (`remains.gd`, `shelter.gd`).

## Ce qu'il fait

| Matière | Shader | Appel | Porte sur |
|---|---|---|---|
| Béton vieilli, brique érodée, mortier | `landscape/shaders/ruin.gdshader` | `remains.material(5, …)` | dalles, murs, socles, gravats, débris semés |
| Tôle et fer rouillés | `landscape/shaders/rust.gdshader` | `remains.metal(tiles, moss, wear)` | conduites (`_pipes`), voies et ferrailles de mine (`_mine`), gîtes `adit`, `wreck`, `tank`, `ruin` (`Kit.iron`) |
| Terre sous une souche | `landscape/shaders/den_earth.gdshader` | `Kit.wall(Matter.DenEarthShader)` | gîte `roots` (Rues Basses) |
| Roche, terre, écorce | `landscape/shaders/solid.gdshader` | `remains.material(couche, …)` | tout le reste |

**Béton.** Peau de coffrage sur les faces planes et d'équerre (planches décalées, joints, trous de tige) ; cailloux à nu sur les cassures ; coulures d'algues sous les arêtes ; lichens en rosettes là où le ciel donne ; mousse en coussins qui ont une épaisseur ; pied sombre, humide et verdi. L'acier a disparu à la date du jeu : seules ses traces restent (`imprint`).

**Rouille.** Restes de peinture ou de calamine au bord écaillé, croûte brune à ocre, piqûres, métal nu sur les parties frottées, coulures sur les faces debout.

**Bruit.** Les motifs ne sont pas des images : ils se calculent à partir d'un volume de tirages de 32 cases de côté (`_roll()`, uniforme `dice`), fabriqué une fois au chargement. Les premiers essais tiraient chaque case dans le shader et coûtaient cinq à six fois plus.

**Bruits de la terre du gîte.** `landscape/shaders/den_noise.gdshaderinc`, inclus par le seul `den_earth.gdshader` : bruit, cellules et relief calculés en volume, à la position du monde, donc sans étirement ni raccord sur les parois. Il lit le même volume `dice`, que `shelter.gd` lui donne. Limite : le bruit se répète toutes les 32 cases.

**Terre du gîte.** Horizons du gravier clair à l'humus noir, cailloux pris à demi, suintements luisants, mousse près de l'entrée. Sous la souche : une motte, treize racines contre le plafond et 46 touffes de radicelles (`_root_plate`) ; ce décor ne compte ni dans les collisions ni dans la forme de l'abri. La peau du dedans suit des normales adoucies (`shell`, `calm`).

## Réglages

- Béton : `moss`, `stains` (coulures), `bury` (terre remontée), `relief`, `facets` (arêtes vives des cassures, 0 sur le socle), `variant` (0 béton, 1 brique, 2 mortier), `imprint` (1 et 3 barres, 2 profilé), `tint`, `glow` (lieu irradié).
- Rouille : `wear` de 0 (peinture presque entière) à 1 (rouille et métal nu), `tint`, `moss`, `bury`.
- Tout ce qui passe par `_ground.bind()` (pluie, neige, givre, teintes du lieu) vaut aussi pour ces deux matières.

## Voir et mesurer

- Image : `bash scripts/vue.sh ruine <sortie.png> --site=low_streets` (autres lieux à ruines : `iridescent_slick`, `silent_ring`).
- Avant et après : `bash scripts/planche-textures.sh <dossier> --seul=low_streets --vues=ruine --avant=<dossier>`.
- Coût : `bash scripts/paire-shader.sh`. Béton contre l'ancien `solid.gdshader`, « élevé », vue `ruine` de `low_streets`, 23/12/2026 : **+0,23 ms** (de +0,16 à +0,30). Terre du gîte contre `solid.gdshader` (réglages par défaut), vue `gite` : −0,64 ms (de −0,66 à −0,61). Rouille contre `solid.gdshader` (réglages par défaut), dans la citerne de `iridescent_slick` : −0,34 ms (de −0,39 à −0,30).

## Limites

- Les ruines ne sont pas dans le monde ouvert ; les gîtes y sont (`godot/world/open_den.gd`). Les outils ci-dessus montrent la rive : ils ne prouvent plus un lot (décision 291).
- Les bords cassés n'ont pas d'épaisseur et font papier déchiré : c'est la forme de la pièce, pas la matière. À reprendre dans `remains.gd`.
- Coulures noires un peu trop droites ; disques de rouille trop nets aux coins.
- Terre : un pli et des éclats de pierre à gauche de l'entrée, radicelles en « araignées », floue de très près. Paroi intérieure déplacée de quelques centimètres et base de la souche remontée à 1,78 m : collisions et caméra pas essayées en jeu dans ce gîte.
- **Non fini : glace (`meltwater_pool`) et sel (`white_lagoon`).** Essais refusés par le `juge` (4,5 et 4 sur 10), gardés dans `out/essaim/dir-technique/gites/a-reprendre/`. Glace : ciel peint, bulles en confettis, sédiment en pavés. Sel : taches de couleur sans relief, bande étirée à l'arche ; les lits du bas sont à reprendre. Ces deux gîtes gardent leur ancienne matière.
- Bords des tôles percées de l'épave en marches d'escalier : c'est le maillage de la coque.
