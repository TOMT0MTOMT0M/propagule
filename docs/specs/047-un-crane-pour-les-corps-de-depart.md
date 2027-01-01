# Spec 047 : un vrai crâne pour les quatre corps de départ

**Statut (01/01/2027) :** écrite par `dir-creatures`, rien de codé. Étape 2 du lot commun des bêtes (décision 318). Ne s'ouvre qu'après l'entrée de la [spec 045](045-allure-des-betes.md) (corps, têtes, robes), dont elle applique les règles 16, 17, 19 et 21 au joueur.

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

4. **Le régime choisi dans La Trame change la famille de tête** (spec 045, règle 17), et l'éditeur la montre avant le clic.

**B. Ce que l'éditeur ne casse plus**

5. **Le visage ne dépend plus des yeux.** Il se tire d'un nombre que nul choix de La Trame ne touche, sauf le régime. Glisser un œil ne change ni profil, ni mâchoire, ni famille.
6. **La Trame garde toutes les pièces** qu'elle ne règle pas, à leur place.
7. **Une clé inconnue envoyée au pont est une erreur dite**, jamais un silence.
8. **La taille d'une famille n'est écrite qu'une fois**, en Rust, et lue par le pont. Aujourd'hui `HEIR_SIZES` est écrit trois fois, plus `SKIN_SIZE`.

**C. Ce qui ne doit pas bouger**

9. **La cellule décide toujours de la famille de corps**, par les mêmes seuils.
10. **Les capacités restent à 10 % près** : masse, course, saut, nage, vol, faim. La hauteur et la portée des yeux changeront, puisqu'ils descendent des tiges : avant et après écrits dans la page, et le plus faible des quatre corps n'y perd pas plus de 20 % de sa vue [P].
11. **Une recette déjà enregistrée garde ses os** (spec 045, règle 21). Aucune migration.

## Hors périmètre

Oreilles, crêtes et reliefs (étape 3). Organes hérités, `more_eyes`, robe violette, voiles, queue, pattes du chapelet (étape 4). Bête du film. Interface (`dir-jeu`, étape 6). Équilibrage.

## Qui et où

`procgen-dev` : `creature_mesh` (`families.rs`, `trame.rs`, `heads.rs`), `creature_core` si la règle 6 l'exige. `godot-dev` : `godot_bridge/src/trame.rs`, les lecteurs de `HEIR_SIZES`. Un seul arbre de travail, l'Éventail d'abord et montré avant les trois autres.

## Preuves de fin

- Règles 1, 2, 4 à 9 et 11 : essais Rust. Celui de la règle 5 passe tous les choix de La Trame et compare le profil ; celui de la règle 6 ouvre et garde un corps qui porte une pièce inconnue.
- Règle 10 : tableau avant et après des quatre corps.
- `headless-check.sh --start=` éditeur, `world-check.sh`, `verif-fils.sh`.
- Images : les quatre corps avant et après, trois-quarts, face et profil, dans l'éditeur et dans le monde ouvert ; puis le `juge`, sans étiquette : quel animal est-ce ?
- **Branché** : `heir` est déjà appelé à la sortie de la cellule ; une vie neuve suffit à le voir.

## Choix provisoires

Les quatre types de la règle 3, la perte des yeux sur tiges et du mât, les 20 % de la règle 10.
