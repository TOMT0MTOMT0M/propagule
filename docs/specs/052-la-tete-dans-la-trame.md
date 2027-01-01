# 052. Choisir sa tête dans La Trame

État : **acceptée** par `dir-jeu` (1/01/2027), **écrite**, pas encore essayée sur l'état réuni avec les plaies : voir [la page](../systemes/la-trame.md), « Choisir sa tête ». C'est la part d'écran de la règle 4 de la [spec 047](047-un-crane-pour-les-corps-de-depart.md), dans le lot commun des bêtes (décisions 318 et 327). Décision provisoire 328. **[P]** : à régler en voyant l'image.

## But

L'Éventail aura une vraie tête. Le joueur doit la voir comme un choix, et en essayer une autre, dès que cette tête entre dans le jeu, pas un lot plus tard.

## Ce qui est aujourd'hui

- L'écran ne connaît que trois gestes sur le visage : régime, bouche, yeux.
- Le pont du lot 047 lit et rend déjà une clé `head` : 0, la tête héritée ; 1 à 9, les têtes de brouteur ; 10 à 17, celles de mêle-tout. `compose` refuse une tête qui ne va pas avec le régime, et rend `head` à 0 pour un corps sans crâne.

## Règles

1. **Un onglet « Tête »**, entre « Régime » et « Bouche ». Il n'existe que si le corps hérité a un crâne. Les corps qui n'en ont pas encore gardent leurs trois onglets, sans bouton mort.
2. **« Héritée », puis les têtes du régime choisi**, et elles seules : neuf pour un brouteur, sept pour un mêle-tout (la roussette n'est pas proposée : c'est déjà la tête de la lignée). Le choix se fait par pas, « ‹ » et « › », et fait le tour. Le nom du type est entre les deux. Une liste de dix boutons ne tient pas dans le panneau.
3. **Un nom d'animal réel** : lièvre, marmotte, gerbille, cheval de trait, cheval de course, bélier, élan, gazelle, bœuf ; chat, ours, hyène, blaireau, loup, lévrier, roussette, varan. On lit « Tête de lièvre ». Le mot dit la forme du crâne, pas l'espèce.
4. **Changer de régime ramène à « Héritée »**, dans le même choix : jamais deux envois, jamais un corps refusé entre les deux. Si une tête avait été choisie, une phrase le dit : « Nouveau régime : tu retrouves la tête de ta lignée. » Chaque régime retient sa tête : y revenir la rend, même après en avoir choisi une autre sous le second.
5. **Gratuit, sans faim en plus** [P]. Dans les règles, la tête ne change que les yeux, donc la vue, et la plus grande bouche possible (règle 6) ; ni la masse, ni la portée de la bouche. C'est surtout un choix d'apparence. Les mesures de droite disent l'écart. Un prix viendra si un type s'avère toujours meilleur.
6. **Ce qu'on paie se voit.** Une bouche agrandie que la nouvelle tête ne peut pas montrer ne se paie pas : la taille offerte s'arrête à ce que ce crâne porte, et les sens lisent le même nombre. Si le choix de la tête réduit une bouche déjà agrandie, le prix baisse d'autant.
7. **Une place déjà choisie ne se perd pas en silence.** Si la bouche ou la seconde paire d'yeux ne tient pas sur le nouveau crâne, elle revient à sa place héritée, et une phrase le dit. **Feuilleter ne fait rien perdre**, ni de tête en tête, ni d'un régime à l'autre : chaque pas part de ce que le joueur avait réglé avant le premier, donc une tête plus large rend ce qu'une tête étroite avait réduit.
   **Changer de tête ne se refuse jamais pour un prix** (décision de `dir-creatures`, 1/01/2027). La bouche rendue s'arrête à ce que l'étoffe permet, et une phrase le dit ; la grande taille reste retenue, et revient à un pas de tête ou de régime suivant, quand il y a de la place. Un régime peut encore être refusé, pour son propre prix : le bouton dit ce que l'appui coûte vraiment, bouche rendue comprise.
8. **Manette, clavier, souris** : les mêmes gestes que les tailles. L'image suit en moins de 50 ms par pas ; sinon, le corps se refait 0,2 s après le dernier pas.

9. **La tête est le sujet de l'image** dans son onglet : cadrage de profil sur elle seule. Sous son nom, la plus grande bouche qu'elle porte ; à droite, l'écart avec la tête héritée du même régime.

## Limites connues

Des crânes proches, à reprendre par `dir-creatures` avec les oreilles et les cornes : bélier et bœuf, loup et blaireau, loup et gazelle, lièvre et bélier. La tête de varan est ronde et courte, alors qu'un varan a la tête longue et plate.

## Hors périmètre

Oreilles et crêtes (étape 3 du lot commun) : un onglet à elles, quand leurs octets existent. L'organe hérité montré en grand (étape 4). Les trois autres corps de départ : ils gagnent l'onglet le jour où ils ont un crâne, sans rien changer ici. Le prix des yeux : fait dans la 047.

## Qui et où

Un `hud-dev`, **après** la part d'écran de la 047, sur la même branche : `trame_face_panel.gd`, `trame.gd`, `trame_words.gd`, `trame_rules.gd`, `trame_hints.gd`, `trame_proof.gd`, page `docs/systemes/la-trame.md`. Il ne touche à rien d'autre. La règle 6 demande à `dir-creatures` un plafond de bouche par type, lu par le pont.

## Preuves de fin

- `trame_proof`, sans fenêtre, cas `head` : les dix pas d'un brouteur et les huit d'un mêle-tout font le tour, chacun donne un corps accepté ; changer de régime avec une tête choisie, puis revenir ; garder le corps, le rouvrir, même tête ; un corps sans crâne n'a pas l'onglet ; prix et faim inchangés par la tête.
- Un essai à l'envers par règle : la règle défaite, la preuve échoue.
- Images de l'Éventail, « élevé », 1080p : héritée, lièvre, bélier, loup ; puis le `juge`, sans étiquette : quel animal est-ce ?
- Entre dans la même ronde que la tête de l'Éventail.
