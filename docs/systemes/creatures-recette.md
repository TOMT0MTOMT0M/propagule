# La recette du corps (format 4)

État au 01/01/2027 : en jeu. Le format 4 écrit le type de tête ([ADR 0009](../adr/0009-tete-et-formes-de-pieces-dans-la-recette.md)) ; seul l'Éventail en a un. Entrée : [creatures.md](creatures.md).

## Ce que c'est

Une recette est un arbre de segments (tronc, cou, queue, membres), avec la chair de chacun (os, muscles, voiles, griffes, cuirasse, organes). Le format 3 ajoute :

- des **pièces de surface** posées sur la peau : bouche et yeux ;
- un **régime** : brouteur ou mêle-tout.

Tout est en entiers. On transporte la recette, jamais le maillage.

## Où est le code

| Fichier | Contenu |
|---|---|
| `crates/creature_core/src/recipe.rs` | `Recipe`, `Recipe::new`, `Recipe::with_parts`, `parts()`, `diet()`, `RecipeError`, bornes |
| `crates/creature_core/src/codec.rs` | `encode`, `decode`, `FORMAT_VERSION`, `MAX_ENCODED_BYTES`, `DecodeError` |
| `crates/creature_core/src/part.rs` | `Part`, `PartKind`, `Place`, `Diet`, `Spot::of`, `implied`, `worn` |
| `crates/creature_core/src/trame.rs` | `trame_lines`, `trame_spots`, `seat`, `LineKind::carries` |
| `crates/creature_mesh/src/trame.rs` | `TrameChoices` (`encode`, `decode`), `compose`, `skin_spots` |
| `crates/creature_mesh/src/supports.rs` | `Supports`, recherche des hanches, bras |
| `crates/godot_bridge/src/trame.rs` | classe `TrameSim` |

## Format binaire

En-tête `PPGL`, version, nombre de segments. Puis 37 octets par segment. Puis la fin, selon la version :

| | Fin | Par pièce |
|---|---|---|
| Format 3 : aucun type de tête | régime, nombre de pièces (2 octets) | 7 octets |
| Format 4 : un type de tête écrit | régime, type, nuance, nombre de pièces (4 octets) | 12 octets, dont 5 réservés, à zéro |

- Les formats 1 à 3 se lisent toujours. Une recette s'écrit en 3, ou en 4 si elle porte un type de tête. 2 570 octets au plus.
- Il n'existe qu'une écriture valide par recette : toute autre est refusée.
- `decode` accepte une entrée non fiable et ne panique pas.

## Pièces et places

Une place est `{segment, attach, angle}` : segment d'axe ; 0 à 255 le long du segment (255 = pointe du museau) ; angle en 256 pas (0 dessus, 64 flanc gauche, 128 dessous).

- Genres : `Mouth`, `Eye`. `Nostril` et `Ear` sont réservés : lus et écrits, sans effet.
- La bouche est unique, sur la ligne médiane. Une paire d'yeux s'écrit par son œil gauche.
- Sous un type de tête, aucun œil, sur le crâne ou ailleurs, ne dépasse `creature_core::head::most_eye_mm` (180 % du plus gros œil normal que ce crâne loge) : `Recipe::with_head` l'y ramène, et `decode` refuse donc une recette qui en écrit un plus gros.
- Une recette sans bouche ou sans yeux reçoit ceux de `implied` : la place d'avant le format 3.

## Les corps de départ (lot R4, non jugé)

Quatre plans dans `crates/creature_mesh/src/families.rs`, choisis par la cellule (`heir`). Les trois chasseurs fixes en reprennent trois. Seul l'Éventail a un crâne et un museau (spec 047) ; chacun écrit sa bouche et ses yeux dans la recette.

| Plan | Chasseur fixe | Avant | Yeux | Bouche |
|---|---|---|---|---|
| Éventail | Aplomb | un cou et un crâne de renard | 2, dans leurs orbites | au bout du museau, dessous |
| Dalle | Affût | étoile de 10 rayons | 5 sur le dos | au milieu des rayons |
| Échasses | Coureuse | mât au milieu du dos | 3 sur le mât | au bout du tronc, vers le sol |
| Chapelet | aucun | bouclier en croissant | 5 en arc | dessous |

