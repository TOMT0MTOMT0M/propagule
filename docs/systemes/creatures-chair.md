# La chair : masses, épaisseurs et section du tronc

État au 25/12/2026 : lot C1 de la spec [023](../specs/023-corps-credibles-et-catalogue.md). Jugé au banc, en profil noir et en gris (hors Godot) ; **ni jugé en jeu, ni avec la peau**. Entrée : [creatures.md](creatures.md).

## Ce que ça fait

La recette donne des os et des rayons. Ce module en tire un corps d'animal plutôt que des tubes emboîtés. Aucun gène, aucun format n'a changé : tout se déduit des proportions et du poids, en fonctions continues.

| Fichier (`crates/creature_mesh/src/`) | Rôle |
|---|---|
| `masses.rs` | section du tronc (`Zones`), repères et masses d'un membre d'appui (`Limb`) |
| `anatomy.rs` | rôle de chaque os, forme de base, queue, tête, doigts ; appelle `masses.rs` |
| `field.rs` | le champ : formes, sections, muscles, raccords |
| `mammals.rs` | deux corps de banc, `runner` et `heavy` ; ils n'entrent pas dans le jeu |

## Les règles

1. **Avant ou arrière.** Le sens de la cuisse le dit : le coude pointe en arrière, le genou en avant (`aft`, de 0 à 1). L'omoplate et le bassin penchent du même côté que lui.
2. **Patte sous le corps.** `upright`, de 0 à 1 : une patte écartée à l'horizontale perd ses masses peu à peu. La dalle et le chapelet n'en ont donc pas.
3. **Devant** : omoplate en lame qui épouse la cage, triceps jusqu'à la pointe du coude, poitrail bombé. **Derrière** : bassin oblique jusqu'à la pointe de la fesse, fessier, cuisse en nappe, pli du flanc, ischio-jambiers, tendon d'Achille, pointe du talon.
4. **Charnu en haut, sec en bas** : le ventre du muscle est au tiers supérieur de l'avant-bras et de la jambe ; ensuite, des tendons. Les rotules ne font plus qu'un relief de 4 %.
5. **Tronc** : coffre haut et étroit, flanc, bassin, selon la hauteur sur pattes (`lean`) et le poids (`heavy`, de 20 kg à plus d'une tonne). La section garde son aire : le rayon de la recette reste le rayon moyen.
6. **Pas de perles** : entre deux vertèbres renflées, un fourreau garde les trois quarts de l'épaisseur. Un lobe soudé court et couché s'étale dans le flanc.
7. **Lourd** : doigts courts, ongles plats, talon qui ne dépasse pas.

## Quelle forme suit quel os

Une forme ne suit qu'un os. Le poitrail suit la colonne ; l'omoplate, le bassin et le fessier suivent l'os soudé ; le triceps, la cuisse, le pli du flanc et les ischio-jambiers suivent l'os du haut ; le tendon suit la jambe, la pointe du talon le canon. Essayé et rejeté : le pli du flanc porté par le bassin. Quand le genou monte, la peau fait une pointe.

## Voir et mesurer

`cargo run --release -p creature_mesh --example flesh_bench -- <dossier> [runner heavy fan_wing slab stilts beads]` écrit chaque corps en OBJ, au repos et en six instants d'un pas tranquille (Froude 0,12), et ses os en JSON.

Écarts aux références, en parts de la hauteur au garrot (au repos) :

| Corps | Mesure | Obtenu | Référence | Écart |
|---|---|---|---|---|
| `runner` | profondeur du coffre | 0.351 | 0.360 | -2 % |
| `runner` | ventre au sol | 0.623 | 0.640 | -3 % |
| `runner` | coude au sol | 0.618 | 0.640 | -3 % |
| `runner` | poitrail à fesse | 1.032 | 1.000 | +3 % |
| `runner` | tête | 0.277 | 0.270 | +2 % |
| `runner` | avant-bras | 0.078 | 0.080 | -3 % |
| `runner` | canon avant | 0.048 | 0.045 | +6 % |
| `runner` | talon au sol | 0.390 | 0.420 | -7 % |
| `runner` | poignet au sol | 0.339 | 0.360 | -6 % |
| `runner` | humérus (degrés) | 45.000 | 45.000 | -0 % |
| `runner` | tibia (degrés) | 46.637 | 45.000 | +4 % |
| `heavy` | profondeur du coffre | 0.587 | 0.600 | -2 % |
| `heavy` | ventre au sol | 0.406 | 0.400 | +2 % |
| `heavy` | coude au sol | 0.404 | 0.400 | +1 % |
| `heavy` | genou au sol | 0.408 | 0.410 | -0 % |
| `heavy` | talon au sol | 0.218 | 0.220 | -1 % |
| `heavy` | poitrail à fesse | 1.320 | 1.400 | -6 % |
| `heavy` | fémur (degrés) | 29.946 | 31.000 | -3 % |
| `heavy` | humérus (degrés) | 35.616 | 36.000 | -1 % |
| `heavy` | poignet au sol | 0.184 | 0.180 | +2 % |

Le coureur pèse 50 kg pour 0,82 m au garrot, le lourd 1 057 kg pour 1,27 m. Ces mesures viennent d'un script jetable du lot, pas d'un test ; le test `bench_bodies_keep_the_joints_read_on_the_references` garde les articulations, la masse et le nombre d'appuis.

## Limites

- Les pieds sont encore les mêmes pour tous (lot C2), les têtes aussi (lot C3). Un sabot n'est pas possible : la pose veut un dernier os presque à plat.
- L'os du bassin et celui de l'omoplate partent du centre de la colonne : c'est la chair, pas l'os, qui monte jusqu'au garrot et recule jusqu'à la fesse.
- En marche, un corps court sur pattes s'affaisse (`relieve`, dans `rig/trunk.rs`) : le lourd avance plus accroupi que son modèle.
- Les corps de la faune gardent leurs os d'avant : perles, coudes vers l'avant, moignon de hanche.

## Références

Proportions lues sur image, rien n'est copié. Coureur : [gazelle de montagne](https://commons.wikimedia.org/wiki/File:Mountain_gazelle_(gazella_gazella).jpg). Lourd : [squelette de rhinocéros, 1804](https://commons.wikimedia.org/wiki/File:Annales_du_Mus%C3%A9um_d%27histoire_naturelle_(1804)_(18223140289).jpg).
