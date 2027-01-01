# La chair : masses, peau en marche, pieds et têtes

État au 27/12/2026 : lots C1 à C3 et D2 (têtes) de la spec [023](../specs/023-corps-credibles-et-catalogue.md). Jugé au banc, en profil noir et en gris (hors Godot) ; **ni jugé en jeu, ni avec la peau**. Entrée : [creatures.md](creatures.md).

## Ce que ça fait

La recette donne des os et des rayons. Ce module en tire un corps d'animal plutôt que des tubes emboîtés. Aucun gène, aucun format n'a changé : tout se déduit des proportions et du poids, en fonctions continues.

| Fichier (`crates/creature_mesh/src/`) | Rôle |
|---|---|
| `masses.rs` | section du tronc (`Zones`), repères et masses d'un membre d'appui (`Limb`) |
| `anatomy.rs` | rôle de chaque os, forme de base, queue, tête, doigts ; appelle `masses.rs` |
| `field.rs` | le champ : formes, sections, muscles, raccords |
| `feet.rs` | les quatre pieds (`Kind`) |
| `heads.rs` | les cinq familles de têtes (`HeadKind`), les avants particuliers (`Form`) et le choix (`Face::read`) ; `heads/measures.rs` : les mesures de chaque famille, en parts de la longueur de la tête |
| `horn.rs` | griffes, ongles et sabots : des coques cousues après la peau |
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
- **Chaque patte a sa chair.** `Shape::leg` numérote les membres. Chacun se raccorde au tronc pour son compte ; entre deux membres, un vide de deux pas de grille (un et demi si deux en trancheraient une patte fine) là où ils se toucheraient (`Field::apart`). Il n'entame jamais le tronc, et deux jumelles ne se séparent qu'au-dessous de leurs hanches : la croupe reste d'une pièce. Sous le genou, un sommet ne suit qu'une patte. Avant, deux pieds voisins au repos se soudaient et la marche tirait une lanière.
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