Les avants sont partagés avec la faune tirée : `crates/creature_mesh/src/fronts.rs`. Le reste du corps n'a pas changé : masse et locomotion restent à moins de 4 % d'avant (mesure : `cargo run --release -p creature_mesh --example fauna -- familles <dossier>`).

La bouche porte moins loin devant l'épaule qu'avant (de 25 à 48 % de moins). Pour l'éventail et le chapelet elle est sous la tête : ils mangent sans la baisser.

## `compose` et les choix

`compose(cellule, choix)` : la charpente héritée de la cellule (`families::heir`), plus les choix du joueur. Fonction pure.

| Champ de `TrameChoices` | Valeurs |
|---|---|
| `diet` | aucun, brouteur, mêle-tout |
| `mouth` | place, ou « d'office » |
| `eyes` | place de la **seconde** paire, ou « d'office » |
| `mouth_size` | 60 à 160 % de l'hérité, et jamais plus que ce que la tête montre (`HeadType::gape_pm`, décision 330 ; 140 % pour l'Éventail) |
| `eyes_size` | 80 à 130 % de l'œil hérité, ramené au crâne choisi |
| `eye_pairs` | 1 ou 2 |
| `head` | type de tête (`HeadType`) du régime choisi, ou l'hérité |
| `shape` | squelette et chair, ci-dessous |
| `tail`, `carriage` | queue et port, ci-dessous |
| `supports` | deux ou quatre pattes, ci-dessous |

Les choix tiennent en 32 octets (12 réservés pour la suite). Une place hors des zones de pose est refusée (`RecipeError::OffTrame`). Une taille hors bornes est ramenée. Des choix par défaut rendent le corps hérité, octet pour octet. Des choix écrits avant le crâne (version 1) se relisent : yeux ramenés entre 80 et 130 %, places laissées de côté, car le cou a décalé les rangs des os.

**Les yeux d'un crâne** (spec 047). La première paire est dans les orbites et ne se place pas. Sa taille normale suit la loi de la faune (`creature_core::head::normal_eye_mm` : masse, type, longueur de l'os) ; la recette écrit le diamètre, et le maillage comme les sens lisent ce nombre. L'Éventail hérite de 130 % de cet œil normal ; le réglage part de là. La joue et la pommette suivent l'œil jusqu'à 135 % de l'œil normal (`CHEEK_EYE`, `creature_mesh/src/heads.rs`) : au-delà elles feraient une bosse sous un crâne étroit. Le creux de l'orbite suit l'œil entier. La seconde paire fait 60 % de la première et se pose où l'on veut, hors de l'orbite et de ses abords (`trame::seat`, `ORBIT_ROOM_PC`) : l'œil principal l'y recouvrirait. Du centre de l'orbite à elle, il faut 165 % de l'œil normal de cette tête, et 220 % vers le museau, où la peau rentre loin sous la capsule de l'os (mesuré sur les 17 têtes : les globes ne se touchent plus). Cette règle ne sert qu'à composer : une recette déjà écrite se relit telle quelle, où que soit sa seconde paire. `trame_lines` et `trame_spots` n'y proposent rien. Les corps sans crâne gardent la règle d'avant : choisir une place remplace tous les yeux hérités par une seule paire.

**La tête héritée** est celle du corps de départ, quel que soit le régime (`HeadType::inherited`) : l'éventail a une tête de renard. Seule exception : une gazelle qui chasse prend celle d'un lévrier. Un type choisi doit être du régime choisi, sinon `RecipeError::BadHead`. Le type et la nuance (tirée de la cellule) sont écrits dans la recette (format 4, ADR 0009) : ni les yeux, ni la taille, ni la corpulence ne changent le profil, et un petit a la tête de sa mère (`Recipe::remade`).

