# Spec 029 : l’herbe du monde ouvert triée, puis cuite si la mesure le demande

Décision : [ADR 0007](../adr/0007-herbe-triee-et-cuite.md). Agent : `render-dev`, un seul à la fois, ces lots partagent les mêmes fichiers. Durées : une à deux heures par lot, estimation. Tout sous `OPEN_WORLD` ; la rive ne change pas (`shore-check` PASS à chaque lot).

**Fichiers et directions.** `world/open_cover.gd` : `dir-monde`, mais `dir-technique` vient d'y livrer T3, la prévenir. `open_shader.gd` : partagé avec M1. `open_grass.gdshaderinc` : attendu aussi par `herbe-touffes` et `rives-lacs` ; **le lot 0 passe avant eux**, ils écriront ensuite dans la fonction qu'il crée. `open_ground.gd` et `open_shade.gd` (`dir-technique`) sont lus, jamais modifiés.

**Correction de lieu (31/12/2026)** : le point `24,23784`, appelé « toundra » jusqu'ici, est de la prairie à hautes herbes ; il s'appelle désormais « plaine » (nom de `perf-open.sh` et `vue-monde.sh`), et les chiffres restent bons. La vraie toundra est à la naissance de la graine 1, `48408,27096` ; elle n'a pas encore été mesurée.

**Témoin commun.** `--grass-cook=off` rend l'image d'aujourd'hui. Lieux, graine 1, « élevé » : plaine `24,23784`, prairie `41472,25500`, forêt `44544,21000` ; plus un marais (roseaux) et une plage.

| Lot | Donne | Dépend de |
|---|---|---|
| 0. Même texte, même touffe | le majorant confirmé sur la carte ; aucune image changée | la carte |
| 1. Anneau | **en réserve** : 0,8 ms au plus en passe de mouvement depuis `394539c` [C] ; code gardé, pas branché | - |
| 2. Cuisson sans dessin | l'atlas vérifié, rien de branché | code : rien ; commit : 0 |
| 3. Tri branché | 3,5 à 4,7 ms en plaine, 3,9 à 5,2 en forêt, 1 en prairie, avant son coût [S] | 0 et 2 |
| 4. Mesure | garde ou retire le tri, décide du lot 5 | 3 |
| 5. Valeurs sans bruit | la prairie, surtout ; gain inconnu avant le lot 4 | 4 |

**À coder dès maintenant, sans attendre la carte** (dans l'arbre de l'agent, sans commit avant le verdict du lot 0) : tout le lot 2 ; le relevé de la pose ci-dessous ; les arguments `--grass-cook=off` et `check` ; l'énumération hors ligne de tous les coins. **À ne pas commencer** : le branchement du lot 3 et le lot 5.

**Conditions du producteur (26/12), pour chaque lot commité.** L'image ne change pas : mêmes films en plaine, en prairie, au marais et sur une plage, vus par le `juge`. Le coût de la pose est relevé au recentrage, à l'arrivée et en course : pas une image longue de plus, sinon on rend en gels ce qu'on gagne en images par seconde.

### Le coût de la pose : où on le relève, quand on retire

