# 0009 — La recette écrit le type de tête, et réserve la forme des pièces (format 4)

**Statut :** accepté (`dir-creatures`, 01/01/2027, spec 047, règle 5), relu. En place pour l'Éventail ; les trois autres corps de départ n'écrivent pas encore leur type. Remplace le brouillon 0009 « Les pièces qui poussent » (`out/essaim/dir-creatures/cornes/`), jamais posé, dont il reprend la pièce de 12 octets.

## Contexte

La tête n'est écrite nulle part. `Face::read` la devine à chaque lecture : proportions de l'os, pieds, régime, et un tirage nourri par la place des yeux. Glisser un œil, changer de pattes ou de régime change donc de visage. Et rien ne dit « cette bête n'a pas d'oreilles ».

## Décision

1. **Format 4 : seule la fin de la recette change.** Segments identiques.

   ```text
   fin (4 octets)    : régime u8 | type de tête u8 | nuance u8 | nombre de pièces u8
   pièce (12 octets) : les 7 octets du format 3 | forme u8 | 4 gènes u8
   ```

   Taille maximale : 2 570 octets au lieu de 2 488.
2. **Type 0 : aucun type écrit**, la tête se lit sur le corps, exactement comme aujourd'hui. La nuance est alors 0. De 1 à 17 : les têtes de mammifère et de varan de `heads/measures.rs` ; un code ne change jamais de sens, un type s'ajoute au bout.
3. **Nuance 0 : la tête moyenne du type.** De 1 à 255 : d'où se tirent les cinq nuances du profil. `heir` la tire des octets de la cellule, que La Trame ne change pas.
4. **Une recette s'écrit dans la plus petite version qui la contient.** Sans type de tête : format 3, mêmes octets qu'hier. Un format 4 qui n'apporte rien est refusé (`NotCanonical`) : une recette garde une seule écriture.
5. **Forme et gènes sont réservés, à zéro, et refusés sinon**, jusqu'au lot des oreilles. Ce lot-là leur donnera un sens sans toucher au format :

   | Dans la recette | Sens |
   |---|---|
   | aucune pièce `Ear`, type écrit | oreilles **héritées** du type de tête |
   | aucune pièce `Ear`, type 0 | rien, comme aujourd'hui |
   | `Ear` de forme 0 | **aucune** oreille : un trou, choisi |
   | `Ear` de forme 1 et plus | oreille choisie ; `taille` en mm, gènes : largeur, creux, port, un libre |

   Les cornes prendront un genre de pièce neuf, avec la même forme et les mêmes gènes.
6. **Un corps transformé garde sa tête** : `Recipe::remade` remplace `with_parts(.., corps.diet())` dans la portée, la taille, les appuis, la queue et La Trame. `with_parts` ne sert plus qu'à créer un corps. La Trame en crée un, puisqu'elle choisit son régime et sa tête : `with_parts`, puis `with_head`.
7. **Tout œil d'un corps à crâne a un plafond**, sur le crâne ou ailleurs (`most_eye_mm`, 180 % du plus gros œil normal), tenu par `with_head`, donc par toute recette. Il ne lit que les os : ni l'œil ni la masse ne le déplacent.

## Ce que cela fait aux recettes déjà gardées

- **Fiches d'espèces** (`sheet.rs`) : elles portent une recette en octets, précédée de sa longueur. Sans type écrit, ces octets sont du format 3 : ils se lisent, se réécrivent à l'identique et gardent leur tête. Ni `SHEET_VERSION` ni l'empreinte des espèces ne changent. Une fiche n'aura du format 4 que si la faune écrit un jour son type, ce que ce lot ne fait pas.
- **Corps d'un joueur déjà gardé** : lu comme avant, sans type, donc avec son ancien visage. Aucune migration (spec 047, règle 12).
- **Choix de La Trame** : le type prend le premier des 13 octets libres, et la version passe de 1 à 2. Des choix de version 1 se lisent, tête héritée ; sur un corps qui a maintenant un crâne, leurs places de bouche et d'yeux sont laissées de côté (le cou a décalé les rangs des os).
- **Formats 1 à 3** : toujours lus. Un programme d'avant refuse le 4 (`UnsupportedVersion`), sans planter.
- **Parties entre amis** : `FORMAT_VERSION` entre dans l'empreinte du monde, donc deux versions du jeu ne se joignent pas. C'est voulu. `MAX_BODY_RECIPE_BYTES` (`protocol/src/party.rs`, 2 488) monte à 2 570 dans le même commit (accord du producteur, 01/01/2027) ; la version du protocole ne change pas.
- **Faune** : les oreilles et l'avant de la spec 045 (L4b) s'appuieront sur ce format ; les types de tête qui leur manquent s'ajoutent au bout de la liste.

## Écarté

| Option | Raison |
|---|---|
| Écrire toute recette en format 4 | change les octets, donc les empreintes et les tirages, de toute la faune pour rien |
| Garder la tête hors de la recette, dans la sauvegarde | la portée et les amis ne reçoivent que la recette : le petit n'aurait pas la tête de sa mère |
| Écrire les cinq nuances | cinq octets pour un tirage ; l'éditeur n'en règle aucune |
| Un genre de pièce « tête » | une tête n'a ni place ni taille, et prendrait un des 16 rangs |
| Un drapeau « sans oreilles » | une pièce de forme 0 le dit déjà |
| Attendre les oreilles pour changer de format | deux changements au lieu d'un |

## Conséquences

- Le champ `Recipe::head` s'ajoute ; `decode` reste strict, sans allocation nouvelle. Il rend `UnknownTrailer` pour un type inconnu et `NotCanonical` pour un œil au-dessus du plafond ; `RecipeError::BadHead` ne vient que des choix de La Trame, jamais de `decode`.
- Les rayons, le facteur d'œil et la place de l'orbite de chaque type sont recopiés en entiers dans `creature_core::head` : un essai compare les deux tables.
- Seize pièces au plus : bouche, trois yeux et oreilles en laissent onze.

## Ferait réviser

Une oreille qui demande plus de quatre gènes, ou une faune qui doit écrire son type pour tenir la règle 21 de la spec 045.