### Façonner le squelette et la chair (`shape`)

Code : `crates/creature_mesh/src/shape.rs` (`Shape`, `shaped`). Valeurs provisoires, en entiers, **relatives au corps hérité** : le cran du milieu le laisse tel quel, `None` aussi.

| Octet | Champ | Codes (0 = hérité) | Valeur en % de l'hérité |
|---|---|---|---|
| 11 | `size` | 1 petit, 2 moyen, 3 grand | toutes les longueurs : 70, 100, 135 |
| 12 | `legs` | 1 courtes, 2 moyennes, 3 longues | hauteur des pattes sous la hanche : 65, 100, 140 ; épaisseur : la moitié de l'écart |
| 13 | `brawn` | 1 fine, 2 moyenne, 3 forte | muscles qui poussent : 70, 100, 140 ; cuisses et hanches : 70, 100, 145 |
| 14 | `flesh` | 1 sèche, 2 moyenne, 3 ronde | rayon du tronc : 75, 100, 135 ; la tête garde le sien |
| 15 | `leather` | 1 nu, 2 épais, 3 plaques | cuirasse de 0, 2 ou 4 mm sur le tronc, la queue et le haut des pattes, multipliée par la taille du corps, arrondie en dessous |

- Un code inconnu est refusé (`decode`). La version des choix est 2 depuis le crâne ; les choix de version 1 se lisent (plus haut).
- Aucune des 1 024 combinaisons n'est refusée, ni fragile, sur les quatre familles ; même nombre d'appuis, pointe > croisière > marche.
- Les pieds finissent tous sur le même sol. Un corps bas (dalle, chapelet) raccourcit moins ses pattes : la garde au sol reste d'au moins un sixième de sa hauteur (`CLEARANCE_SHARE`).
- Au-delà de 1 500 kPa sur les os d'appui (`BONE_LOAD_KPA`), ces os épaississent dans la chair.
- L'ordre des segments ne change pas : une place d'œil ou de bouche choisie avant ou après reste valable. `compose` l'accepte sur les lignes du corps façonné ou du corps hérité. Deux exceptions : les choix écrits avant le crâne (version 1), et une place d'œil que l'orbite d'une autre tête recouvre.
- Ailes, rayons et pédoncules hérités suivent la taille, rien d'autre.

### Choisir la queue (`tail`, `carriage`)

Code : `crates/creature_mesh/src/tail.rs` (`Tail`, `Carriage`, `retailed`). Valeurs provisoires, en entiers. `compose` façonne le corps, pose la bouche et les yeux, puis change la queue.

| Octet | Champ | Codes (0 = hérité) | Effet |
|---|---|---|---|
| 16 | `tail` | 1 aucune, 2 courte, 3 longue | courte : 2 os, 30 % du tronc hors du bassin, ou le bout arrière des ailes et 10 % du tronc de plus ; longue : 8 os, 110 % du tronc ou 135 % de l'héritée, la plus grande |
| 17 | `carriage` | 1 basse, 2 droite, 3 dressée | basse : part à 35° sous l'horizontale au plus (50° avec 8 os) et se redresse de 5° par os, sans jamais remonter ; droite : à l'horizontale ; dressée : part à 30° et se relève de 5° par os |