Cinq familles, nettement différentes de profil et de face : courte et large (`Short`, félin), longue et droite (`Long`, loup), en tube (`Tube`, fourmilier), haute et carrée (`Tall`, cheval), à bec (`Beak`). Trois becs : bas et plat, narine à mi-bec, chez l'oiseau coureur ou l'échassier ; haut et crochu chez le même oiseau carné ; court et tranchant chez la tortue (nuque au-dessus de 0,27 de la longueur). Quatre avants particuliers (`Form`) ont leurs propres mesures : la trompe (le crâne est sur l'os qui porte les yeux, les deux maillons suivants sont le museau), l'étoile (un disque charnu, huit rayons montrés au plus, six quand la recette en a dix, une bouche ronde), la pelle de la salamandre (bouche fermée, un sillon d'un bout à l'autre), la collerette (une tête devant elle).

`Face::read` choisit, dans cet ordre :

1. l'avant particulier, lu sur ce qui pousse au bout de l'axe ;
2. un os trapu ou des pattes d'oiseau : un bec ;
3. un sabot : une tête haute, quel que soit le museau tiré ;
4. un os effilé (bout sous 0,48 de la nuque, avant `Taper`) : un tube trois fois sur cinq, sinon un long museau ;
5. chez un carné, un bout étroit (sous 0,631 de la nuque, un peu plus sur une tête longue, avant `Snout`) : un long museau ; sinon une tête courte (`Short`, `Broad`) ;
6. chez un brouteur, une nuque mince (sous 0,192 de la longueur, avant `Wedge`) : une tête haute ; sinon une tête courte.

La recette n'écrit pas l'avant tiré : les points 4 à 6 le retrouvent aux proportions que `head_of` (`fauna/frame.rs`) lui donne. Les seuls hasards, le tube et la variation dans une famille (profil, mâchoire, épaisseur du museau ou longueur du bec), viennent de la place de l'œil et de la direction de la tête. La famille et la variation ne se lisent jamais en millimètres ; une seule mesure l'est, le plus petit œil (`SEEN_EYE`, 23 mm de rayon) : au-dessous, il ne se voit plus à quinze mètres. La famille peut changer d'une version du jeu à l'autre (décision 172). La chair change, et la fente de la bouche est écrite dans la recette : la menace monte de 3 %, la masse ne change pas (médianes de 4 800 espèces, 240 mondes). La bouchée d'une bête n'entre que dans sa menace.

Une tête courte de brouteur prend les mesures d'un rongeur ou d'un lapin (`GNAW` : crâne bombé, museau étroit, petit nez, œil de côté) ; celle d'un carné, celles d'un félin (`SHORT`). Les mesures de chaque famille sont dans `heads/measures.rs`, une table par famille, en parts de la longueur de la tête.

**Le type fait la silhouette.** Chaque famille a plusieurs types, pris sur de vrais animaux et tirés d'une pièce (`Face::mould`) : des réglages tirés un à un se moyennent, et toutes les bêtes ont la même tête.

| Famille | Types, le premier est la table de la famille |
|---|---|
| haute | cheval de trait, cheval arabe, bélier, élan, gazelle, bœuf |
| courte, carné | puma, ours, hyène, blaireau |
| courte, brouteur | lapin, castor, gerbille |
| longue | loup, lévrier, renard, varan |
| en tube | tamanoir, tatou, échidné |
| à bec | émeu, marabout, oie ; carné : aigle, vautour, oiseau-terreur |

Les types s'écartent par les grandes masses, pas par le détail : `reach` allonge la tête (de 1 à 1,6 longueur de son os), `bulk` la grossit ou l'affine par rapport à la nuque (de 0,7 à 1,95), puis viennent la hauteur du crâne, le chanfrein et la mâchoire. Une tête plus fine que sa nuque garde un crâne qui la surplombe (`Head::lift`). Écart de contour moyen entre deux têtes, sur 200 graines par famille, en millièmes de l'os de la tête : de 79 à 87 dans une famille (de 20 à 40 avant les types), de 87 à 118 entre deux familles. `every_skull_shows_its_marks` affiche ces chiffres.

**Un contour simple** : entre l'œil et le bout du museau, le dessus et le dessous ne changent pas de sens plus de deux fois, et aucun creux ne dépasse 8 % de la hauteur de la tête. `every_type_keeps_a_clean_profile` le mesure sur les 26 types et leurs variations extrêmes, le corpus sur le maillage du jeu. Quand un type ne tient pas, on corrige le type, jamais le seuil. `smooth` remonte d'avance la racine du museau ou du bec sous la corde tendue du crâne au bout (`DISH`). Une bosse sous la mâchoire vient presque toujours de pièces fondues au même endroit : chaque raccord ajoute de l'épaisseur.

**Le bout du museau dit ce que la bête mange** (`Tip`) : truffe étroite du chasseur, lèvres larges et carrées du brouteur d'herbe (cheval, bélier, bœuf), lèvre pointue du mangeur de feuilles (élan, gazelle), bout plat du fouisseur (blaireau). Le varan finit en coin, sans truffe.

**Trois nez mous** (`Proboscis`), une fois la trompe tirée par la recette : longue et ridée un quart du temps, soit une espèce sur vingt-cinq environ ; court et charnu, comme un tapir ; en cloche, comme une saïga. Chez les deux courts, la chair s'arrête avant le bout des os.

Ajouter un type : une ligne dans `TALLS`, `SHORTS`, `GNAWS`, `LONGS`, `TUBES`, `BEAKS` ou `RAPTORS` ; cela redistribue les types de la famille. `MOULDS`, le tirage, a été choisi pour que S01, S04, S08, S12, S41 et S42 (monde 1) aient chacune le leur et que S42 garde sa tête. `CLEAR` tient le sommet d'un crâne plat au-dessus de la nuque.

**Le bout du museau** (spec 047, règles 13 et 14). La chair d'une tête va jusqu'à 1,6 fois son os. `Skeleton::muzzle` la lit une fois, sur les formes de la tête, sans construire de peau : le point où finirait l'os pour que son bout rond touche l'avant du museau. `BodyPlan::muzzle` le garde, `CreatureBody.bones()` le donne à Godot (`muzzle`), `body_plan.gd` le range (`plan.muzzle` ; `plan.skull` dit si le corps porte un vrai crâne). Sans crâne, ou si la chair finit avec l'os, c'est le bout de l'os, au bit près. Une trompe rend la fin de son dernier maillon ; les rayons d'une étoile ne comptent pas. Le lisent : le contact (`open_bodies.gd`, et `carcass.rs` pour un mort), la nage (`buoyancy.gd`), le sens où s'ouvre la bouche (`opening` dans `rig/mouth.rs`, `_read_tip` dans `rig.gd`), le poil ras du nez (`fur.gd` ; le poil du cou, lui, se compte toujours sur l'os). La bouche se place sur la chair dès que le corps porte un crâne, même si sa chair finit avec l'os : deux têtes du même type mangent du même geste. **La portée des coups ne lit pas le museau ; celle des bouchées, si** : une morsure part de l'avant de la capsule de contact (`Body::shape` dans `herds/bodies.rs`, lu par `hunt.rs`), donc du bout du museau. Un mort se couche sur des points de sa peau (`Touch`, `rig/fallen.rs`) : son museau y est déjà. Preuves : `cargo test -p creature_mesh --test muzzle`, `grazes_like` et `without_a_skull` dans `rig/tests.rs`, `res://locomotion/muzzle_proof.gd` sans fenêtre.

