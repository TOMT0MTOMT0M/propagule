# Spec 029 : l’herbe du monde ouvert triée puis cuite, en six lots

Décision : [ADR 0007](../adr/0007-herbe-triee-et-cuite.md). Agent : `render-dev`, un seul à la fois, ces lots partagent les mêmes fichiers. Durées : une à deux heures par lot, estimation. Tout sous `OPEN_WORLD` ; la rive ne change pas (`shore-check` PASS à chaque lot).

**Fichiers et directions.** `world/open_cover.gd` : `dir-monde`, mais `dir-technique` vient d'y livrer T3, la prévenir. `open_shader.gd` : partagé avec M1. `open_grass.gdshaderinc` : attendu aussi par `herbe-touffes` et `rives-lacs` ; **le lot 0 passe avant eux**, ils écriront ensuite dans la fonction qu'il crée. `open_ground.gd` et `open_shade.gd` (`dir-technique`) sont lus, jamais modifiés.

**Témoin commun.** `--grass-cook=off` rend l'image d'aujourd'hui. Lieux, graine 1, « élevé » : toundra `24,23784`, prairie `41472,25500`, forêt `44544,21000` ; plus un marais (roseaux) et une plage.

| Lot | Donne | Dépend de |
|---|---|---|
| 0. Même texte, même touffe | la réponse qui décide de tout ; aucune image changée | rien |
| 1. Anneau | environ 1,1 M de triangles de moins, partout [C] | rien |
| 2. Cuisson sans dessin | l'atlas vérifié, rien de branché | 0 |
| 3. Tri branché | 2,8 M de moins en toundra, 3,0 en forêt, 0,6 en prairie, après le lot 1 [C] | 1 et 2 |
| 4. Mesure | décide du lot 5 | 3 |
| 5. Valeurs cuites | 2 à 3 ms en toundra et en forêt, davantage en prairie [S] | 4 |

**Conditions du producteur (26/12), pour chaque lot commité.** L'image ne change pas : mêmes films en toundra, en prairie, au marais et sur une plage, vus par le `juge`. Le coût de la pose est relevé au recentrage, à l'arrivée et en course : pas une image longue de plus, sinon on rend en gels ce qu'on gagne en images par seconde.

## Lot 0. Même texte, même touffe

- Sortir de `vertex()` ce qui ne dépend que de la touffe : `open_tuft(...)` (couverture, hauteur, pente, vigueur, taille, sécheresse, bruits de teinte, pied). `vertex()` l'appelle. Une fonction ne peut pas écrire un `varying` (à confirmer à la compilation) : `vertex()` garde l'écriture de `open_lawn` et `open_spot`.
- `open_shader.gd` : `build_cook()` extrait cette fonction et ce qu'elle appelle, traduit les uniformes, refuse `TIME`, `wx_`, `focus`, `open_eye`. Le poids du couvert des arbres devient un argument.
- Outil neuf `godot/world/grass_cook_proof.gd` : 100 000 touffes tirées sur les cinq lieux, noyau de calcul contre vrai `vertex()` rendu dans un SubViewport (méthode de `open_tri_count.gd::_cover_map`). Hauteur en deux canaux : un demi-flottant ne suffit pas.
- **Réussite** : au plus 0,1 % de touffes au sort différent, hauteur à 1 mm, teinte à 1/255 ; paires d'images identiques au bruit près.
- **À demander à `dir-technique`** (un de ses trois passages) : toundra avec le brin écrasé en tête de `vertex()`, puis avec tout le calcul et le brin écrasé à la fin. L'écart est le prix du calcul.
- Échec : essayer `precise` sur le hachage, puis s'arrêter et revenir à l'architecte.
- Fichiers : `grass.gdshader`, `open_grass.gdshaderinc`, `open_shader.gd`, l'outil.

## Lot 1. Anneau