- La queue garde le profil, la chair, le cuir et les nageoires de l'héritée, étirés ou tassés. Étirée, elle s'épaissit d'autant, dans la limite de 130 % de l'héritée et de 85 % du bassin. Sur un corps sans queue, elle prolonge le bassin (85 % de son rayon) et s'affine.
- La courte peut dépasser l'héritée (échasses, chapelet : la leur n'est qu'un moignon).
- « Basse » : son bout descend sous sa base, donc sous celui de « droite », de 15 à 35 % de la hauteur du bassin (`LOW_DROP_PM`, `LOW_MOST_PM`), ou de 40 % de sa longueur si elle est trop courte pour cela. Si la garde au sol manque, elle raccourcit à 80, 70 puis 60 %, sa nageoire deux fois plus (`LOW_CUTS_PM`) ; sinon ce port est refusé à ce corps.
- La garde demandée (`hangs_clear`) compte ce que la croupe et le bout plongent quand la marche démarre : davantage sur un corps haut aux appuis rapprochés. Elle est calée sur 150 queues mesurées au pas. Sur sol plat, il reste au moins 4 cm sous une queue basse. Une fois sur huit environ, la dalle s'écrase 6 cm de plus au départ (cause dans la pose, non trouvée) : sa longue queue n'y garde que 3 mm. Sur une pente de 20°, le pire est le chapelet : 6 mm au départ.
- Refusé (`RecipeError::BadTail`) : un port sans queue, une queue qui touche le sol, rend les os fragiles, sort la masse des appuis ou change le nombre de pattes. Les os d'appui épaississent d'abord, comme pour `shape`. Sur les 2 197 choix de queue du test (quatre familles, corps façonnés compris), seule « aucune » avec un port est refusée ; « basse » pourrait l'être sur un corps hors de cet échantillon.
- Aucun bonus : masse, équilibre et nage viennent du corps. Sans queue, l'éventail et la dalle perdent leur nageoire et pagaient.
- **Les rangs des os changent.** Une place de `mouth` ou `eyes` se compte toujours sur le corps d'avant la queue. `compose_kept` rend, pour chaque os du corps fini, le rang à écrire dans une place : l'écran doit passer par lui dès que la queue change.
- Un appui se reconnaît à sa hauteur, rapportée à celle du corps **sans sa queue** (`Layout::standing_height`) : sinon une queue dressée ferait passer les rayons de la dalle pour des pattes.
- Une nageoire partage son bord d'une vertèbre à l'autre (`veil.rs`) : elle ne se fend plus sur une queue courbe.

Voir : `cargo run --release -p creature_mesh --example fauna -- queue <dossier>` (OBJ et octets `.recipe`).

### Choisir les appuis (`supports`)

Code : `crates/creature_mesh/src/supports.rs` (`Supports`, `balanced`). Octet 18 : 0 hérité, 1 bipède, 2 quadrupède. Valeurs provisoires, en entiers. Ordre de `compose` : façon, appuis, bouche et yeux, queue.

- Un corps qui a déjà ce nombre de pattes ne change pas, octet pour octet : « quadrupède » ne change que le chapelet, qui garde ses 2e et 4e paires, épaissies.
- **Bipède** : la paire juste derrière le centre de masse reste et avance sous le poids ; `balanced` essaie 41 places de hanche au plus et garde le corps fini le mieux équilibré. Le tronc se relève un peu, sauf s'il a des ailes. La paire de devant devient deux petits bras (trois os, jamais au sol), l'épaule juste devant le genou, l'avant-bras vers le bas et la main cassée au poignet (`WRIST_BEND`, `anatomy.rs`, pour ces bras seulement) ; un corps ailé n'en a pas. Les autres paires partent.
- Une patte à métapode (échasses) est plus pliée que les autres et son métapode penche vers l'avant : c'est ce qui lui permet à la fois de poser le pied devant le poids et de descendre la bouche au sol. Changer un seul des trois angles casse l'un ou l'autre (`LONG_THIGH`, `LONG_SHANK`, `METAPOD`).
- Un corps large sur des pattes courtes (dalle) les allonge, sinon son ventre les cache en course (`SQUAT_PM`). Sans queue, les lobes du flanc restés derrière les hanches passent au-dessus d'elles : on y lisait un moignon.
- Un corps court perché trop haut ne mangerait plus : au-delà de 1,5 fois ce qu'il avance devant la hanche, ses pattes ne gagnent plus que la moitié (`TALL_PM`, `TALL_SHARE_PM`). Les échasses à deux pattes sont donc plus basses qu'à quatre.
- Refusé (`RecipeError::BadSupports`) : un corps sans deux paires de pattes, ou qu'aucune place de hanche ne porte. Une queue **basse** peut aussi être refusée au bipède (`BadTail`) : 6 cas sur 66 dans les tests, surtout avec des pattes courtes. L'écran doit le dire au joueur.
- Aucun bonus : vitesse, masse et équilibre viennent du corps.
- **Les rangs des os changent**, comme pour la queue : une place de `mouth` ou `eyes` se compte sur le corps hérité, et `compose_kept` rend les rangs à écrire.
- Coût mesuré (release, PC de Tom) : 7 à 23 ms pour un bipède, jusqu'à 133 ms avec une queue basse. Hérité : 0,3 ms. À appeler hors du fil d'affichage.

