# Portées : trois petits à choisir

Règle : `crates/creature_mesh/src/brood.rs`. Écran : `godot/shore/brood_view.gd`. Specs : 008
(critère 8), 010 (« Portée à l'aube »), 040 (règle 7). Valeurs provisoires.

## Ce que ça fait

La créature pond en entrant au gîte. À l'aube, **toujours trois petits** : chacun a une différence de
corps, qui lui donne une capacité. Les capacités ne sont écrites nulle part, elles se lisent sur le
corps (`Capabilities`). Même mère, même graine, même vécu : même portée, sur tout fil.

| Nature | Ce qui change sur le corps | Ce qu'il gagne |
|---|---|---|
| Longues pattes | pattes et cou ; au plafond, cuisses et épaules | course |
| Doigts palmés | pieds longs et palmés, tronc un peu allongé ; au plafond, la queue | nage |
| Jarrets tendus | cuisse forte, bas de patte et pied arrière longs | bond |
| Large torse | poitrail profond ; au plafond, cage en tonneau | souffle |
| Grandes voiles | ailes longues et étroites | vol plané |
| Vessie pleine | ventre rond | vol battu |
| Queue en lame | queue longue, lame haute | plongée |
| Fortes griffes | mains, avant-bras et griffes de fouisseur | creuser |
| Corps fin | taille creusée, un quart de poids en moins | sobriété |
| Fidèle | rien : la forme de sa mère, une nuance de robe voisine | rien, et ne perd rien |

## La règle

1. **Gain** : 25 % visés, 10 % au moins. Au dernier tour seulement, 5 % (moins encore si aucun autre petit ne sort).
2. **Perte** : la chair répare ce que la forme coûte, sous 2,5 % si le corps le permet, jamais plus de
   15 %. Seule exception, creuser : il dépend de la grosseur du tronc à la puissance quatre, et tout
   tronc qui épaissit en perd plus de la moitié. Le compter dans le plafond interdirait le large torse et
   la vessie pleine. Il a un plancher à la place : 0,04 m/s (`DIG_FLOOR`), ou la vitesse de la mère si
   elle est déjà dessous.
3. **Visible** : la partie qui donne son nom au petit se voit, par rapport à sa mère. L'écart vaut au
   moins 15 % du gabarit et 20 % de la partie, et l'un compense l'autre. Les trois se distinguent entre
   eux. Pour « Jarrets tendus », la cuisse compte aussi.
4. **Ne s'éloigne pas** : chaque proportion a un plafond et un plancher (`MOST_PM`, `LEAST_PM`, une ligne
   de fiche citée par borne). Ce sont des estimations, avec 15 % de marge. Un corps né dehors a le droit
   d'y rester, pas d'empirer.
5. **Au plafond**, une autre forme prend le relais et la partie se détend, de 8 % au plus par
   génération. Deux exceptions : le corps fin, qui affine tout, et la taille, au plafond quand le tronc
   est droit.
6. **Poids** : 103 % de la mère, 98 % pour les coureurs, sauteurs et planeurs, 74 % pour le corps fin,
   offert une portée sur quatre ; de 2,5 à 170 kg. Trois petits ne sont jamais tous plus légers que leur
   mère.
7. **Chair bornée** : muscle et os s'arrêtent à 200 sur 255, ou à la valeur de la mère. La tête suit le
   poids, pas le tronc.
8. **Coureur ou fouisseur** : pas de fortes griffes quand les pattes passent 85 % de leur borne ; des
   pattes qui s'allongent ramènent les griffes de devant près de celles de derrière.
9. **Vécu** : le premier petit répond à ce que la mère a le plus fait, si une nature s'y prête.
10. S'il manque un petit, la règle s'ouvre tour par tour (`ROUNDS`) : bond et course un cinquième plus
    hauts et une part libre (queue ou pattes) qui change en plus ; puis gain de 5 % et corps fin plus
    doux (88 %). S'il manque encore : un petit **fidèle**, jamais le premier.

Plafonds de jeu : pointe 17 m/s ; bond de 2 m pour « Jarrets tendus », 2,4 m pour un bond gagné en plus
par une autre nature. Un cinquième de plus quand la règle s'ouvre (20,4 m/s, 2,4 et 2,88 m). Une mère
déjà au-dessus garde le sien.

## Dire une perte

`Hatchling.shown` donne les parties qui sautent aux yeux, la plus grande d'abord. `cost` donne la pire
perte hors creuser si elle dépasse 2,5 % ; sinon la pire de toutes, le plus souvent creuser ; rien si rien
ne perd. Une durée au-delà d'une minute ne se sent pas : la perdre ne compte pas. Sous 2,5 %, l'écran se
tait. Le petit fidèle n'a ni gain ni perte : « Comme toi ».