**Six repères du crâne** (spec 045, règle 16) se lisent sur la peau de chaque tête ordinaire : l'arcade au-dessus de l'œil, la pommette jusqu'à l'articulation de la mâchoire, l'angle de la mâchoire en arrière de l'œil, le chanfrein en une seule courbe, la nuque au-dessus de l'attache du cou, puis l'ordre oreille, articulation, commissure. `Head::marks` les donne ; `every_skull_shows_its_marks` les mesure sur les triangles de 200 têtes par famille, avec l'écart de silhouette entre deux têtes d'une même famille : moins de 1 % des têtes peut manquer un repère, aucune de plus de 15 % de sa limite (un changement de sens de trop est admis dans ce 1 %, pas deux). La pommette ne sort de la tempe que chez les types qui mordent ou broient : la joue est plate chez les têtes hautes (chevaux, bélier, élan, gazelle, bœuf), le fourmilier, le tatou, l'échidné, le varan et les oiseaux n'en ont aucune. L'essai refuse aussi une joue en pointe (une épine derrière l'œil), et une tête dont la peau dépasse trop son os. Un chanfrein bombé (`hump`) monte d'un cinquième de la longueur du museau au plus (`MOST_BOW`) : au-delà, sur une tête courte et large, la peau fait une marche. `Face::turn` (cinq nombres tirés de la recette) nuance le type (chanfrein, mâchoire, museau, hauteur du crâne, chute du nez) sans déplacer un repère le long de la tête.

**L'œil** affiché est à la place de la famille, nuancée de 5 % de la longueur au plus par la place écrite. Sa taille suit la masse (globe de 14,7·M^0,16 mm), nuancée par la famille, entre un plancher (`least_eye`, de 0,03 à 0,07 de l'os de la tête) et 0,095, et jamais sous 46 mm de diamètre (`SEEN_EYE` : trois points à quinze mètres, en 1080 lignes). Une petite tête passe avant ce plancher : le globe ne dépasse pas 0,40 du rayon du crâne (`MOST_EYE`). Le regard ne monte pas à moins de 49° de la verticale (`HIGHEST_EYE`), sinon l'œil perce le profil. L'orbite (`Spec::socket`) est peu profonde, de 0,3 à 0,6 rayon d'œil selon la famille ; elle s'ouvre vers l'avant et le bas par un larmier, l'arcade la ferme en haut et la joue la remplit derrière. Les sens lisent toujours la place et la taille écrites dans la recette.