- Dans `open_cover.gd` seulement : chaque liste partagée (rang, quart) existe en huit classes, `rnd.y` au plus 1/8, 2/8… Ordre d'origine et `picks` gardés, donc même préfixe de densité. Environ 8 Mo [C].
- `_trim` (de `cover.gd`, surchargé dans `open_cover.gd` pour que la rive ne change pas) et `_trim_tile` choisissent la classe : une touffe se voit si `distance × (0,88 + 0,24 × rnd.y) < reach.w`, avec la distance du point le plus proche du quart, moins le jeu de `_trim`.
- **À-coup à éviter** : `sweep` change de classe pour presque tout son bord tous les 8 m. Étaler ; seul un quart qui a besoin de **plus** de touffes passe tout de suite.
- `set_geometry` doit atteindre les nouveaux MultiMesh.
- **Preuve** : comptage hors ligne, aucune touffe visible absente de la classe choisie, sur 200 places d'œil et les sept familles (six vivent au corps de 72 cm) ; comptes avant et après ; `--ribbon=run`, `follow` sans image plus longue qu'aujourd'hui.
- S'il est branché avec `lean` de `1-lectures.patch`, mesurer les deux ensemble.

## Lot 2. Cuisson sans dessin

- Neuf : `godot/world/grass_cook.gd`. Interface : `lay_out(familles)`, `cook(quarts)`, `counted(signal)`, `texture(famille)`. Personne d'autre ne touche au `RenderingDevice`.
- Deux passes : évaluer (64 touffes par groupe), puis tasser dans l'ordre de `rnd.y`, une invocation par quart. Cases vides à -1.
- Couverture majorée : le plus grand d'`open_share` pour un poids d'arbres de 0 à 1 (aux deux bouts, et à 0,5 si la part le traverse), pieds d'arbres ignorés, marge 0,02.
- Entrées par quart : case, coin, rang, seuil de densité. Sorties : numéros (`R32F`), et huit comptes, un par classe de portée.
- Compter les images entre l'envoi et le retour du compte ; jeter un compte dont la case a changé de tuile (numéro de génération).
- **Preuve** : par lieu, une tuile de chaque famille relue ; toute touffe gardée par le témoin est dans la liste ; excédent noté (attendu sous 5 % hors ceinture et pieds d'arbres). Avant et après un recentrage : même liste. Mémoire et temps de cuisson notés.

## Lot 3. Tri branché

- `open_cover.gd` : nœud posé au coin du **quart**, barreaux partagés à transformation neutre, barreau plein à la pose, bon barreau au retour du compte, puis selon la classe. Changements étalés ; jamais d'attente quand il faut plus de touffes.
- `grass.gdshader`, sous `GRASS_COOKED` : numéro par `INSTANCE_ID` et case, place et rotation lues dans la texture de base. Tourner aussi `NORMAL` et `UV2`, que le moteur tournait. Le reste inchangé, test final compris.
- Recuire quand `open_fine_at` ou `open_shade._held` changent.
- Adapter `open_shader.gd::GRASS_TUNED` (`open_fold`), `open_tri_count.gd --tufts`.
- **Preuve** : comptes sur les trois lieux ; paires d'images, écart au niveau de témoin contre témoin ; puis film : course de 600 m, recentrage, voyage, arrivée au chargement, changement de qualité et de taille en marche. Aucune image longue de plus en `--ribbon=run`. `juge` sur le film.
- Peut se couper en deux : `far` et `sweep` d'abord, le reste ensuite.

## Lot 4. Mesure (`dir-technique`, 10 minutes)

Toundra, prairie, forêt : temps de carte de l'herbe, par passe. **Faire le lot 5 si l'herbe dépasse encore 4 ms quelque part.** Sinon, s'arrêter là : c'est la version la plus simple qui tient.

## Lot 5. Valeurs cuites

- D'abord, commit à part : pieds d'arbres ignorés au-delà de 86 m. Montrer la paire d'images ; petit écart voulu.
- Atlas de 24 octets par touffe : `RGBA32F` (hauteur ; pente en 2 × 12 bits ; vigueur et taille en 2 × 12 ; sécheresse et deux bruits en 3 × 8) et `RGBA16F` (terre et chaume du pied, numéro de touffe). Un flottant porte 24 bits entiers exacts : pas de réinterprétation de bits.
- Cuire des grandeurs, pas la teinte finale : la formule de couleur reste au sommet, en un seul exemplaire.
- Ceinture de 66 à 86 m, pays boisé : recuire tous les 25 cm de marche.
- **Preuve** : celle du lot 0 à travers l'atlas, puis film en forêt en traversant la ceinture ; neige et pluie avec `--weather=` ; mémoire vidéo en « élevé » et en « ultra ».

## Hors de ces lots

Touffes hors champ ou cachées par le relief (0,6 à 1,2 M selon le lieu) : un tri à chaque image et la profondeur de l'image d'avant. Pas avant la mesure du lot 5.