Voir : `cargo run --release -p creature_mesh --example fauna -- appuis <dossier>`.

Vérifier : `cargo test -p creature_mesh --test trame`. Voir : `cargo run --release -p creature_mesh --example fauna -- trame <dossier>`.

## Zones de pose libre

Une seule règle, `seat` (`creature_core/src/trame.rs`), dit où une pièce se pose ; `compose` et la grille passent par elle. **Yeux** : tête, cou et avant du tronc (l'os qui porte les premières pattes, à partir de l'attache 96), à tout angle sauf le ventre (au-delà de 96 sur 128). À moins de 14 pas du dessus, une paire se toucherait : la place glisse vers la ligne médiane (œil unique) ou vers 14, au plus près. **Bouche** : le milieu du dessous, des mêmes os, jusqu'au bout du museau. Réglages provisoires : `CHEST_FROM`, `EYE_LOWEST_ANGLE`, `EYE_PAIR_ANGLE`.

`trame_spots(recette, genre)` rend la grille des places à montrer (600 à 1 900 points pour les yeux, 42 à 64 pour la bouche, selon la famille et le squelette, environ 1 ms) : côté gauche et ligne médiane seulement, l'œil droit est l'image par `x = 0`. Elle suit les capsules, à 7 cm de la peau au pire ; `skin_spots(maillage, grille)` (`creature_mesh/src/trame.rs`, 35 à 90 ms, une fois par corps) la pose sur la peau et retire les places couvertes par une patte ou un pétale. À faire hors de l'image, jamais pendant la visée.

