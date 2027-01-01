# Spec 047 : un vrai crâne pour les quatre corps de départ

**Statut (01/01/2027) :** écrite par `dir-creatures`. Partie D (règles 13 et 14) écrite sur `allure/museau` et relue par `dir-son` ; règles Rust, pont et preuves sans fenêtre vertes, images et monde ouvert pas encore regardés. Parties A à C : écrites pour l'Éventail (`allure/crane`, relues trois fois), pas encore entrées ; rien pour la Dalle, les Échasses et le Chapelet. Règle 4 : Rust et pont prêts ; le choix du type à l'écran et la phrase du changement de régime sont à `dir-jeu` ([spec 052](052-la-tete-dans-la-trame.md)). Étape 2 du lot commun des bêtes (décision 318). Ne s'ouvre qu'après l'entrée de la [spec 045](045-allure-des-betes.md) (corps, têtes, robes), dont elle applique les règles 16, 17, 19 et 21 au joueur.

## But

Le corps hérité de la cellule se lit d'abord comme un animal, avec un front, un museau et deux yeux dans leurs orbites. C'est aussi ce qui permettra d'écrire oreilles, crêtes et joues une seule fois, pour la faune et pour le joueur. **Jalon :** phase créature (5).

## Ce qui est constaté

Lu dans le code par `dir-jeu` (`39973f32`), et vu sur une image de l'éditeur pour l'Éventail seul.

- Aucun des quatre corps n'a de crâne : l'os de tête est trop court ou trop peu effilé pour `Head::of`.
- L'Éventail est le corps de toute cellule ordinaire, donc le plus courant. Yeux au bout de tiges, un œil au milieu du front, tête en boule : ces valeurs sont fixes, la cellule n'y est pour rien.
- La Trame ne garde que la bouche et les yeux. Et glisser un œil changerait le visage d'un vrai crâne.

## Règles

**A. Le crâne**
1. **Chaque corps de départ a un os de tête et un cou** aux proportions d'un bâti de la faune de même masse ; `Head::of` les accepte tous, à toutes les tailles que l'éditeur permet.
2. **Une paire d'yeux, dans les orbites.** Plus de tige ni de mât, ni d'œil sur le front ou sur le dos. Le troisième œil et la seconde paire restent un choix du joueur, posés sur le crâne.
3. **Un type par corps, et un seul écart** [P] :

   | Corps | Tête de départ | Écart gardé |
   |---|---|---|
   | Éventail | renard : front haut, museau fin, comme une roussette | les voiles |
   | Dalle | blaireau : crâne plat et large | des rayons charnus courts autour du bout du museau, comme un condylure |
   | Échasses | gazelle, sur un vrai cou | la longueur des pattes |
   | Chapelet | varan : crâne bas et large | le nombre de pattes |

4. **Le régime choisi dans La Trame donne la famille de tête** (spec 045, règle 17), et l'éditeur la montre avant le clic. Dans cette famille, le joueur choisit son type ; changer de régime le ramène à l'hérité, avec une phrase qui le dit. **L'hérité est le type de la règle 3, quel que soit le régime** : la roussette a une tête de renard et mange des fruits, le blaireau et certains varans aussi. Une seule exception : des Échasses de chasseur ont une tête de lévrier, jamais de gazelle.

**B. Ce que l'éditeur ne casse plus**

5. **Le type de tête est écrit dans la recette**, avec « hérité » pour valeur nulle ; les nuances se tirent d'un nombre que nul choix de La Trame ne touche. Glisser un œil, changer de taille ou de corpulence ne change ni profil, ni mâchoire, ni famille. **Un petit a la tête de sa mère.** Format de recette suivant, ADR au début du lot.
6. **La Trame garde toutes les pièces** qu'elle ne règle pas, à leur place.
7. **Une clé inconnue envoyée au pont est une erreur dite**, jamais un silence.
8. **La taille d'une famille n'est écrite qu'une fois**, en Rust, et lue par le pont. Aujourd'hui `HEIR_SIZES` est écrit trois fois, plus `SKIN_SIZE`.
9. **L'œil qu'on paie se voit.** Sur un crâne, le réglage de taille va de 80 à 130 % [P] de l'œil **hérité** de ce corps ; une autre tête ramène d'abord cet œil à son crâne. L'Éventail hérite déjà de 130 % de l'œil normal d'une bête de sa masse : il va donc de 104 à 169 % de cet œil-là (décision de `dir-creatures`, 01/01/2027). Aucune recette à crâne n'écrit un œil, sur lui ou ailleurs, plus gros que 180 % du plus gros œil normal que ce crâne loge. Le maillage et les sens lisent le même nombre. La première paire n'a plus de réglage de place : elle est dans l'orbite, et l'écran de La Trame cesse d'envoyer cette place dans le même lot. Une seconde paire se pose toujours, mais ni dans l'orbite ni contre elle : elle y serait recouverte. Entre les deux globes, du centre de l'orbite à la place choisie, au moins 165 % [P] de l'œil normal de cette tête, et 220 % [P] vers le museau.

