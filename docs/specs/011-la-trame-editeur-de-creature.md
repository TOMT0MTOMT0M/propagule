# 011 — La Trame : composer sa première créature

**Statut :** règles écrites (voir [la page](../systemes/la-trame.md)), écran en cours, 22/12/2026. Demande de Tom du même jour (décisions 66 à 69). Toutes les valeurs : provisoires, à régler en jouant.
**Sources :** spec 005 (corps calculé), spec 008 (passage, héritage), spec 010 (organes hérités), `godot/editor/kyste.gd` (éditeur de cellule), `docs/propositions/corps-et-competences.md`.
**Partage :** écran, règles, prix et textes à `dir-jeu` ; recette, capacités, fabrication du corps et animation de construction à `dir-creatures` ; pont à `dir-technique`. Détail en fin de document.

## But

Entre l'Étiage et la première inspiration, le joueur compose le corps qui va sortir de l'eau. La cellule qu'il a jouée pèse sur ce corps, mais ne le décide pas : il choisit son régime, où il pose la bouche, où il pose les yeux, sa charpente, et chacun de ces choix change une règle qu'il sentira sur la rive dès la première minute.

## Ce qui rend cet écran à nous

- **Pas de catalogue de pièces.** On ne prend rien dans une palette. On agit sur un corps vivant, déjà entier : on fait glisser un point de sens le long de la peau, on tire sur une proportion, et le corps se recalcule (os, muscles, peau) sous la main.
- **Aucune statistique attachée à une pièce.** Les chiffres viennent de la géométrie : le champ de vision se mesure d'après la place réelle des yeux sur la tête, la portée de la bouche d'après le cou et la hauteur des épaules. Deux corps différents donnent deux résultats différents pour le même geste.
- **La monnaie est l'étoffe**, celle de la cellule : ce qu'on a mangé dans l'eau est ce dont on se bâtit.
- **Vocabulaire :** la Trame (l'écran), les lignes de trame (lignes de la peau où un sens peut se poser), les penchants (ce que la cellule a laissé). Aucun nom, écran ni pièce repris d'un autre jeu.

## Où cela se place

1. Quatrième palier, Étiage court (15 s), comme aujourd'hui.
2. **La Trame s'ouvre** dans l'eau qui baisse : la cellule se voit au centre, son contour devient l'ébauche du tronc.
3. Le joueur compose (pas de limite de temps, rien ne menace).
4. Il maintient « agir » 3 s : première inspiration. **Le corps se construit** pendant ce geste (voir « Construction »), puis la vue passe à la rive.

« Garder le corps hérité » est toujours possible d'un seul bouton : on peut sortir de l'eau en dix secondes. À la reprise d'une partie déjà sur la rive, la Trame ne se rouvre pas. Les corps suivants viennent de la couvée (décision 42), pas de la Trame.

## Ce que la cellule impose

| De la cellule | Sur la créature | Modifiable ? |
|---|---|---|
| Étoffe amassée (palier, surcroît, réserves au moment de l'Étiage) | Budget d'étoffe : 100 % de base, jusqu'à 130 % | non |
| Lieu de naissance | Milieu de départ, prix et penchants de certains choix (le lieu ne change pas le corps lui-même) | non |
| Livrée et pigment | Teinte de base de la peau | oui, gratuit |

## Ce que la cellule offre : les penchants

Un penchant rend un choix gratuit ou moins cher ; aller contre lui reste permis, au prix fort.

| Vécu de la cellule | Penchant |
|---|---|
| Trait le plus marqué de la forme (réserves, métabolisme, allongement, sinon rien) | Charpente héritée gratuite : dalle, échasses, chapelet ou éventail (`families::heir`, inchangé) |
| Part de proies vivantes dans ce qu'elle a mangé (compteurs de la spec 004) : moins de 25 %, ou plus | Régime brouteur offert, ou régime mêle-tout offert |
| Battant (nage) | Membres : première paire en plus à moitié prix |
| Cornue (digestion) | Bouche : taille sans surcoût d'entretien |
| Grenier (réserves) | Torse : réserves + 10 % sans prix |
| Braise (lueur) | Yeux : vision de nuit + 15 % sans prix |
| Tempérament joué (fuites, charges, affûts comptés par la règle) | Un sens offert : ouïe pour qui a fui, flair pour qui a cherché, yeux en avant pour qui a chargé |

Les organes hérités de la spec 010 (antennes, branchies, bulbes, leurre) restent posés d'office ; ils deviennent déplaçables le long de leur ligne, sans effet de règle dans cette spec.

## Ce que le joueur choisit

Quatre gestes, dans l'ordre qu'il veut. Chaque geste montre son prix en étoffe et son effet en pourcentages, par rapport au corps hérité.

### 1. Charpente

- Plan de corps : les quatre existants. L'hérité est gratuit, un autre coûte 20 % d'étoffe.
- Trois proportions à tirer, bornées par plan : longueur du tronc, longueur des membres, envergure des voiles (si le plan en porte).
- Les capacités se recalculent à chaque geste (`Capabilities::of`) : course, saut, nage, vol, masse, coût au repos. Quand une capacité manque de peu, la phrase « pourquoi » chiffrée s'affiche : « Il manque 18 % de voile pour voler ».

### 2. Bouche

On la fait glisser sur la ligne médiane de la tête, du dessous du menton au bout du museau, et on règle sa taille.

| Réglage | Ce que cela change dans la règle |
|---|---|
| Place : **basse** (sous la tête) | Manger et boire sans baisser la tête : la vue reste entière pendant qu'on mange. Portée courte : il faut être sur la plante |
| Place : **en avant** (bout du museau) | Portée de bouche plus longue (atteint la plante de plus loin, et les branches basses). Tête baissée pour boire : champ de vision réduit de moitié pendant ce temps |
| Taille : petite → grande | Bouchées plus grosses : une plante se mange de 30 % plus lentement à 40 % plus vite. Une grande bouche ouvre les tubercules et les coquilles ; elle alourdit la tête (masse, donc course et vol, par le calcul du corps) |

La portée n'est pas un chiffre de la table : elle se mesure sur le corps (longueur du cou, hauteur des épaules, place de la bouche).

### 3. Yeux

On fait glisser la paire d'yeux sur les lignes de trame de la tête : d'avant en arrière, et de bas en haut. On règle leur taille, et on peut ajouter une seconde paire.

| Réglage | Ce que cela change dans la règle |
|---|---|
| **Sur les côtés** | Champ large (jusqu'à 320°) : le danger est vu presque partout, donc signalé plus tôt. Peu de recouvrement : les distances se jugent mal, la nourriture se repère de moins loin (− 25 %) |
| **Vers l'avant** | Champ étroit (environ 170°, dont une centaine vue par les deux yeux) : nourriture, gîte et proies repérés de plus loin (+ 40 %), réception des sauts plus sûre. Derrière soi, on ne voit rien : seul l'ouïe prévient |
| **Hauts sur la tête** | On voit par-dessus l'herbe haute, et à fleur d'eau en nageant. Angle mort sous le museau : la nourriture au sol se repère de moins loin |
| Taille : petite → grande | Portée de vue la nuit de − 30 % à + 60 %. De grands yeux coûtent à nourrir (faim + 4 %) |
| Seconde paire | Comble l'angle mort de la première. Étoffe et entretien en plus |

Le champ de vision se calcule : union des cônes de chaque œil, masqués par la tête. Le recouvrement est la part vue par deux yeux.

**Justice (décision 44).** Un danger s'annonce toujours 1,5 s avant de frapper, quel que soit le corps. Les yeux changent ce qui vient AVANT : la marque de danger au bord de l'écran apparaît dès que la bête est dans le champ et à portée de vue ; hors du champ, elle n'apparaît qu'à portée d'ouïe. Voir loin, c'est avoir le temps de choisir ; voir peu, c'est n'avoir que le temps de fuir.

### 4. Régime

| Régime | Ce que cela change dans la règle |
|---|---|
| **Brouteur** (herbivore) | Les trois sortes de plantes nourrissent 30 % de plus. Ne digère ni œufs, ni petites proies, ni charogne. Boyaux longs : masse + 6 %, faim plus lente (− 10 %) |
| **Mêle-tout** (omnivore) | Plantes : − 20 %. Peut manger œufs, petites proies et charogne (spec 012 : ce que la partie a tiré sur ce site). La charogne expose à la maladie (règle `risk_rot` de `core_sim/src/vitals.rs`) |

Le régime de chasse viendra quand la rive portera des proies à poursuivre (spec 013) : il n'est pas montré avant.

Le régime règle aussi la forme de la bouche (meule large ou pince), dessinée par `dir-creatures`, sans autre effet.

### Plus tard, sur le même principe

Ouïe (pavillons : portée et direction du danger hors du champ), flair (narines ou antennes : nourriture sentie de loin, lié à l'odeur portée par le vent), griffes, cuirasse, queue. Ils auront leur ligne de trame ; les penchants qui les offrent attendent ce lot.

## Prix

Le budget s'affiche en pourcentage d'étoffe restante. Le corps hérité, sans rien changer, coûte 60 % : il reste toujours de quoi choisir.

| Choix | Étoffe | Entretien (faim par heure de jeu) |
|---|---|---|
| Autre plan de corps que l'hérité | 20 % | — |
| Proportion tirée | 1 % par 5 % d'écart | par la masse |
| Bouche déplacée | 0 % | — |
| Bouche agrandie | jusqu'à 8 % | jusqu'à + 3 % |
| Yeux déplacés | 0 % | — |
| Yeux agrandis | jusqu'à 10 % | jusqu'à + 4 % |
| Seconde paire d'yeux | 12 % | + 3 % |
| Régime contre le penchant | 10 % | — |

Placer est gratuit : c'est le cœur de l'écran. Grossir, ajouter et contredire la cellule se paient. L'étoffe non dépensée devient des réserves au départ (jusqu'à + 15 %).

## L'écran

- Style « Membrane ». Le corps au centre, vivant (il respire, tourne la tête vers le point qu'on déplace), dans l'eau de l'Étiage. À gauche, les quatre gestes ; à droite, les barres de traits en pourcentages (`editor/trait_bars.gd`, repris du Kyste) ; en bas, l'étoffe restante et « Inspirer ».
- Les lignes de trame ne s'allument que pendant le geste concerné. Le champ de vision se dessine au sol autour du corps (jaune : vu ; rien : angle mort), la portée de la bouche par un arc devant le museau.
- Chaque barre dit l'écart avec le corps hérité : « Course + 12 % », « Vue de nuit − 30 % ». Rouge-orangé seulement pour un manque dangereux (ne tient pas la nuit, ne nage pas) ; jaune pour l'objectif.
- Un seul texte par geste, court, au tutoiement, qui dit la conséquence et non le chiffre : « Des yeux sur les côtés : tu la verras venir, tu jugeras mal ton saut. »

### Commandes (toutes réassignables par `ui/bindings.gd`)

| Geste | Clavier et souris | Manette |
|---|---|---|
| Changer de geste | A / E, ou clic sur l'onglet | gâchettes hautes |
| Déplacer un point sur sa ligne | glisser, ou ZQSD | stick gauche |
| Régler une taille ou une proportion | molette, ou flèches gauche et droite | croix gauche et droite |
| Tourner le corps | clic droit maintenu | stick droit |
| Revenir au corps hérité | R | X |
| Inspirer (maintenir 3 s) | agir | X maintenu, comme sur la rive |

## Construction

Pendant l'inspiration tenue : le contour de la cellule s'étire, les os se déposent le long de la trame, les muscles s'y enroulent, la peau se referme, les yeux s'ouvrent. Six secondes environ, calculée sur le vrai corps (pas un film), abrégée si on relâche puis reprend. Elle appartient à `dir-creatures`.

## Son

Prêt chez `dir-son` : `godot/audio/trame/trame_sound.gd` (un nœud à ajouter à l'écran). `open()` et `close()` à l'ouverture et à la fermeture ; `gesture(kind, cost)` à chaque geste (`&"diet"`, `&"mouth"`, `&"eyes"`, `&"frame"` ; `cost` de 0 à 1 = prix en étoffe rapporté au budget) ; `refuse()` quand le corps est trop cher. L'animation de construction (`dir-creatures`) appelle `stage_started`, `stage`, `stage_finished`, `bone_set`, `part_set` sur le même nœud. À l'étape `breath`, le nœud émet `breath_wanted` : le relier à la première inspiration de l'ambiance, sans rappeler `first_breath()` ailleurs pour cette sortie de l'eau.

## Données et règles

- **Choix** : une petite structure d'entiers, `TrameChoices` (plan, trois proportions, bouche : place et taille, yeux : place, taille, paires, régime), une trentaine d'octets. Une place est la coordonnée de recette (segment, attache, angle) du point choisi sur une ligne de trame, renvoyée telle quelle. Les choix ne sont qu'une entrée de `compose` ; on peut les garder pour rouvrir l'écran, mais aucune règle ne les lit.
- **Composition** : fonction pure `compose(cellule, choix) -> recette`, en entiers, dans `creature_mesh`, à côté de `families::heir`, qui devient le cas « aucun choix ». Le lieu n'y entre pas : il ne sert qu'aux penchants et aux prix, côté règles.
- **Recette, format 3** : bouche, yeux et régime sont écrits dans la recette (les formats 1 et 2 se lisent toujours). **La recette seule suffit** à refaire le corps et ses sens : c'est elle qu'on sauvegarde, qu'on transmet aux petits et, plus tard, au réseau.
- **Sens** : un groupe `senses` de plus dans `Capabilities`, mesuré en entiers sur la pose de repos (capsules de `Layout`), pas sur le maillage : le masquage par le corps est celui des capsules, un peu plus grossier que la peau, mais identique au bit près. Champs : `field_deg`, `overlap_deg`, `blind_rear`, `eye_height_mm`, `night_pm` (portée de vue la nuit, en millièmes de la portée de jour), `mouth_reach_mm`, `bite_pm` (masse d'une bouchée, en millièmes de la masse du corps), `head_down` (faut-il baisser la tête pour manger), `diet`.
- **Prix** : `price(cellule, site, choix) -> étoffe` et budget, en Rust, dans `core_sim`. Le serveur refuse un corps trop cher : commande `Compose(choix)`, comme toute commande.
- **Rive** (`core_sim::shore`) : la configuration reçoit `senses`. Changent : rayon de `plant_near` (portée), bouchées par plante, valeur des nourritures selon le régime, nourritures permises, apparition de la marque de danger (champ et portée de vue, jour et nuit, herbe haute), portée de repérage de la nourriture et du gîte, champ réduit tête baissée.
- La chasseuse et les autres bêtes passent par le même calcul de sens.

## Partage

| Qui | Quoi |
|---|---|
| `dir-jeu` | Cette spec ; l'écran (`godot/editor/trame*.gd`) ; penchants, prix, effets des sens et du régime dans `core_sim` ; textes ; guide ; sauvegarde des choix ; marque de danger selon la vue |
| `dir-creatures` | `TrameChoices` et `compose` (`creature_mesh`), recette au format 3 et groupe `senses` (`creature_core`) ; bouche et yeux placés sur le maillage ; corps d'aperçu recalculé en direct ; lignes de trame : polylignes en mètres dans le repère du corps, chaque point portant sa coordonnée de recette ; animation de construction |
| `dir-technique` | Pont : `CreatureBody.compose(cellule, choix)` rendant recette, capacités, sens et prix ; `ShoreSim` configuré par les sens ; commande `Compose` |

Contrat entre `dir-jeu` et `dir-creatures` : l'écran n'envoie que des `TrameChoices` et ne lit que des capacités, des sens, un prix et des lignes de trame. Il ne touche jamais au maillage.

## Tranches

1. **Régime, bouche, yeux** sur la charpente héritée, avec leurs règles sur la rive. C'est la demande de Tom : à livrer d'abord.
2. Charpente : plan et proportions, phrase « pourquoi ».
3. Construction animée complète (la tranche 1 se contente d'un fondu du corps).
4. Ouïe, flair, puis griffes, cuirasse, queue.

## Fini quand (tranche 1)

1. Deux corps composés sur la même cellule, yeux de côté et yeux en avant : sur la même graine, la marque de danger n'apparaît pas au même moment, et un test Rust le montre.
2. Un brouteur et un mêle-tout ne tirent pas la même énergie de la même plante ; le mêle-tout mange ce que le brouteur refuse (test).
3. Bouche basse : la vue reste entière en mangeant ; bouche en avant : portée plus longue (test).
4. Même cellule, mêmes choix : même recette et mêmes sens, octet pour octet ; la recette relue redonne les mêmes sens sans les choix (tests de déterminisme).
5. L'écran se joue entièrement au clavier, à la souris et à la manette ; touches réassignées respectées.
6. Captures de l'écran à chaque geste, jugées (boucle de qualité) ; rien n'y rappelle un autre jeu.
7. « Garder le corps hérité » sort de l'eau en moins de dix secondes.

## Hors de cette spec

Régime de chasse, partenaire et couvée (décision 42), retouche du corps après la sortie de l'eau, effet de règle des organes hérités, maîtrise (spec 005).

## Tranche 1, part de `dir-creatures` écrite (22/12/2026, commit 099b909)

- En Rust : `Capabilities.senses`, `creature_mesh::compose(&CellRecipe, &TrameChoices)`, `TrameChoices { diet, mouth: Option<Place>, mouth_size, eyes: Option<Place>, eyes_size, eye_pairs }` sur 32 octets (tailles en pour cent de l'hérité : bouche 60 à 160, yeux 80 à 130 depuis la spec 047, décision 322 ; une ou deux paires), `Diet { Grazer, Omnivore }`, `trame_lines(&Recipe)` avec `LineKind { Dorsal, Crown, Flank, Ventral }`.
- Le brouteur pèse déjà + 6 % dans `mass_g` : `core_sim` ne le recompte pas. `diet: None` = règles d'avant.
- `mouth_reach_mm` se mesure depuis l'épaule, pas depuis le pied : la règle de portée (`plant_near`) ajoute la position de l'épaule.
- Valeurs de départ (champ / recouvrement / aveugle arrière en degrés, hauteur d'œil en mm, nuit en millièmes, portée en mm, bouchée en millièmes) : éventail 291 / 27 / 69, 472, 507, 351, 24 ; chasseuse 213 / 45 / 147, 641, 418, 275, 9. Tous les corps hérités ont `head_down` vrai : la bouche basse est donc un vrai gain à choisir.
- Yeux en avant : le calcul rendait 189 à 225° ; demandé à `dir-creatures` de resserrer vers 170° pour que le contraste avec des yeux de côté (près de 300°) se sente en jeu.
- Pas encore fait chez `dir-creatures` : forme de bouche selon le régime, bouche basse et seconde paire d'yeux dans la peau, animation de construction. Pont : à reconstruire (`pont.md`).
- Reste chez `dir-jeu` pour la tranche 1 : `price()` et penchants dans `core_sim`, effets des sens et du régime dans `core_sim::shore`, l'écran `godot/editor/trame*.gd`, la sauvegarde.

## Finitions des règles, écrit le 22/12

Dans `crates/core_sim` (`src/trame.rs`, `src/shore.rs`). Ces prix remplacent ceux du tableau « Prix ».

- **Prix** : bouche agrandie jusqu'à 16, yeux agrandis jusqu'à 18 (9 sur un site sombre), seconde paire 18, régime contraire 16. Corps hérité 60, budget de 100 à 130 : inchangés. Sur quatre choix forts, un budget de 100 en paie deux, 120 en paie trois, 130 les paie tous (128 en tout). Un choix à moitié poussé coûte moitié prix.
- **Étoffe non dépensée** : `trame::spare(budget, price)` rend de 0 à 15 (15 dès 40 d'étoffe de reste) ; `Shore::stock(spare)` ajoute ce pour cent d'une réserve pleine à la faim et à la soif du départ. Premier matin seulement ; le redire ne rajoute rien.
- **Yeux hauts** : la règle existait (`Shore::look`) ; un test la garde. Des yeux au-dessus de l'herbe voient la Coureuse à pleine portée ; en dessous, pas au-delà de 12 m.

**Manque** : pont pour `spare` et `stock` ; prix recopiés dans `godot/editor/trame_rules.gd` (repli sans pont) à remettre au pas ; l'œil à fleur d'eau en nageant et l'angle mort sous le museau ; les prix de la charpente (tranche 2) devront entrer dans le même réglage.