Sens (`senses.rs`) : l'avancée d'un œil se compte sur la tête (ou sur un mât, qui finit l'axe). Sur le cou et le tronc elle vaut zéro : l'œil regarde de côté, et la chair devant lui barre la vue. Les yeux hérités de la Dalle et de l'Affût sont sur le tronc : leur champ a changé avec cette correction (Dalle : 267 à 303°, Affût : 225 à 309° mais vu des deux yeux 81 à 33°). Une bouche derrière l'épaule a une portée nulle devant elle.

**La peau suit la place** (`creature_mesh/src/coat.rs`). Un œil se pose sur le point que `skin_spots` a montré, à moins de 5 mm (`EYE_SLIP`) et 10° (`EYE_LEAN`), même quand une patte, un pétale ou un pédoncule passe devant. Dans cette marge, la moyenne des sommets qui a toujours posé les yeux garde sa nuance : un œil hérité déjà juste ne bouge pas. À une place que la grille ne propose pas (un œil hérité au pied d'un pédoncule, une seconde paire sous une patte), la moyenne reste si elle tombe sur la peau ; sinon l'œil se pose sur la chair qui couvre la place. La seconde paire suit la même règle.

L'avancée du regard affiché est celle des sens (`senses::advance`, `senses::gaze`) : nulle hors d'un bout d'axe. L'œil affiché s'écarte du regard des sens de 15° au plus sur le cou et le tronc (`BODY_SLACK`), de 65° au plus sur la tête (`SKULL_SLACK`), où il suit la peau.

**Bouche.** Sur le cou et le tronc, la fente passe par le point de peau montré. Sur la tête, elle reste où l'ancienne règle la met : à 32 mm du point montré en médiane, 124 mm au pire (corps cuit). L'y ramener déplacerait la bouche de tous les corps existants, qui s'écrit pareil : à décider, avec le shader de la fente.

Limites : sur un corps sans crâne, la seconde paire d'yeux reste sur l'os de la première, sans repasser par `seat`. Sous un crâne, sa place d'office y passe.

## Lignes de trame

Quatre courbes où glisser une pièce : dorsale, haut du crâne, flanc (yeux), ventrale (bouche, du cou au museau). Sur un crâne, l'orbite coupe une ligne d'yeux en deux : plusieurs lignes peuvent alors être du même genre. Elles sont toujours sur l'os de tête, même quand les yeux hérités sont ailleurs (dalle, échasses). Les lignes des yeux avancent sur l'arrondi du bout (`EYES_ON_CAP_PC`, `creature_core/src/trame.rs`). Elles suivent les capsules de la pose de repos, pas la peau. Le pont les rend en mètres (`TrameSim.lines`).

## Essayer

- Tests : `cargo test -p creature_core`, `cargo test -p creature_mesh`.
- Depuis Godot (avec une DLL à jour) : `TrameSim.compose(cell, choix)`, `.lines(recette)`, `.choices(octets)`, `.choice_bytes(dict)`. Signatures : commentaires de `crates/godot_bridge/src/trame.rs`.
- Les règles d'étoffe et de prix (`budget`, `price`, `upkeep`...) sont dans `core_sim` : voir [la-trame.md](la-trame.md).

## Réglages

| Constante | Fichier |
|---|---|
| `MOUTH_SIZE_PC`, `EYES_SIZE_PC`, `MAX_EYE_PAIRS`, `SECOND_PAIR_PC`, `SECOND_PAIR_ATTACH` | `creature_mesh/src/trame.rs` |
| `EYE_SLIP`, `EYE_LEAN`, `TORN`, `SKULL_SLACK`, `BODY_SLACK` | `creature_mesh/src/coat.rs` |
| `MAX_PARTS`, `PART_SIZE_RANGE` | `creature_core/src/part.rs` |
| `IMPLIED_*`, `CROWN_ANGLE`, `JAW_PM`, `GRAZER_GUT_PM` | `creature_core/src/tuning.rs` |

Changer `IMPLIED_*` déplace les yeux des corps existants.

## Limites et reste à faire

- Têtes : le chapelet rappelle encore une fourmi (perles et pattes), les yeux de l'éventail un escargot, et un court moignon reste sous les échasses. Rien n'a été vu dans Godot.
- `samples.rs` (bancs de locomotion) garde des têtes de reptile.
- Appuis : le pont ne porte pas encore la clé `supports`, donc l'éditeur ne peut pas les choisir. Avis du `juge` (23/12) : refusé, à reprendre avant de le brancher ; la course des échasses à deux pattes paraît « à genoux » et la croupe de la dalle sans queue se lit comme un tronc coupé. En course sur un relief, le pied levé des échasses à deux pattes passe parfois sous le sol (43 mm au plus, quelques images). En pose, le pont et `rig.gd` diffèrent de plus de 2 mm sur l'éventail (`RIGDIFF`), hérité comme bipède ; cause non cherchée.
- Pas encore de choix de forme de jambes (D4 de [trame-squelette-dabord](trame-squelette-dabord.md)).
- Le cuir se pèse et ralentit, mais ne se voit pas : le maillage ignore `armor_mm`.
- Le pont porte `shape` (clés `size`, `legs`, `brawn`, `flesh`, `leather` de `TrameSim.choices` et `choice_bytes`), mais l'éditeur ne les lit pas encore.
- L'éventail, grand, à longues pattes ou cuirassé, ne bat plus des ailes : il plane.
- La forme de la bouche ne change pas avec le régime.
- Le shader de peau dessine encore la fente jusqu'au museau : une bouche basse n'est pas rendue (noté au tableau, non revérifié dans le shader).
- L'écran de l'éditeur est porté par la direction Jeu.
- La [spec 005](../specs/005-corps-et-capacites.md) parle encore du format 2.