## Depuis Godot

- `CreatureBody.lay_litter(recette, vécu, graine)` lance le calcul sur un fil ; `litter_ready()` rend la
  portée une fois, `null` tant qu'elle n'est pas prête. Un corps libéré arrête son calcul au cran suivant.
- `CreatureBody.litter(…)` rend la portée tout de suite et bloque l'image : pour les essais. gdext refuse
  tout appel hors du fil principal de Godot, celui-ci compris.
- La rive attend trente secondes au plus, puis commence la journée sans portée, la mère inchangée.

## Essayer et régler

- `cargo test --release -p creature_mesh --test brood` : quinze essais, 25 s.
- `cargo run --release -p creature_mesh --example litter_board -- <dossier>` : le tableau des quatre
  familles ; avec `obj`, les corps, dont `godot/locomotion/litter_shot.tscn` fait la planche ; avec
  `lignees`, tous les chiffres de cette page (`lineages.md`) et la raison de chaque petit fidèle.
- Tous les réglages sont en tête de `brood.rs`.
- **Si les corps changent** (patte, famille, chair, capacités) : relancer les essais, puis `lignees`, et
  recopier les chiffres ici. L'empreinte figée de `tests/brood.rs` change alors, c'est voulu.

## Mesures

`litter_board -- <dossier> lignees`, en version optimisée, le 27/12 : 24 lignées de dix générations,
quatre familles, trois tailles, sur leurs appuis de naissance ou à deux pattes.

- **Poids** : au hasard, 83 % du départ en moyenne, de 48 à 121 %. Toujours le plus petit :
  69 %, de 38 à 105 %.
- **Gain** : au hasard, 274 petits sur 594 gagnent 25 % ou plus, 74 moins de 10 %.
- **Perte** la plus forte, hors creuser : 15 %.
- **Creuser**, à l'arrivée : au hasard, 286 % du départ en médiane, 117 % au pire ; toujours le plus
  petit, 814 et 130 %. Un corps qui maigrit creuse mieux.
- **Tête** : de 94 à 105 % de sa part de départ.
- **Temps d'une portée** : médiane 145 ms, 824 ms au pire (éventail, 4 pattes, moyenne). La même
  mesure sur une machine chargée a déjà dépassé la seconde.

**Portées avec un petit fidèle**, sur 24, de la première génération à la dixième :

- au hasard : 0, 0, 4, 7, 11, 12, 13, 13, 15, 16 ;
- toujours le plus petit : 0, 1, 0, 2, 6, 8, 16, 20, 20, 20.

Au hasard, plus d'une portée sur quatre dès la quatrième génération, une sur deux dès la sixième. En tout,
91 et 93 portées sur 240, dont 35 et 59 à deux fidèles. Jamais trois en dix générations (essai) :
une mère qui marche a au moins un petit différent d'elle.