**C. Ce qui ne doit pas bouger**

10. **La cellule décide toujours de la famille de corps**, par les mêmes seuils.
11. **Les capacités restent à 10 % près** : masse, course, saut, nage, vol, faim. La hauteur et la portée des yeux changeront, puisqu'ils descendent des tiges : avant et après écrits dans la page, et le plus faible des quatre corps n'y perd pas plus de 20 % de sa vue [P]. « Vue » = portée de nuit ; champ et hauteur d'œil sont notés à côté.
12. **Aucune migration** : les vies d'avant la sortie ne comptent pas (Tom). Un corps déjà gardé qui a les proportions d'une tête peut changer de visage ; c'est l'exception connue à la règle 21 de la spec 045.

**D. Le vrai bout du museau** (lot à part, pour la faune aussi, avant la tête du joueur)

13. **Une seule mesure, lue sur la chair.** Depuis les têtes construites (spec 045, règle 16), la chair va jusqu'à 1,6 fois l'os de tête, et trois calculs s'arrêtent encore à l'os. Le pont donne le bout du museau, et tous le lisent :
    - **contact** (`open_bodies.gd`) : l'avant du corps est le museau, pas l'os. Tête au repos seulement : une tête tendue par une charge ou une morsure dépasse encore sa capsule, et ce lot ne promet pas qu'elle n'entre plus dans le joueur ;
    - **nage** (`buoyancy.gd`) : le nez reste hors de l'eau ;
    - **broutage** (`rig/mouth.rs` et sa copie dans `rig.gd`) : une lèvre au-delà de l'os n'est plus prise pour une bouche ouverte vers l'avant. Vaut dès que le corps porte un crâne, même à chair courte : deux têtes du même type mangent du même geste ;
    - **poil** (`fur.gd`) : le ras du nez se compte depuis le museau, sur une longueur jamais plus courte que l'os (la trompe d'un tapir finit avant lui) ; le poil du cou, toujours sur l'os ;
    - **cadre d'un mort** (`rig/carcass.rs`) : l'avant du corps couché est le museau.
14. **Rien ne bouge pour un corps sans crâne**, donc pour aucun corps du joueur aujourd'hui. La portée des coups ne change pas ; celle des bouchées part du museau, puisqu'elle se lit sur la capsule de contact.

## Hors périmètre

Les yeux payés sans effet dans le monde ouvert, où aucune règle ne lit la vue : à `dir-jeu`. Oreilles, crêtes et reliefs (étape 3). Organes hérités, `more_eyes` (sauf l'œil en plus de l'Éventail, fait pour son pédoncule : il part avec lui, dans ce lot) [P], robe violette, voiles, queue, pattes du chapelet (étape 4) ; seule exception, la taille des antennes et du leurre, qui suit la longueur de la tête, est bornée dès ce lot. Bête du film. Interface (`dir-jeu`, étape 6). Équilibrage.

## Qui et où

`procgen-dev` : `creature_mesh` (`families.rs`, `trame.rs`, `heads.rs`), `creature_core` (format de recette). `godot-dev` : `godot_bridge/src/trame.rs`, les lecteurs de `HEIR_SIZES`. Un seul arbre de travail, l'Éventail d'abord et montré avant les trois autres.

## Preuves de fin

- Règles 1, 2 et 4 à 10 : essais Rust. Celui de la règle 5 passe tous les choix de La Trame, les seize combinaisons de taille et de corpulence et une portée, et compare le profil ; celui de la règle 6 ouvre et garde un corps qui porte une pièce inconnue.
- Règle 11 : tableau avant et après des quatre corps.
- Règles 13 et 14 : le même corps avec une tête courte et une longue (`reach` 1,4 ou plus). Le contact commence au museau ; le nez du nageur est hors de l'eau ; les deux broutent à 5° près [P]. Un corps sans crâne rend les mêmes nombres qu'avant. Images dans le monde ouvert : un long museau contre le joueur, un élan à la nage, deux têtes qui broutent.
- `headless-check.sh --start=` éditeur, `world-check.sh`, `verif-fils.sh`.
- Images : les quatre corps avant et après, trois-quarts, face et profil, dans l'éditeur et dans le monde ouvert ; puis le `juge`, sans étiquette : quel animal est-ce ?
- **Branché** : `heir` est déjà appelé à la sortie de la cellule ; une vie neuve suffit à le voir.

## Choix provisoires

Les quatre types de la règle 3, la perte des yeux sur tiges et du mât, les 80 à 130 % et les 180 % de la règle 9, les 20 % de la règle 11, la place de la première paire d'yeux retirée.
