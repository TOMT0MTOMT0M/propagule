# 046. La solidité des sauvegardes

31/12/2026, `dir-son` pour `dir-jeu`. Constats de départ : `out/essaim/producteur/fond-3112/9-sauvegardes.md`, P1, P3, P4 et « Tests ». Page du système : [vivre-dans-le-monde.md](../systemes/vivre-dans-le-monde.md), « Une vie par lignée ».

## But

Un PC qui fige, un disque plein ou deux jeux ouverts ne coûtent ni une partie ni un déblocage, et une panne de sauvegarde ne peut plus revenir sans qu'un contrôle le dise.

## Règles

**L'écriture va jusqu'au disque**

1. Une partie n'en remplace une autre qu'une fois ses octets écrits sur le disque lui-même, pas seulement dans la mémoire de Windows. C'est le pont qui le fait (`sync_all`) : Godot ne le sait pas.
2. Une partie garde **deux** copies d'avant (décision 48) : `.bak`, l'écriture précédente, et `.bak2`, plus espacée. `.bak2` se renouvelle quand elle a plus de dix minutes, ou une date dans le futur, avec la `.bak` qui s'en va. À chaque instant de l'écriture, l'une des trois se lit.
3. On relit dans l'ordre : la partie, `.bak`, `.bak2`. Une copie illisible est mise de côté comme la partie, jamais détruite. Si aucune des trois ne se lit, rien ne bouge avant le choix du joueur (décision 304) ; elles vont alors de côté toutes les trois.
4. Recommencer une lignée ne laisse aucune des trois : l'ancienne vie ne revient jamais par une copie. Elles sont gardées sous `.ancienne`, comme aujourd'hui, avant d'être retirées.
5. Une partie de cette version reste lisible par cette version sans rien convertir. Aucune migration (décision 214).

**Deux jeux à la fois**

6. Une lignée (sa partie et sa vie du monde ouvert) ou la vie sans lignée n'est tenue que par un seul jeu. Le verrou est celui du système, dans un fichier à part, `.verrou`, rangé dans un sous-dossier : il tombe avec le jeu, même planté. Un fichier `.verrou` qui traîne ne bloque rien.
7. Un second jeu ne peut ni l'ouvrir ni l'écrire. Le menu dit ce qu'il dit déjà d'une partie tenue par un autre programme. Une écriture refusée est un échec qui se dit, jamais une réussite.
8. Dans un même jeu, rien ne change : aller au menu et revenir, ou lire la partie pour le menu, ne se bloque jamais soi-même. Quitter une partie la rend.
9. Deux jeux sur deux lignées différentes jouent normalement : c'est ainsi qu'on essaie les parties entre amis. Un visiteur ne prend aucun verrou.

**Le profil de la Strate** (`strate.cfg`)

10. Il s'écrit par `SaveFile`, avec sa somme, sa relecture et ses copies. Un ancien `strate.cfg` est mis de côté, et le profil repart neuf : pas de migration.
11. Un fichier tenu par un autre programme n'est pas un fichier abîmé : on ne le met pas de côté et on ne l'écrase pas. Un fichier qui s'ouvre et ne se lit jamais en entier (secteur mort) est abîmé : il va de côté, et la copie d'avant prend le relais.
12. Il est commun à toutes les lignées, donc à deux jeux ouverts. Avant d'écrire, on relit et on réunit : un déblocage ne se perd jamais, un compteur ne recule jamais. Ce que deux jeux comptent en même temps s'additionne ; un record garde le plus haut. Avec un pont d'avant, sans verrou, deux écritures au même instant peuvent encore en perdre un peu.
13. Ce que cette version ne connaît pas est gardé.

**Le contrôle**

14. `save_safety_proof.gd` (`files`, `lineages`, `lives`), `save_lock_proof.gd` (deux jeux) et `progress/profile_proof.gd` (Strate) couvrent ensemble chaque règle ci-dessus et passent seuls, de front, à chaque `headless-check.sh`. Un échec fait échouer le contrôle.

## Si le pont est d'avant

La DLL se pose à la ronde, après le commit. Sans les fonctions neuves, le jeu écrit comme avant, sans verrou ni vidage, et le journal le dit une fois. Rien ne plante.

## Coût

L'écriture reste sur le fil principal. Son temps est mesuré avant et après, sur le SSD. Au-delà de 10 ms au pire, dire le chiffre : la suite se décide avant de commiter.

## Hors périmètre

`godot/game/game.gd` et tout ce que le joueur lit (`dir-jeu` : vie illisible, « Réessaie »). Version plus récente (G1), types et places absurdes (B2), taille de fichier (B3), `settings.cfg` et `memory.cfg` (G4), reprise d'une copie par un écran (G5) : à noter, pas à faire.

## Preuves de fin

- Rust : écriture, verrou pris deux fois dans deux **processus**, verrou rendu par un processus tué.
- `SAVE SAFETY: PASS`, avec : coupure à chaque geste, les trois fichiers abîmés tour à tour, recommencer puis abîmer, deux jeux sur la même lignée puis sur deux, `strate.cfg` coupé, tenu, réuni, et le pont d'avant.
- `headless-check.sh` PASS, sa durée avant et après.
- Trois `reviewer` de front. Pas prouvé par cette spec : une vraie coupure de courant.
