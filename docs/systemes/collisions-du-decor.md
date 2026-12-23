# Collisions du décor : enjamber, monter, être arrêté

Origine : essai de Tom du 22/12 au soir (« collisions sur tous les objets du décor : une règle procédurale selon l'espèce et sa taille »). Décision 91 (provisoire). Le monde (`dir-monde`) fournit les formes et les hauteurs ; le déplacement (`dir-jeu`, spec 014) s'en sert. Statut : règle écrite, code à faire.

## Principe

Aucune liste « tel objet bloque, tel autre non ». Chaque objet solide du décor (pierre, bloc, souche, tronc, pan de ruine, gîte, relief) est décrit par une forme simple et une hauteur ; ce qu'il fait à une créature découle du rapport entre cette hauteur et la taille de la créature. La même pierre est un caillou pour un grand quadrupède et une falaise pour une bête de dix centimètres.

## Ce que le monde fournit

Pour chaque solide, une entrée :

- `at` : centre au sol (x, z) ;
- `half` : demi-axes de l'emprise au sol (ovale, tourné de `turn`) — un cercle pour une pierre, un ovale long pour un tronc couché ou un pan de mur ;
- `base` et `top` : altitude du pied et du sommet ;
- `flat` : part du dessus sur laquelle on peut se tenir (0 : pointe ou arête, 1 : dalle) ;
- `kind` : pierre, bois, ruine, gîte, relief (pour le son du pas et la trace, pas pour la règle).

Les entrées sont rangées par cases de 4 m ; `near(at, reach)` rend celles qui touchent un disque. Les brins, fougères, litière, galets de moins de 3 cm et tout ce qui plie ne sont pas des solides.

## La règle

Soit `h = top - sol au point d'approche` la hauteur à franchir, `H` la hauteur de hanche de la créature (`plan.hip_height`), `L` sa longueur de corps.

| Cas | Condition | Effet |
|---|---|---|
| **Ignoré** | `h < 0,15 H` | le pied se pose dessus, rien d'autre (la pose des pattes suit déjà le relief) |
| **Enjambé** | `0,15 H ≤ h < 0,6 H` et emprise dans le sens de la marche `< L` | on passe par-dessus sans ralentir ; le corps se soulève de `h/2` au passage |
| **Monté** | `0,6 H ≤ h < 1,5 H`, ou enjambable mais trop long, et `flat ≥ 0,3` | on grimpe dessus : vitesse × 0,5 pendant la montée, puis on marche sur le dessus (le sol devient `top`) |
| **Arrêté** | `h ≥ 1,5 H`, ou `flat < 0,3` au-delà de l'enjambable | on glisse le long de l'emprise (pas de mur sec : la vitesse perpendiculaire s'annule, la tangentielle reste) |

Compléments :

- **Saut** : un saut ajoute sa hauteur à `H` pour le test (on saute sur un bloc qu'on ne peut pas monter en marchant).
- **Capacités** : un grimpeur (griffes, ventouses : spec 005) monte jusqu'à `3 H` ; un volant en vol ignore tout ce qui est sous lui ; un nageur ignore ce qui est sous la surface et sous son tirant d'eau.
- **Faune** : même règle, mêmes entrées ; un chasseur ne traverse pas plus un bloc que le joueur.
- **Jamais sous le sol** : le sol d'une créature est le plus haut du terrain et des dessus « montés » ; il ne descend jamais sous le terrain.
- **Gîtes** : l'entrée est une ouverture dans l'emprise (un secteur d'angle), le reste arrête.

Les seuils (0,15 ; 0,6 ; 1,5 ; 3) sont des réglages de plaisir de jeu (décision 86), à ajuster à l'essai.

## Où vit la règle

La règle est une règle de jeu : sa version qui fait foi sera en Rust (`core_sim`, déplacement tranché par le serveur), avec les entrées envoyées une fois à la génération du lieu. Tant que le déplacement de la rive est côté Godot (`shore/`), `dir-jeu` l'applique là, avec la même table, pour l'essai de Tom.

## Murs fantômes du gîte (`aa60b76`, 23/12)

Le paysage range ses pierres comme obstacles **avant** que le gîte ne dégage sa place : les pierres retirées de l'image arrêtaient encore le joueur. `landscape_stage.drop_cleared()`, appelé juste après `den.furnish`, retire des cases tout bloc qui n'est plus au décor.

Même commit : une chute comptée alors que le corps est passé sous le relief ne blesse plus (décision 94, provisoire). C'est un garde-fou ; la cause, un rayon du sol qui part trop bas, est demandée à `dir-creatures`.

## Ce qu'on ne fait pas

- Pas de maillage de collision par objet (trop cher, et inutile à cette échelle) ; pas de moteur physique pour le décor.
- Pas de collision pour la végétation souple.