| Lignée | Départ | Arrivée au hasard | Arrivée, toujours le plus petit | Pire perte | Portées avec un fidèle, sur 10 |
|---|---|---|---|---|---|
| éventail, 4 pattes, moyenne | 15,1 kg | 12,3 kg (81 %) | 12,1 kg (80 %) | 15 % | 1 et 0 |
| éventail, 4 pattes, petite | 5,3 kg | 3,4 kg (64 %) | 3,2 kg (59 %) | 13 % | 0 et 0 |
| éventail, 4 pattes, grande | 37,0 kg | 28,3 kg (76 %) | 25,8 kg (69 %) | 14 % | 1 et 3 |
| éventail, 2 pattes, moyenne | 14,4 kg | 12,3 kg (85 %) | 8,7 kg (59 %) | 15 % | 1 et 0 |
| éventail, 2 pattes, petite | 5,1 kg | 4,6 kg (90 %) | 2,9 kg (56 %) | 12 % | 1 et 3 |
| éventail, 2 pattes, grande | 35,4 kg | 22,7 kg (63 %) | 14,8 kg (41 %) | 14 % | 1 et 1 |
| dalle, 4 pattes, moyenne | 20,1 kg | 16,0 kg (79 %) | 11,2 kg (55 %) | 14 % | 6 et 4 |
| dalle, 4 pattes, petite | 7,0 kg | 3,3 kg (48 %) | 2,7 kg (38 %) | 10 % | 8 et 4 |
| dalle, 4 pattes, grande | 49,4 kg | 27,1 kg (54 %) | 23,1 kg (46 %) | 13 % | 8 et 4 |
| dalle, 2 pattes, moyenne | 19,3 kg | 15,1 kg (78 %) | 12,6 kg (65 %) | 14 % | 7 et 6 |
| dalle, 2 pattes, petite | 6,7 kg | 5,2 kg (77 %) | 4,9 kg (73 %) | 14 % | 5 et 7 |
| dalle, 2 pattes, grande | 47,5 kg | 33,1 kg (69 %) | 21,5 kg (45 %) | 14 % | 5 et 5 |
| échasses, 4 pattes, moyenne | 19,3 kg | 15,6 kg (80 %) | 13,2 kg (68 %) | 14 % | 1 et 4 |
| échasses, 4 pattes, petite | 6,6 kg | 7,1 kg (106 %) | 3,4 kg (51 %) | 14 % | 1 et 4 |
| échasses, 4 pattes, grande | 47,6 kg | 43,1 kg (90 %) | 24,4 kg (51 %) | 12 % | 0 et 4 |
| échasses, 2 pattes, moyenne | 18,1 kg | 12,9 kg (70 %) | 11,2 kg (61 %) | 12 % | 7 et 4 |
| échasses, 2 pattes, petite | 6,3 kg | 5,3 kg (83 %) | 3,3 kg (52 %) | 14 % | 3 et 4 |
| échasses, 2 pattes, grande | 44,6 kg | 29,9 kg (67 %) | 33,3 kg (74 %) | 14 % | 2 et 4 |
| chapelet, 10 pattes, moyenne | 21,4 kg | 25,5 kg (118 %) | 22,7 kg (105 %) | 10 % | 6 et 5 |
| chapelet, 10 pattes, petite | 7,4 kg | 9,0 kg (121 %) | 7,5 kg (102 %) | 13 % | 3 et 6 |
| chapelet, 10 pattes, grande | 52,5 kg | 44,6 kg (84 %) | 54,0 kg (102 %) | 12 % | 5 et 6 |
| chapelet, 2 pattes, moyenne | 14,0 kg | 13,9 kg (99 %) | 13,8 kg (98 %) | 6 % | 7 et 6 |
| chapelet, 2 pattes, petite | 4,8 kg | 5,3 kg (110 %) | 4,5 kg (94 %) | 13 % | 5 et 4 |
| chapelet, 2 pattes, grande | 34,6 kg | 34,2 kg (99 %) | 32,5 kg (93 %) | 14 % | 7 et 5 |

## Limites

- **Rive seulement** : l'écran de choix (`godot/shore/brood_view.gd`) n'est appelé que par `shore_stage.gd`. Dans le monde ouvert, aucune portée.
- **Les fidèles, à la longue.** Les neuf natures poussent toutes dans un sens : une lignée finit par
  toucher à ses bornes, la dalle et le chapelet les premiers. Au-delà de dix générations, une portée peut
  n'avoir que trois fidèles (vu à la 15e et à la 24e, sur deux des huit petites lignées suivies trente
  générations). Ni une perte admise de 20 %, ni un écart visible plus petit, ni des gains de 3 % n'y changent
  assez. Piste : un petit qui revient en arrière.
- **Le poids baisse** : 83 % du départ en moyenne après dix générations au hasard. La cause : le corps
  fin et les natures à 98 %.
- **La tête dérive** : elle s'arrondit au millimètre à chaque naissance, et l'écart s'ajoute. Sans effet en dix générations, jusqu'à 80 ou 125 % en trente sur une tête de trois
  centimètres. L'essai ne suit ni le joueur qui prend toujours le plus lourd, ni un nageur.
- **Le chapelet ne s'amincit pas** : « Corps fin » ne se voit pas assez sur ses anneaux et lui est refusé.
  Prendre toujours le plus petit n'en fait pas une petite bête (dernières lignes du tableau).
- **Le muscle monte** jusqu'à 200 et n'en redescend pas : la réparation en ajoute, rien n'en retire.
- Un gain de souffle au-delà d'une minute est annoncé en entier, alors que la perte n'y compte pas.
- Les lignées mesurées n'ont pas de vécu : ni coureur, ni nageur.
- Les bornes viennent de fiches données à 15 % près. Trois familles naissent dehors ou au bord : mains de
  la dalle à deux pattes, pattes des échasses, aile de l'éventail.
- Les proportions sont bornées une par une, sauf pattes contre griffes : un mélange étrange reste
  possible.
- Des échasses ne deviennent presque jamais « Longues pattes » : elles y sont déjà.
- Planche regardée hors du jeu, première portée, sans robe. Se lisent d'un coup d'œil : griffes, jarrets et
  queue de la dalle, longues pattes et large torse du chapelet. Se lisent mal : la queue en lame des
  échasses et du chapelet (petite lame sur une queue courte), et l'éventail de trois quarts, où l'aile
  cache le corps.
- Ni l'écran de choix ni la nuance du petit fidèle n'ont été vus en jeu.