**La bouche** est droite, sauf celle de la roussette, qui remonte vers la commissure (`Dressed::smile` ; la peau, la mâchoire qui s'ouvre et le poil du menton suivent la même courbe, `slit_height` du shader) : la lèvre du haut déborde de celle du bas, et la peau peint l'ombre sous elle. Un bourrelet plus mince fait la lèvre du bas sur le devant, le menton sort un peu dessous. La fente est un trait de la peau, long comme la pièce `Mouth` de la recette et arrêté à la commissure ; sous un type de tête écrit, elle en couvre la part que la bouche a de son plafond (`HeadType::gape_pm`) ; la faune tire cette longueur sur l'os du crâne (`Front::gape`), pour qu'elle l'atteigne. La bouche s'ouvre jusque sous l'œil chez un chasseur, à mi-chemin du museau et de l'œil ou plus chez un brouteur. La commissure n'a pas de creux à elle : il laissait une boule sur la joue. Une fente creusée dans le champ a été essayée quatre fois et retirée : à cette maille elle bâille, se déchire et coûte 500 à 700 triangles. Sous une trompe, la bouche est courte et reste à sa base, sous le crâne : la peau peindrait sinon sa ligne en travers de la trompe. Un bec se ferme par le pli de ses deux mandibules, posées sur la face sans s'y fondre, narine en fente sur le bec. Les autres narines ont un bord, un bourrelet que le trou perce (`nostril_rim`).

**Une forme fine coûte cher** : `refine::subdivide` coupe toute arête trop longue pour le rayon de la forme la plus proche. Un relief discret est donc une forme large et bien enfouie, pas un fil. Un creux compte son raccord : `sunk` donne l'enfoncement pour une profondeur voulue.

Voir les têtes : `cargo run --release -p creature_mesh --example heads_board -- <dossier> <dossier de recettes> [numéros]`, ou `types` à la place du dossier de recettes pour les 26 types nus, écrit profil, trois-quarts et face en PPM, et les triangles de la tête et du corps à chaque niveau de détail.

Une narine n'est jamais plus petite que ce que la grille montre. Toutes les têtes vont au moins jusqu'au bout de l'os : la mâchoire du squelette affiché reste dans la chair.

Pas de tête, l'avant garde sa forme : sans régime écrit, ou sur un corps du joueur sans type de tête écrit, des pédoncules, un mât, un dôme, un arthropode. **Sans type écrit, un corps du joueur n'a jamais de tête, quel que soit son régime** ; l'Éventail en écrit un (voir « La tête de l'Éventail ») : le chapelet porte un croissant, qui ressemble aux joues d'une salamandre ; il en diffère par un os qui s'évase et des cornes longues, et `crown_of` exige l'inverse. `tests/heads.rs` le garde sur les quatre plans, composés à leurs proportions extrêmes avec chaque régime. `Head::crown` donne la place des oreilles et des cornes (lot C4).

La forme de la tête dépend de la recette par `Face` seulement. Le pont garde donc un corps par tête portée (`creature_mesh::face`) ; les corps du joueur sans type de tête n'ont pas de museau, et changer leur visage ne refait toujours que les pièces.

`flesh_bench <dossier> gueules <monde ou dossier de recettes> [numéros]` écrit les bustes, `compte` donne le nombre de bêtes par famille, `os` l'axe et les pièces de chaque bête.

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

## La tête de l'Éventail (01/01/2027)

Specs [047](../specs/047-un-crane-pour-les-corps-de-depart.md) (le crâne) et [052](../specs/052-la-tete-dans-la-trame.md) (le choix).