- **Où.** `open_cover.gd` tient `spent` (µs de l'image, dans `follow`) et son pire par cas (`arrival`, `recentre`, `run`), comme `open_ground.gd` tient `worst`. Le noyau est encadré par `capture_timestamp("Grass Cook")` : `--ribbon-passes` le relève alors tout seul. `ribbon_pilot.gd` (`dir-technique`, la prévenir) reçoit une colonne `grass_us` et imprime ces pires.
- **Course et recentrage** : `--ribbon=run` aux deux allures, 4 km, donc des recentrages compris (colonne `moved`). **Arrivée et voyage** : le pilote n'y compte rien ; `open_cover.gd` écrit une ligne `GRASS-COOK: arrival …` avec les quarts posés, le processeur, la carte et l'image la plus longue des deux secondes qui suivent.
- **Trois passages** : `--grass-cook=off`, tri, `off` de nouveau. L'écart entre les deux témoins est le bruit.
- **Compter les gels, pas seulement les images de plus de 33,3 ms** : la plaine est à 32,1 ms de médiane, et le tri, en abaissant tout, cacherait ses propres à-coups. Un gel : une image qui dépasse la **médiane de son passage de plus de 8 ms**.
- **Le critère, depuis le 01/01/2027 : l'image entière contre `off`**, pas la pose seule. Mêmes lieux, mêmes caps, mêmes réglages, l'un après l'autre : la **moyenne**, le **99e centile** et la **pire image**, à l'arrêt, en course et pendant un changement de taille. Une pose plus chère se garde si l'image qu'elle donne est plus courte ; l'ancienne règle (« `spent` au plus à 1 ms en course ») ne décide plus de rien, `spent` reste au journal pour trouver une cause.
- **Le lot est retiré** si, après cinq essais, un seul de ces cas reste vrai : moyenne ou 99e centile plus longs que le pire témoin `off` ; pire image (course, recentrage, arrivée, voyage, échange de grilles) plus longue que celle du pire témoin de plus de 2 ms, ou de plus que le bruit s'il est plus grand ; plus de gels que le pire témoin.
- Ces seuils sont choisis, pas mesurés. Le recentrage coûte déjà environ 12 ms à cause de SDFGI : il est dans le témoin.

## Lot 0. Même texte, même touffe

- Sortir de `vertex()` ce qui ne dépend que de la touffe : `open_tuft(...)` (couverture, hauteur, pente, vigueur, taille, sécheresse, bruits de teinte, pied). `vertex()` l'appelle. Une fonction ne peut pas écrire un `varying` (à confirmer à la compilation) : `vertex()` garde l'écriture de `open_lawn` et `open_spot`.
- `open_shader.gd` : `build_cook()` extrait cette fonction et ce qu'elle appelle, traduit les uniformes, refuse `TIME`, `wx_`, `focus`, `open_eye`. Le poids du couvert des arbres devient un argument.
- Outil neuf `godot/world/grass_cook_proof.gd` : 100 000 touffes tirées sur les cinq lieux, noyau de calcul contre vrai `vertex()` rendu dans un SubViewport (méthode de `open_tri_count.gd::_cover_map`). Hauteur en deux canaux : un demi-flottant ne suffit pas.
- **Tous les coins**, en plus des touffes : les quatre bruits de la couverture (pas 0,14, 0,62, 0,11 et 0,45) n'ont que 215², 952², 169² et 691² coins, soit 1,46 million. Hors ligne d'abord, avec toutes les façons d'arrondir, **y compris `p * 0,1031` fusionné avec le `fract` qui le suit**, absent de `hachage.py` ; puis sur la carte, sortis du vrai `vertex()`.
- **Réussite, pour le tri** : aucun coin au-dessus de son majorant ; écart ordinaire au plus à la moitié de `e` ; **zéro touffe poussée par le témoin et absente de la liste** sur les cinq lieux ; hauteur à 1 mm ; paires d'images avant et après l'extraction, écart au niveau de témoin contre témoin.
- **Seulement notés, pour le lot 5** : part des touffes au sort différent et à la teinte différente (0,06 et 0,9 % attendus). L'ancien seuil de 0,1 % ne décide plus de rien.
- Écart ordinaire plus grand que la moitié de `e` : ne pas élargir `e`, prendre pour chaque coin la plus haute de ses variantes (`precise`, `fma()`). S'il reste une oubliée : s'arrêter et revenir à l'architecte.
- Le prix du calcul au sommet est mesuré en plaine : 7,2 ms ([mesures.md](../optimisation/mesures.md)).
- Fichiers : `grass.gdshader`, `open_grass.gdshaderinc`, `open_shader.gd`, l'outil.

## Lot 1. Anneau (en réserve)

Écrit par l'agent M7 (`out/essaim/dir-monde/m7-triangles/travail/anneau-lot1/`), pas branché : une touffe hors de l'anneau ne lit plus de carte depuis `394539c`, et le tri compte déjà par portée. À reprendre seulement si le tri est retiré.

- Dans `open_cover.gd` seulement : chaque liste partagée (rang, quart) existe en huit classes, `rnd.y` au plus 1/8, 2/8… Ordre d'origine et `picks` gardés, donc même préfixe de densité. Environ 8 Mo [C].
- `_trim` (de `cover.gd`, surchargé dans `open_cover.gd` pour que la rive ne change pas) et `_trim_tile` choisissent la classe : une touffe se voit si `distance × (0,88 + 0,24 × rnd.y) < reach.w`, avec la distance du point le plus proche du quart, moins le jeu de `_trim`.
- **À-coup à éviter** : `sweep` change de classe pour presque tout son bord tous les 8 m. Étaler ; seul un quart qui a besoin de **plus** de touffes passe tout de suite.
- `set_geometry` doit atteindre les nouveaux MultiMesh.
- **Preuve** : comptage hors ligne, aucune touffe visible absente de la classe choisie, sur 200 places d'œil et les sept familles (six vivent au corps de 72 cm) ; comptes avant et après ; `--ribbon=run`, `follow` sans image plus longue qu'aujourd'hui.

## Lot 2. Cuisson sans dessin

- Neuf : `godot/world/grass_cook.gd`. Interface : `lay_out(familles)`, `cook(quarts)`, `counted(signal)`, `texture(famille)`. Personne d'autre ne touche au `RenderingDevice`.
- Deux passes : évaluer (64 touffes par groupe), puis tasser dans l'ordre de `rnd.y`, une invocation par quart. Cases vides à -1.
- Couverture majorée : le plus grand d'`open_share` pour un poids d'arbres de 0 à 1 (aux deux bouts, et à 0,5 si la part le traverse), pieds d'arbres et facteur de plage ignorés. Bruits pris par leur **majorant** (ADR 0007) : un coin à moins de `e` = 0,02 de 0 ou de 1 compte pour 1, les autres prennent `e` de plus ; 0,001 de marge sur la couverture. Le majorant ne vit que dans le noyau, jamais dans `vertex()`.
- La place d'une touffe est la même, au millimètre, dans le noyau et dans `vertex()` : au-delà, la marge de 0,001 ne suffit plus.
- Entrées par quart : case, coin, rang, seuil de densité. Sorties : numéros (`R32F`), et huit comptes, un par classe de portée.
- Compter les images entre l'envoi et le retour du compte ; jeter un compte dont la case a changé de tuile (numéro de génération).
- **Preuve** : par lieu, une tuile de chaque famille relue ; toute touffe gardée par le témoin est dans la liste, **zéro oubliée** ; excédent noté, avec la part due au majorant (au-delà de 15 % hors ceinture, plage et pieds d'arbres : revenir à l'architecte). Avant et après un recentrage : même liste. Mémoire et temps de cuisson notés.

## Lot 3. Tri branché

- `open_cover.gd` : nœud posé au coin du **quart**, barreaux partagés à transformation neutre, barreau plein à la pose, bon barreau au retour du compte, puis selon la classe. Changements étalés ; jamais d'attente quand il faut plus de touffes.
- `grass.gdshader`, sous `GRASS_COOKED` : numéro par `INSTANCE_ID` et case, place et rotation lues dans la texture de base. Tourner aussi `NORMAL` et `UV2`, que le moteur tournait. Le reste inchangé, test final compris.
- Recuire quand `open_fine_at` ou `open_shade._held` changent.
- Adapter `open_shader.gd::GRASS_TUNED` (`open_fold`), `open_tri_count.gd --tufts`.
- **Preuve** : `--grass-cook=check` sans oubliée sur les cinq lieux ; les coins du nouveau `vertex()` égaux au bit près à ceux du témoin (un autre texte peut être arrondi autrement) ; comptes sur les trois lieux ; paires d'images, écart au niveau de témoin contre témoin ; puis film en plaine, prairie, marais et plage : course de 600 m, recentrage, voyage, arrivée au chargement, changement de qualité et de taille en marche. Seuils de « Le coût de la pose » tenus. `juge` sur le film.
- Peut se couper en deux : `far` et `sweep` d'abord, le reste ensuite.

## Lot 4. Mesure (`dir-technique`, 10 minutes)

**Accord du producteur (26/12)** : sept passages au plus, par `dir-technique`, un à la fois, sur l'arbre du lot, une fois le tri branché et son image tenue : plaine et prairie avec et sans tri (quatre), puis trois en course. **Le tri n'entre pas dans la branche sans ces chiffres.** Il est retiré sous 2 ms rendues en plaine, ou si la course montre un gel de plus de 50 ms dû à sa pose ; les seuils plus fins de « Le coût de la pose » restent ceux que le lot vise. Les trois variantes d'essai en prairie, ci-dessous, ne sont pas comprises dans ces sept passages.

- Plaine et prairie (forêt si le temps le permet) : `--grass-cook=off` puis tri, par passe. **Moins de 2 ms rendues en plaine : retirer le tri.**
- Prairie, tri branché, trois variantes d'essai : sommet écrasé en tête, écrasé à la fin, et sommet complet avec les cartes lues mais les bruits remplacés par une constante. La première paire donne le calcul restant, la troisième la part des bruits.
- **Faire le lot 5 si le calcul restant dépasse 4 ms quelque part et que les cartes en font au moins la moitié.** S'il dépasse 4 ms mais tient aux bruits, revenir à l'architecte : il faudrait changer l'image une fois, et c'est au producteur d'en décider. Sinon, s'arrêter là.

## Lot 5. Valeurs sans bruit

- **Aucune valeur issue d'un bruit n'est cuite** : les bruits de couverture, de sécheresse et de teinte restent au sommet. Tout cuire changerait la teinte de 0,9 % des touffes [provisoire] : contraire à la première condition du producteur.
- À cuire, environ 32 octets par touffe : hauteur et entrées de la couverture (part du relief, `lawn.x`, `lawn.w`) en flottants entiers ; pente, vigueur, taille, entrées de la sécheresse, terre et chaume du pied en demi-flottants.
- Restent lus au sommet : couvert des arbres, pieds d'arbres, côte, traces, flaques, vent. Rien à recuire en marchant, aucun écart voulu.
- Cuire des grandeurs, pas la teinte finale : la formule de couleur reste au sommet, en un seul exemplaire.
- **Preuve** : à travers l'atlas, hauteur à 1 mm, teinte à 1/255, sort identique sur les cinq lieux hors touffes à moins de 0,001 du seuil ; paires au niveau de témoin contre témoin ; film en forêt en traversant la ceinture ; neige et pluie avec `--weather=` ; mémoire vidéo en « élevé » et en « ultra ».

## Hors de ces lots

Touffes hors champ ou cachées par le relief (0,6 à 1,2 M selon le lieu) : un tri à chaque image et la profondeur de l'image d'avant. Pas avant la mesure du lot 5.
