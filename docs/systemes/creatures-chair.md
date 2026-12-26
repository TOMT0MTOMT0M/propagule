# La chair : masses, peau en marche, pieds et têtes

État au 25/12/2026 : lots C1 à C3 de la spec [023](../specs/023-corps-credibles-et-catalogue.md). Jugé au banc, en profil noir et en gris (hors Godot) ; **ni jugé en jeu, ni avec la peau**. Entrée : [creatures.md](creatures.md).

## Ce que ça fait

La recette donne des os et des rayons. Ce module en tire un corps d'animal plutôt que des tubes emboîtés. Aucun gène, aucun format n'a changé : tout se déduit des proportions et du poids, en fonctions continues.

| Fichier (`crates/creature_mesh/src/`) | Rôle |
|---|---|
| `masses.rs` | section du tronc (`Zones`), repères et masses d'un membre d'appui (`Limb`) |
| `anatomy.rs` | rôle de chaque os, forme de base, queue, tête, doigts ; appelle `masses.rs` |
| `field.rs` | le champ : formes, sections, muscles, raccords |
| `feet.rs` | les quatre pieds (`Kind`) |
| `heads.rs` | les cinq têtes (`HeadKind`), en parts de la longueur de la tête |
| `horn.rs` | griffes, ongles, sabots et dents : des coques cousues après la peau |
| `skin.rs` | quel os entraîne quelle peau |
| `mammals.rs` | quatre corps de banc, `runner`, `heavy`, `stalker`, `digger`, et un buste ; ils n'entrent pas dans le jeu |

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

## La peau en marche

- **Glissement.** Une cuisse ou un bras pris dans le flanc passe du tronc au membre sur toute sa largeur, du haut de l'articulation au milieu de l'os. Avant, l'os dominant changeait d'un coup et découpait un disque sur le flanc.
- **Chaque patte a sa chair.** `Shape::leg` numérote les membres. Chacun se raccorde au tronc pour son compte ; entre deux membres, un vide de deux pas de grille là où ils se toucheraient (`Field::apart`). Il n'entame jamais le tronc, et deux jumelles ne se séparent qu'au-dessous de leurs hanches : la croupe reste d'une pièce. Sous le genou, un sommet ne suit qu'une patte. Avant, deux pieds voisins au repos se soudaient et la marche tirait une lanière.
- **Jamais une patte tranchée.** Quand les os de deux pattes se traversent au repos, le vide en couperait une : cette paire garde l'ancien raccord (`Field::crossings`), donc sa lanière. Si le maillage sort quand même en morceaux, tout le corps garde l'ancien raccord. Il reste ainsi un pont sur 12 des 72 corps tirés du test (27 avaient des poids partagés avant). Le remède est dans le tirage (`fauna.rs`) : écarter les pattes. `tests/legs.rs` garde ces chiffres.
- **Une colonne ne s'accroupit pas** (`columnar`, dans `rig/trunk.rs`). Tous les autres corps marchent à 0,85 de leur hauteur de hanche.

## Les pieds

`Foot` et le poids choisissent ; la pose au sol n'a pas changé.

| Pied | Quand | Ce qu'on voit |
|---|---|---|
| Plante | `Plantigrade` | talon posé, cinq doigts |
| Doigts | `Digitigrade` | paume et coussinets, métapode redressé |
| Sabot | `Unguligrade` | boulet, paturon, sabot fendu ; unique si `Claws.count` vaut 1 ; ergots à partir de 3 |
| Colonne | au-delà de 400 kg environ, sauf sabot | fût évasé, ongles plats, présents même sans le gène |

Sans le gène `Claws`, pas de griffes. Le gène est porté par chaque segment : l'avant peut différer de l'arrière. La corne est faite de coques fermées, base enfouie, poids entier sur l'os porteur : la grille est trop grosse pour une griffe. **Le maillage a donc plusieurs morceaux** ; `CreatureMesh.horn` dit lesquels de ses sommets sont de la corne.

## Les têtes

Le régime choisit (`Recipe::diet`) : brouteur ou omnivore. Sans régime, la tête d'avant. Les formes carnivore, rongeur et insectivore existent mais aucun régime ne les demande : seul le banc les montre (`build_with_head`). Une tête n'est posée que sur un os effilé, à peu près couché et sans enfant : pédoncule, étoile, mât et bouclier ne changent pas. `tests/heads.rs` le garde, et vérifie que tout crâne du tirage (espèces du monde et chasseurs) porte sa tête. Les quatre corps du joueur n'ont pas de museau, donc pas encore ces têtes. `Head::crown` donne la place des oreilles et des cornes (lot C4).

La forme de la tête dépend du régime et de la place de l'œil. Le pont garde donc un corps par tête portée (`creature_mesh::face`) ; les corps du joueur n'ont pas de museau, et changer leur visage ne refait toujours que les pièces.

## Voir et mesurer

`cargo run --release -p creature_mesh --example flesh_bench -- <dossier> [runner heavy stalker digger fan_wing slab stilts beads]` écrit chaque corps en OBJ, au repos et en six instants d'un pas tranquille (Froude 0,12), et ses os en JSON. `<dossier> tetes` écrit les cinq têtes ; `<dossier> galop <monde>...` les bipèdes de ces mondes à leur pointe.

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

- Têtes : la nuque est ronde et domine encore un peu le crâne ; l'insectivore n'a pas de fente de bouche, son museau est trop fin pour la grille ; les yeux du brouteur sont petits.
- Le bord haut des ongles du lourd est dentelé.
- Le coureur s'accroupit de 12 à 15 % en marche et garde un pli en haut de la cuisse. Le corriger demande de changer ensemble `godot/locomotion/rig.gd` et `rig/gait.rs`.
- Deux pieds qui se recouvrent au repos ont une face plate l'un contre l'autre.
- L'os du bassin et celui de l'omoplate partent du centre de la colonne : c'est la chair, pas l'os, qui monte jusqu'au garrot et recule jusqu'à la fesse.
- Les corps de la faune gardent leurs os d'avant : perles, coudes vers l'avant, moignon de hanche.

## Références

Proportions lues sur image, rien n'est copié. Coureur : [gazelle de montagne](https://commons.wikimedia.org/wiki/File:Mountain_gazelle_(gazella_gazella).jpg). Lourd : [squelette de rhinocéros, 1804](https://commons.wikimedia.org/wiki/File:Annales_du_Mus%C3%A9um_d%27histoire_naturelle_(1804)_(18223140289).jpg).

Pieds : [sabot fendu](https://en.wikipedia.org/wiki/Cloven_hoof), [patte](https://en.wikipedia.org/wiki/Paw), [plantigrade](https://en.wikipedia.org/wiki/Plantigrade). Têtes : [marmotte](https://en.wikipedia.org/wiki/Groundhog), [musaraigne](https://en.wikipedia.org/wiki/Shrew), [ours brun](https://en.wikipedia.org/wiki/Brown_bear), biches et loups de profil sur Wikimedia Commons ; chiffres dans [anatomie-mammiferes.md](../references/anatomie-mammiferes.md), § 5.