- **Ce que ça fait** : l'Éventail naît avec un vrai crâne, celui d'une roussette : deux yeux dans leurs orbites, des paupières fines, une fente qui remonte vers la commissure. Le joueur peut en prendre un autre parmi seize dans La Trame ([l'onglet](la-trame.md)). Le type est écrit dans la recette (format 4). Les trois autres corps de départ n'ont pas encore de crâne.
- **La fente courbe** (`Dressed::smile`, `[creux, part ouverte]`) est lue au même endroit par la peau, la mâchoire, le poil du menton (`down_body.gdshaderinc`, entier ou entamé) et la commissure des plaies (`eater_mouth`, `rig/flesh_table.rs`).
- **Réglages** :

| Réglage | Où | Effet |
|---|---|---|
| `SMILE` | `creature_mesh/src/heads.rs` | creux de la fente, en parts de la tête |
| `CHEEK_EYE` | `creature_mesh/src/heads.rs` | jusqu'à quel œil la joue suit (135 %) |
| `HeadType::gape_pm` | `creature_core/src/head.rs` | la plus grande bouche de chaque type |
| `ORBIT_ROOM_PC` | `creature_core/src/trame.rs` | place laissée autour de l'orbite par la seconde paire |
| `HEADS` | `godot/editor/trame_rules.gd` | les têtes proposées, par régime : copie de la table Rust |

- **Limites** : crânes proches (bélier et bœuf, loup et blaireau, loup et gazelle, lièvre et bélier) ; tête de varan ronde et courte ; ni oreilles ni cornes à choisir ; pendant la construction, le muscle de la bouche suit encore une fente droite.
- **Pas essayé** : rien de compilé ni de lancé depuis la réunion avec les plaies (`b40586ca`) : ni les tests de `creature_mesh`, ni le jeu. Jamais vus : une carcasse à tête d'Éventail mordue près de la bouche ; la gueule grande ouverte de profil avec le poil ; les 17 têtes avec l'œil à 130 %.

## Limites

- Têtes : le museau en tube est souvent trop fin pour que la grille montre la fente de la bouche ; les avants à tourelle, en dôme ou à pédoncules gardent l'ancienne tête ; pas d'oreilles, ce qui laisse les têtes nues de face.
- Salamandre géante : la tête est deux fois plus large que haute, mais le tronc derrière elle reste rond et dépasse de face ; le bout du sillon de la bouche reste marqué au lieu de s'effacer tout à fait.
- Bec : il est de la chair, pas de la corne, et porte la robe de la bête. Une gaine cousue par `anatomy::horns` a été essayée le 31/12 : `CreatureMesh.horn` n'arrive pas jusqu'à Godot, donc elle portait la même robe, en perdant la narine en fente. Il faut d'abord une matière de corne dans la peau.
- Vu en jeu le 01/01/2027 (« élevé », neuf bêtes) : la silhouette se lit avec la robe, mais elle couvre presque tout le petit relief, et la narine en fente des becs ne se voit plus. Le trait peint de la bouche barre encore la trompe et le crochet des becs.
- Deux familles ne s'écartent pas toujours de 120 millièmes, l'écart demandé : plus une famille est variée, plus elle déborde sur sa voisine.
- Une tête grossie coûte ses triangles : jusqu'au double à chaque niveau de détail pour un varan ou un bœuf, le corps entier restant entre -9 et +3 %.
- Trompe : la bouche est sous le crâne, et le repas l'amène à la nourriture (`rig.mouth_rest`) : la trompe, plus longue, peut alors entrer dans le sol, ce qui n'a pas été essayé en jeu.
- Bout du museau (01/01), sans preuve : la salamandre géante ; des têtes dont les variations (`turn`) se mélangent autrement ; et Rust contre `rig.gd` sur une bête à crâne qui broute, leur accord n'étant essayé que sur d'autres corps. Vu en monde ouvert (01/01, commit `65c3b1b7`, même code que `fe82f8e2`) sur une seule charge de S15 : au contact, le nez entre de 2,9 cm dans le joueur, contre 7,2 avant, et il en est sorti un quart de seconde après. S49, dont l'avant change le plus (+23 cm), vue de profil au repos : rien n'y change, comme voulu. Pas vus en images : la nage et le broutage.
- Tête et arrondi : le format écrit des millimètres entiers. Refaite plus petite (`CreatureBody.resized`, le monde de debug seulement), une tête de moins de 5 cm de nuque peut passer un seuil et changer de famille : 1 à 3 sur cent. Aucun petit du jeu ne passe par là. Un avant court et un museau donnent parfois le même os au millimètre près, et rien d'autre dans la recette ne les distingue : le doute va à la tête courte, et un museau de carné sur quatre en prend une (mesuré le 27/12 sur 1 426 museaux). Remède prévu au lot 2 : un bout de `Snout` plus fin dans `frame.rs`. À la moitié d'une bête déjà minuscule, le plancher de 3 mm du format écrase le museau et l'ancienne tête revient.
- Le bord haut des ongles du lourd est dentelé.
- Le coureur s'accroupit de 12 à 15 % en marche et garde un pli en haut de la cuisse. Le corriger demande de changer ensemble `godot/locomotion/rig.gd` et `rig/gait.rs`.
- Deux pieds qui se recouvrent au repos ont une face plate l'un contre l'autre.
- L'os du bassin et celui de l'omoplate partent du centre de la colonne : c'est la chair, pas l'os, qui monte jusqu'au garrot et recule jusqu'à la fesse.
- Les corps de la faune gardent leurs os d'avant : perles, coudes vers l'avant, moignon de hanche.

## Références

Proportions lues sur image, rien n'est copié. Coureur : [gazelle de montagne](https://commons.wikimedia.org/wiki/File:Mountain_gazelle_(gazella_gazella).jpg). Lourd : [squelette de rhinocéros, 1804](https://commons.wikimedia.org/wiki/File:Annales_du_Mus%C3%A9um_d%27histoire_naturelle_(1804)_(18223140289).jpg).

Pieds : [sabot fendu](https://en.wikipedia.org/wiki/Cloven_hoof), [patte](https://en.wikipedia.org/wiki/Paw), [plantigrade](https://en.wikipedia.org/wiki/Plantigrade). Têtes : [marmotte](https://en.wikipedia.org/wiki/Groundhog), [musaraigne](https://en.wikipedia.org/wiki/Shrew), [ours brun](https://en.wikipedia.org/wiki/Brown_bear), biches et loups de profil sur Wikimedia Commons ; chiffres dans [anatomie-mammiferes.md](../references/anatomie-mammiferes.md), § 5.
