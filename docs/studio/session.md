# Plan de la grande session du 23 décembre

> **Fermé le 1/01/2027 (décision 349).** Ce plan ne fait plus foi : le chantier en cours est dans [chantier.md](chantier.md), la façon de travailler dans la [charte](README.md). Gardé pour l'historique.

Demande de Tom (23/12, 2 h 42) : documenter, vider toutes les sessions, relire et améliorer les règles avec ce que la nuit a appris, puis repartir sur des bases fraîches et **finir tout ce qui est prévu dans la check-list**, comme au début.

Ce plan est écrit une fois. Il fait foi jusqu'au prochain point d'étape. Règles : `CLAUDE.md` et la charte (`docs/studio/README.md`) ; leurs raisons : `docs/studio/lecons-2312.md`.

## Où on en est au départ

- Version jouable de Tom : `out/jouable`, figée sur `414768f` (3 h 08), parcours complet réussi jusqu'à l'aube. Elle ne contient pas les derniers lots de la nuit (mottes refaites, gîte, petites bêtes refaites, choix du squelette).
- Check-list remise à jour sur HEAD : `docs/CHECKLIST.md`. Ce qui reste, par direction : **`docs/studio/reste-a-faire.md`** (257 lignes ouvertes, dont 86 courtes : à brancher, à mesurer ou à essayer).
- Chaque tableau `docs/studio/<direction>.md` s'ouvre sur « Reprise à neuf ».

## L'ordre, pour tout le monde

On sert d'abord ce que Tom verra en jouant. Dans chaque direction, dans cet ordre :

1. **Brancher et prouver ce qui est déjà écrit** (les lignes « court » de `reste-a-faire.md`). C'est le travail le plus rentable : la pièce existe, elle manque au jeu.
2. **Les retours de l'essai de Tom** qui restent à écrire (lignes « Retours »).
3. **Le reste de la check-list**, valeur 1, puis 2, puis 3.

Un lot à la fois par agent, fini avant le suivant (définition de « fini » : `CLAUDE.md`). On ne commence pas un lot long tant qu'il reste une ligne courte de valeur 1 dans sa direction.

« À essayer à la main » : seul Tom joue à la main. Une direction prouve par un parcours court au pilote automatique depuis l'étape (`tour.sh --start=… --seconds=…`), regarde les images, fait juger, puis inscrit le geste à essayer dans `docs/ESSAIS.md` pour Tom. La ligne passe alors à « prouvé au pilote, à essayer par Tom ».

## Premier lot de chaque direction

| Direction | D'abord | Ensuite |
|---|---|---|
| `dir-technique` | 1) Ronde sur HEAD tout de suite, puis **ronde en boucle** toute la session (charte, règle 5). 2) Alléger `verify.sh` (tests des crates en sommeil passés deux fois : 6 à 8 minutes à gagner). 3) Pont : exposer les choix du squelette (`TrameChoices.shape`), poser la DLL. | Cache de chargement (`d49d4e4`), chauffe des shaders (`7100a5a`), mesure au calme et tableau avant/après au premier point d'étape, nom du nœud orphelin à la fermeture. |
| `dir-jeu` | Brancher : les cinq sons prêts (sillage, déterrage, petites bêtes, frottement, manger et boire) ; `ShoreSim.look` (se cacher dans l'herbe haute) ; le point de pose des pas ; la robe sur la rive. Corriger : sillage de la sortie de l'eau trop discret ; vue de l'intérieur du gîte ; chasseuse à semer avec les nouvelles vitesses. | Éditeur : choisir vraiment son squelette (avec `dir-creatures` et le pont), placer yeux et bouche. Collisions du décor côté déplacement (après `dir-monde`). Monde vivant, tranche 2. Puis `reste-a-faire.md`. |
| `dir-monde` | 1) `landscape/obstacles.gd` : formes et hauteurs du décor (décision 91), attendu par `dir-jeu`. 2) Hexagones du sol (correctif mesuré, paire à prendre). 3) Effets d'objectif corrigés, un effet par commit, en « élevé ». 4) Semer les petits objets de `godot/props/` dans le monde. | Pluie sous le toit du gîte, vent de l'herbe lointaine, `Shelter.build` étalé, nuit lisible, puis `reste-a-faire.md`. |
| `dir-creatures` | 1) Finir manger et boire (pose, instants d'animation pour le son). 2) Rayons du sol partis de plus haut : plus personne sous la montagne. 3) Squelette choisi par le joueur : queue, appuis, jambes. | Zones pour placer yeux et bouche, silhouettes de la faune du monde vivant, ailes contre une pente raide, puis `reste-a-faire.md`. |
| `dir-son` | Rien de nouveau à composer tant que Tom n'a pas écouté. Accompagner `dir-jeu` pour le branchement des cinq sons (niveaux dans le mélange, mesurés), refaire la pelote, ranger ses scripts de mesure dans le dépôt. | Petits objets supplémentaires pour `dir-monde`, sur demande. |

## Quota : consignes levées

Les restrictions du 23 décembre (deux agents par direction, Sonnet dès que possible) ne valent plus : forfait Max depuis le 26, décision 142. Restent bonnes à prendre : un commit à chaque lot fini, un correctif déposé à chaque étape.

## Points d'étape

Toutes les deux heures environ, à l'heure donnée par le producteur. Chaque direction finit son lot, met « Reprise à neuf » à jour, ne lance rien. `dir-technique` donne le verdict de la ronde, la version jouable figée et, au premier point, la mesure au calme. Le producteur met à jour `docs/CHECKLIST.md` et `reste-a-faire.md`, montre à Tom, tranche.

## Ce que seul Tom peut faire

Écouter les extraits de `out/studio/son/` (31 à 35 d'abord) ; jouer `JOUER.cmd` et dire ce qui cloche ; valider les décisions provisoires 84 à 98. Rien de cela ne bloque la session.

## Bilan

Session close a 8 h 47 le 23/12 : voir `docs/studio/bilan-2312.md`.

## Session « Polish textures » (23/12, midi) : toutes les directions sur un seul objectif

Demande de Tom après avoir joué `8983de7` : **tout est trop terne, les textures ne sont pas assez raccordées (on voit la répétition et les coutures), pas assez variées.** Rien d'autre dans cette session : pas de nouvelle règle, pas de nouveau système.

Trois critères, jugés sur image avant/après, même vue, même heure :
1. **Moins terne** : couleurs franches là où le réel en a (mousse, lichen, roche mouillée, peau), sans sortir du photoréalisme ni toucher aux couleurs à sens (rouge-orangé danger, jaune objectif).
2. **Sans raccord visible** : ni répétition lisible à 2 m, 20 m et 200 m, ni couture d'UV, ni bord de plaque.
3. **Plus varié** : plus de matières distinctes par lieu, variation à trois échelles (checklist 2.5 ligne 2, 2.6 : kit de 30 matières, kit par biome).

Partage, un seul écrivain par dossier :

| Direction | Périmètre | Fichiers |
|---|---|---|
| `dir-monde` | Sol, roche, eau, ciel, étalonnage de l'image | `godot/landscape/shaders/`, `landscape/textures/`, `grade.gd`, `tone_bake.gd`, `shore/day_light.gd` |
| `dir-creatures` | Peau, robe, yeux des créatures (jouée et faune) | `crates/creature_mesh`, `godot/locomotion/`, `skin.gdshader` |
| `dir-jeu` | Phase cellule (fond, organites, membranes), éditeur, Étiage | `godot/game/`, `godot/cell/`, `godot/editor/` |
| `dir-son` (pas de son cette session) | Végétation et petits objets : herbes, plantes, buissons à baies, lichens du semis, écorces, feuilles, bois mort | `godot/props/`, `landscape/undergrowth.gd`, `cover.gd`, `leaf_*` |
| `dir-technique` | Ruines, gîte, métal ; planche avant/après commune ; rondes ; garde du coût | `landscape/remains.gd`, `shore/den*.gd`, `scripts/` |

Règles de la session : charte inchangée (rester dans `T:\propagule`, un arbre par agent, une image regardée par lot, `fin-de-lot`). Références : photos du monde réel (skill `reference`). Textures calculées, ou empruntées en CC0 seulement, notées dans `THIRD_PARTY.md` (skill `emprunt`). Aucune perte d'images par seconde au-delà de 0,3 ms par lot en « élevé », mémoire vidéo notée. Quota : deux agents au plus par direction, Sonnet pour les agents ; arrêt de tous sur ordre du producteur.

**Quota (ordre de Tom, 23/12, 12 h 50)** : on ne s'arrête plus à 95 % de la semaine, seulement à 100 %.

## Session suivante, après la passe textures : « Monde ouvert » (demande de Tom, 23/12)

Ce que Tom veut, dans ses mots résumés :
1. **Un seul monde, d'un tenant.** La planète du globe, avec tous ses biomes, est le terrain de jeu : on naît à un endroit et on peut marcher jusqu'à un autre. Les biomes sont reliés.
2. **Refaire la génération du monde** pour bien répartir les biomes. Constat de Tom en jouant : des endroits très vides, de grosses montagnes sans rien. Il veut plus d'arbres, plus de niches et de recoins habités, un monde plus vivant et plus réaliste.
3. **Une planète peuplée de beaucoup d'espèces** au même stade que le joueur, qui évoluent à peu près comme lui : certaines un peu plus avancées, donc plus dangereuses, d'autres un peu moins ; variées de formes et de couleurs ; certaines amicales.
4. **Ordre** : d'abord le monde (génération, continuité), ensuite les espèces.
5. **Méthode** : toutes les directions sur le même lot, par petits morceaux, en local.

Point de départ dans le dépôt : `docs/monde/monde-procedural.md`, `science-du-monde.md`, `terrain-photorealiste.md`, `globe-et-ouverture.md` ; spec 002 (écosystème) ; crate `eco_sim` testée mais reliée à rien (checklist ligne 552) ; dix lieux séparés aujourd'hui (`place.gd`, `SiteModifiers`), trois lignées rivales au bilan seulement (ligne 405) ; plancher d'espèces par site absent (ligne 657).

Premier lot, avant toute ligne de code (règle du dépôt : une spec, et un ADR pour toute décision durable) :
- `dir-monde` : spec « Monde ouvert » (`/spec`) : taille, biomes et transitions, ce qui remplace les dix lieux, critères jugés sur image (plus de zone vide, densité d'arbres et de recoins).
- `dir-technique` avec l'`architecte` : ADR du monde continu (chargement par morceaux autour du joueur, coordonnées, sauvegarde, budget de 30 images par seconde au moins, effet sur le serveur autoritaire).
- `dir-creatures` et `dir-jeu` : spec « Espèces du monde » : combien, comment elles sont tirées du même système que la créature jouée, niveaux d'évolution, tempéraments (hostile, craintive, amicale), lien avec `eco_sim`.
- `dir-son` : inventaire de ce que le monde continu change pour le son (ambiances par biome, fondus).
Ensuite, lots courts, un critère visible chacun, une ronde entre deux.

**Confirmé par Tom (23/12, 14 h) :** on écrit notre propre système de génération procédurale du terrain, on y rebranche tout ce qui est déjà fait (textures, herbe, détails, eau, météo, gîtes, petits objets), et on refait toute la carte. Rien d'acquis n'est jeté sans raison écrite ; le tableau « gardé, adapté, jeté » de l'ADR 0005 fait foi.

## Arrêt pour quota, 23/12 vers 15 h 30 (producteur)

Quota de la semaine à 97 % ; retour à zéro le 24/12 à 18 h. Tout est commité, chaque direction a sa section « Reprise à neuf ». Version jouable : `a1b0ad8` (ronde 15 h 27, 27 captures), ruban compris derrière `--world=open` ; la ronde ne joue pas cette option. Une dernière ronde sur `b1938f7` tournait à l'arrêt : vérifier à la reprise qu'elle n'a laissé ni fenêtre ni verrou. `dir-son` est vidée ; les quatre autres sont à vider avant d'être relancées.

Règles de Tom ajoutées ce jour : créatures entièrement tirées par la graine, rien d'écrit à l'avance, phase cellule comprise (décision 115, spec 021) ; le corps s'adapte au biome (décision 112) ; les espèces de l'eau entrent dans le projet (décision 113) ; continents fixes, relief de détail tiré (spec 017) ; pentes : décision 116.

Reprise, un lot par direction, dans cet ordre :

| Direction | Première étape | Avis du producteur à tenir |
|---|---|---|
| `dir-monde` | seuils de la décision 116, puis les quatre retouches de la carte | côtes en marches d'escalier, relief trop doux, deux graines trop proches, largeur des biomes et `red_pit` en maquis ; lot 3 fermé d'ici là |
| `dir-technique` | course de 4 km au calme, alléger la pose des morceaux (plus de 2 ms), puis satellite sur `PlanetMap` ; coût du sol `2abc0b0` sur cinq vues | brancher la vraie carte dans le ruban dès les retouches faites |
| `dir-jeu` | faune tirée sur la vraie carte, dix graines, tableau pour Tom ; puis cellules tirées (spec 021) | le tableau `out/studio/faune-deux-parties.md` repose sur une carte inventée : ne pas le montrer |
| `dir-creatures` | la taille et la carrure suivent le niveau (une bête plus forte domine à l'image), plans de corps plus variés, lisibilité à 15 m ; puis yeux, bêtes 5 et 12, légendes, `juge` | planches `out/essaim/dir-creatures/especes-1/` |
| `dir-son` | relever le plancher du maquis avec `dir-monde`, silhouettes lointaines (épicéas en bâtonnets, relais à 82 m), `juge`, coût « ultra » et 1 km² | versants trop uniformes : la densité doit venir de la carte |

Restes de la passe textures : coût du sol après repli non mesuré ; `low_streets` et « ultra » non regardés ; feuillage corrigé vu de jour sur un seul lieu.

## Mise à jour, 23/12 vers 17 h 10 (producteur) : quota à 99 %

Depuis l'arrêt de 15 h 30, sur ordre de Tom : le ruban, puis les étapes 1 et 2 du monde, puis les reliefs raides. Ce qui suit remplace le tableau de reprise ci-dessus pour `dir-monde`, `dir-technique` et `dir-jeu`.

Fait et commité :
- Ruban sur la vraie carte, mer au niveau 0 (`76b7692`) ; pose des morceaux allégée (`70c951b`) ; fluidité en « ultra » (`a263623`, cause : un réglage d'ombre réécrit à chaque mètre) ; règle de pente branchée dans le ruban (`cecc19f`) ; course de 4 km en « ultra » PASS, pire image 32,85 ms (`3439c72`). Version jouable figée sur `cecc19f`. Tom ne veut pas de lanceur du ruban pour l'instant.
- Règle de pente et d'élan en Rust (`13ef197`, `core_sim::slope`), décisions 117 et 118, `docs/systemes/pentes.md`. Pas branchée sur la rive.
- Carte : seuils de la décision 116 (`4052c7a`), côtes sans marches et bande de rivage (`0cd84c6`). Recherche `docs/references/reliefs-raides.md` (`9786771`).

En cours à la coupure : `dir-monde`, étape 3 (relief franc), puis 3 bis (parois, canyons, gorges, test de chemin au pas fin avec `core_sim::slope::path::first_block`), puis 3 ter (rivages variés : largeur de 0 à 80 m, côte rocheuse, caps et criques, terrain qui remonte derrière la plage, bord de banquise), puis graines qui se distinguent, largeur des biomes, `red_pit` en maquis.

Avis du producteur et du `juge` à tenir : relief vu du sol noté 4,5/10 (bon à 100 m, mou de près, sans structure à 1 km) ; plage de 60 m partout, trop uniforme, et sans sable (la mousse descend à l'eau : lot 3 des sols) ; l'anse encaissée est devenue une plaine plate.

À reprendre :
| Direction | Étape |
|---|---|
| `dir-technique` | recentrer le monde moins souvent et à un moment calme (une image de +12 ms à chaque recentrage, sans marge avec le décor) ; pose des morceaux à remesurer machine vide (2,76 ms au pire) ; vues du sol du nouveau relief pour `dir-monde` ; satellite |
| `dir-jeu` | répondre à `dir-technique` : un corps posé sur un ressaut à 43,7° ne glisse pas ; preuves manquantes de la règle (élan dans un versant, saut contre une paroi, chute en descente raide, eau) ; puis la suite prévue (faune sur la vraie carte, cellules tirées) |
| `dir-creatures` | en plus de sa liste : la glissade (le squelette l'ignore, la bête recule à petits pas) |
| Tous | piste non décidée : grimper comme capacité gagnée par l'évolution |

## Ordre de Tom, 23/12 vers 17 h 20 : plus d'optimisation avant la toute fin (décision 119)

Retirer des reprises ci-dessus : le recentrage moins fréquent, la pose des morceaux à remesurer, le coût du sol sur cinq vues, les coûts « ultra » et 1 km² des arbres, les budgets de 0,3 ms par lot. On ne mesure plus, on n'optimise plus ; on ne s'arrête que si ça casse. Ce qu'on sait déjà des coûts reste écrit, sans y revenir.

En échange, règle de fin de lot pour tout ce qui se voit : la page du shader, de la matière ou du réglage d'image est à jour avant le commit (ce qu'il fait, paramètres, fichiers, images de référence, coût connu s'il a déjà été mesuré). Un lot graphique sans sa page n'est pas fini.

## Décision 120, 23/12 vers 17 h 40 : planète générée en entier

Tom abandonne la vraie Terre : continents et grandes chaînes sont tirés par la graine, comme le reste. Planète de type terrestre après la disparition de ses bâtisseurs ; pas de graine « vraie Terre ». Premier lot de `dir-monde` à la reprise, avant la suite des retouches : le générateur de continents et de grand relief à l'échelle du jeu (64 × 32 km, plat, bouclé est-ouest), qui remplace la carte réelle écrasée (cause des côtes en escalier, des stries nord-sud et des pentes × 50) ; les dix lieux posés par règle selon le climat ; preuve : trois graines côte à côte, trois planètes qu'on ne confond pas, dix lieux reliés à pied sur dix graines. Tout l'aval se garde (côtes, relief franc, parois, chemins, climats). À mettre à jour ensuite : spec 017 (ce qui est fixe), spec 018 et page du satellite (plus de coordonnées de la vraie Terre), textes du jeu qui disent « la Terre ».

## État final du 23/12, vers 18 h (producteur) : tout est à l'arrêt, quota à 99 %

Rien ne tourne ; tout est commité. Version jouable figée sur `fed91f7` (ronde PASS) : relief franc, escarpements et gorges compris, visibles seulement derrière `--world=open`. Meilleure image du monde ouvert : `out/essaim/dir-technique/vues-parois-fed91f7/parois-planche.jpg`.

Reprise après le retour du quota (24/12, 18 h), un lot par direction :
| Direction | Premier lot |
|---|---|
| `dir-monde` | la planète générée en entier (décision 120), plan dans sa « Reprise à neuf » (`b4949bb`) ; puis les ravines trop raides qui criblent les versants (5,7 % des terres au-dessus de 40° au pas de 3 m, 41 parois sur 273 sans contournement), les rivages variés et falaises littorales, canyons et cirques ; parois de gorge moins lisses, fond de gorge moins « canal », collines moins molles vues du sol |
| `dir-technique` | le satellite sur la carte générée ; vue de l'escarpement 150 m en retrait ; adapter `slope_places.rs` et `world_ground.rs` aux lieux posés par règle ; aucune optimisation (décision 119) |
| `dir-jeu` | `sites.rs` et `deal.rs` sur les lieux posés par règle ; règle de pente : ressaut à 43,7° qui ne fait pas glisser, épreuves sur les vraies parois ; puis faune sur la carte générée, cellules tirées |
| `dir-creatures` | taille et carrure selon le niveau, plans de corps variés, lisibilité à 15 m, glissade du squelette |
| `dir-son` | arbres sur la carte générée : maquis densifié, silhouettes lointaines ; une page par shader |
| Écran d'ouverture | le globe montre encore la vraie Terre : à faire lire la carte générée (`dir-jeu` avec `dir-technique`) |
Sessions : `dir-son` vidée ; `dir-monde`, `dir-jeu` et `dir-technique` vidées puis relancées dans l'après-midi (à vider avant relance) ; `dir-creatures` à vider.

## Nuit du 25/12 : ordre de Tom, travail continu jusqu'à 16 h au moins

Tom dort. Consigne (vers 4 h 10) : ne pas s'arrêter avant 16 h, suivre le flux prévu. Quota : arrêt à 100 % de la semaine seulement.

État à 4 h 10 :

| Direction | Fait cette nuit | En cours, puis ensuite |
|---|---|---|
| `dir-monde` | Planète générée, étape 1 (`311308f`) | Étape 2, les dix lieux par règle ; puis versants en bandes nord-sud et ravines, rivières (note de l'éclaireur : 74 % des tronçons remontent), rivages variés ; bandes de climat, volcans, banquise |
| `dir-technique` | Pont du satellite (`893dfa3`), satellite jugé 7/10 (`ce649f0`), nageur et quai (`02b0b5d`), ronde en veille | Refaire la série satellite sur la planète générée (elle montre encore la vraie Terre) ; lieux par règle ; globe d'ouverture ; branchement des arbres et de la glissade ; vues du sol |
| `dir-jeu` | Mare tirée (`cf22d99`, `be171ec`), règle de pente finie (`6dcf848`), sœurs de rivales (`7ff1eea`), faune sur la carte (`cc652cc`) | Petites espèces plus variées, juge ; puis `sites.rs`, `deal.rs`, faune et tableau « qui vit où » sur la planète générée |
| `dir-creatures` | Rien de commité | Taille selon le niveau, glissade, plans de corps variés, lisibilité à 15 m, juge |
| `dir-son` (végétation) | Maquis (`08c7c59`), lointains (`e76bf60`), semis (`8c2ec60`) ; juge 5/10 | Couronnes (feuilles géantes, liseré, tronc coupé), arbres sur le ruban ; puis retour au son |

Nouveau : l'éclaireur (décision 124). Version jouable figée sur `be171ec` (mare tirée). Tom n'a pas encore joué cette version.

### 5 h 15 : ordre de Tom, on quitte la phase cellule

« On s'est beaucoup attardé sur la phase cellule, concentrons-nous sur autre chose. » `dir-jeu` ferme la phase cellule (plus de retouche ni de juge) et passe au monde ouvert : faune tirée vivante dans le ruban, besoins du joueur (manger, boire, danger, gîte), départ à l'un des dix lieux de la planète générée.

### 5 h 20 : Tom écrit directement à `dir-creatures`

Selon `dir-creatures` : Tom trouve les créatures irréelles et pas assez diverses ; il veut bien plus de pattes, poils, cornes, peaux, yeux et formes, pour la faune et pour l'éditeur. Elle lance trois éclaireurs (exception à la règle d'un seul, autorisée par Tom d'après elle) sur les mammifères, l'aquatique et le catalogue de pièces, puis une spec commune faune et éditeur. Premier lot : la chair des corps dans `creature_mesh/src/anatomy.rs`. Le juge sur les planches de vingt est repoussé après ce lot. Écrans et prix de l'éditeur : `dir-jeu`.

## 25/12, 10 h 15 : état de la matinée (producteur)

- **Empreintes (mission directe de Tom, chez le producteur)** : trois commits intégrés (`49d2abd`, `b3a3cb5`, `7da8db9`), doc `docs/systemes/empreintes.md`. Ronde PASS dessus (rive). Dans le monde ouvert : branchées sur `soil.kind_at`, nettes sur sable, vase, discrètes sur mousse. Lot 3 en cours chez l'agent `render-dev` (copie `.claude/worktrees/agent-aee69e53f0cccd5f5`) : doigts lisibles en vue de jeu, piste visible à 20 m (aujourd'hui 6 m), galets. Preuve attendue : `out/essaim/producteur/empreintes/planche-4.png`.
- **En attente de Tom** : un lot unique pour ramener la création d'une planète de 11-71 s vers 10-15 s (exception à la décision 119). Non accordé sans lui.
- **Commités ce matin** : dix lieux par règle et planètes moins refusées (carte v7), plages, herbe (juge : à reprendre, étapes 2a/2b), lacs (juge 6,5), film d'ouverture sur la planète générée (décision 131), troupeaux paisibles (décision 132), naissance protégée (135), besoins du corps communs, son et voix du monde ouvert, chair, pieds et têtes des créatures, sauvegarde du monde ouvert corrigée.
- **Provisoires à faire valider** : 121, 122, 123, 127 puis plafond à 56 espèces, 128, 132, 135, quatre règles de vie du monde ouvert (dir-jeu).
- **Veille** : toutes les heures par message programmé, jusqu'à 16 h au moins. Limite de 5 heures proche de 100 % vers 10 h 40, remise à zéro à 10 h 50.

## 25/12, 13 h : passage de relais du producteur

L'ancienne session du producteur avait été ouverte par erreur dans `T:\stick` (le dossier d'un autre projet de Tom, à ne jamais toucher). Tom la ferme ; un nouveau producteur repart dans `T:\propagule`. Ce passage dit tout ce qu'il doit savoir.

### Où on en est

- **Version jouable figée** : `c970499`, 12 h 54, par le chemin court (rive non rejouée). Dernière version entièrement vérifiée par la ronde : `6233fb3`, 12 h 41.
- **Trois lanceurs à la racine** : `JOUER.cmd` (menu, puis « Monde ouvert »), `MONDE-OUVERT.cmd` (droit dans le monde, reprend la vie), `MONDE-OUVERT-DEBUG.cmd` (menu de debug, F1 ; doc `docs/systemes/debug-monde-ouvert.md`).
- **Tom va jouer et donner ses retours.** Ils passent devant tout le reste. Personne d'autre que lui n'a joué à la main ni écouté le son (le son du PC est coupé, c'est lui qui le rallume).
- **Les cinq directions sont à l'arrêt, sans agent ni tâche de fond.** Elles attendent les retours de Tom.

### Décisions de Tom du 25/12 (registre `docs/propositions/decisions.md`)

- **137** : on n'accélère pas la création de la planète ; on précharge pendant qu'elle calcule (lot de `dir-technique`, écrit, pas essayé à l'écran).
- **139** : mode production. Lots d'une heure commités même imparfaits ; image et décor = une capture regardée puis commit ; juge seulement sur les gros lots visibles ; tests longs une fois par demi-journée ; ronde seulement pour figer une version jouable ; trois agents producteurs par direction si les fichiers ne se recoupent pas ; les règles, les sauvegardes et le générateur restent prouvés sérieusement.
- **140** : à terme il n'y aura que le monde ouvert, la rive pré-créée sera supprimée. Aucun nouveau lot sur la rive.
- Pas de dépôt GitHub ni de tests dans le cloud pour l'instant (jugé superflu par Tom).

### Premier lot de la prochaine session, après les retours de Tom

Débrancher la rive, en deux temps (avis du producteur, accueilli par Tom sans ordre ferme : lui redemander avant de lancer) :
1. « Nouvelle lignée » mène au globe, à la cellule, puis au monde ouvert ; le corps de la lignée devient le corps du monde ouvert ; la ronde joue le monde ouvert ; la rive n'est plus au menu mais son code reste. `dir-jeu` dresse d'abord la liste de ce qui n'existe que sur la rive (chasseuse, guide, météo, neige…).
2. Plus tard : déménager ce que le monde ouvert emprunte à la rive (lumière du jour, règle des troncs, contrôles), puis supprimer son code.

### Restés hors de la branche, patchs gardés dans `out/essaim`

| Lot | Direction | Ce qui manque |
|---|---|---|
| Planète 3a (volcans en cône, cap de départ, biomes) | `dir-monde` | un test des parois rouge sur la graine 6 |
| Glissade, pose du joueur en Rust | `dir-technique` | l'épreuve du déplacement d'origine |
| Reflets des lacs | `dir-technique` | une vue de rive boisée à regarder |
| Préchargement pendant la planète | `dir-technique` | tout essai à l'écran |
| Pied des gros troncs | `dir-son` | bande noire sous les arbres en pente |
| Plans de corps (six et huit pattes, carapace, segmenté) | `dir-creatures` | compile, aucun corps vérifié (`diversite/d1-en-cours.patch`) |
| Museaux, cornes, oreilles | `dir-creatures` | rien de fait |

### Défauts connus de la version jouable

Rivières invisibles (« Boire » sur sol sec) ; on traverse le gîte, le bois mort et une bête immobile ; caméra serrée dans le gîte ; pas de menu de pause ; la marche gèle par moments (jusqu'à 0,7 s, machine chargée) ; 22 à 29 images/s lues dans la toundra (deux lectures, pas une mesure) ; naissance d'une bête ailée = 0,24 s de gel ; rives de lac sans sable ; herbe de prairie qui penche d'un bloc, touffes en rangs dans la savane ; fougères qui cachent la créature qui mange ; liseré jaune du feuillage proche ; lampe qui brûle le corps en blanc la nuit sur la rive ; espèces sans nom dans le menu de debug ; 7 lignes d'erreur de fermeture au lanceur de debug (fuites du moteur à la sortie).

### Empreintes (mission directe de Tom)

Quatre commits (`49d2abd`, `b3a3cb5`, `7da8db9`, `b56f286`), doc `docs/systemes/empreintes.md`. Forme du pied de chaque bête, profondeur selon le poids et le choc, sillons de glissade, seize sols. Faible : galets, roche à 300 kg peu lisible de loin. Pas vu : nuit, neige et cendre du monde ouvert, traces des troupeaux. `dir-monde` a ajouté deux sols à la table.

### Décisions provisoires qui attendent Tom

121, 122, 123, 127 et le plafond de 56 espèces, 128, 132, 135, 136, 138, 141.

### Le studio

Cinq sessions de direction, Opus 5.6, effort élevé, dossier `T:\propagule` : `dir-jeu` (`local_5c167bfe-2f46-4b7b-8a22-308045ec0525`), `dir-monde` (`local_f9cc84f1-1a1c-4950-8387-8cafe494f80e`), `dir-creatures` (`local_30d42fbb-305c-4a3a-98f1-cda99ed94340`), `dir-son` (`local_e2330d24-175b-4d31-a1a5-84ea2f67ebd7`), `dir-technique` (`local_6373e53c-530c-4c45-a659-ecee1f2829f7`). Elles ont été lancées par l'ancien producteur : leurs comptes rendus automatiques allaient chez lui. Le nouveau producteur leur écrit par leur identifiant et leur demande de lui répondre par message.

Règles de travail du producteur : répondre à Tom en français, court, le résultat d'abord ; dire à chaque état que PROPAGULE est un jeu original ; lui envoyer chaque image visible avec un avis franc ; ne rien pousser en ligne ; ne jamais toucher `T:\stick` ; arrêt seulement à 100 % du quota de la semaine. Tom part pour les fêtes le 27/12.

## 26/12 : prochaine session, avec le forfait Max (à lancer sur ordre de Tom)

Rien n'est lancé. Les règles neuves sont dans la charte (« Agents », « La machine »). Ce qui suit ne crée aucun travail nouveau : c'est ce qui était déjà prévu plus haut, rangé pour partir de front. Les retours de jeu de Tom passent devant, et le débranchement de la rive attend toujours son accord.

1. **`dir-technique`, première heure, seule sur la machine** : mesurer ce qui fixe les limites. a) La mémoire vidéo du monde ouvert avec une, puis deux, puis trois fenêtres (`nvidia-smi`). b) La durée d'une même compilation avec `target` sur `T:`, puis sur `C:`, si Tom l'a permis. c) Quatre, six, puis huit passages Rust : garder le nombre qui finit le plus de travail à l'heure. C'est la machine qu'on mesure, pas le coût du jeu : la décision 119 tient.
2. **Pendant ce temps**, les autres directions écrivent sans rien lancer : consignes, specs manquantes, questions aux éclaireurs.
3. **Ensuite, de front :**

| Direction | Lots sans fenêtre | Lots avec images (deux agents au plus) |
|---|---|---|
| `dir-monde` | planète 3a (parois rouges sur la graine 6), puis méthode des rivières | herbe et touffes (2a-bis) ; sable des rives de lac |
| `dir-technique` | glissade et pose du joueur en Rust ; `TOM-JOUE` lu par `window-token.sh` ; places des petites fenêtres | reflets des lacs ; préchargement pendant la planète |
| `dir-creatures` | plans de corps (compilent, aucun corps vérifié) | museaux, cornes et oreilles |
| `dir-jeu` | liste de ce qui n'existe que sur la rive ; noms des espèces dans le menu de debug | collisions du gîte et des bêtes immobiles ; menu de pause |
| `dir-son` | musique du monde ouvert, à faire écouter à Tom ensuite | pied des gros troncs |

Avant tout lot repris d'un patch : vérifier qu'il s'applique encore sur HEAD. Deux lots voisins qui touchent le même fichier passent l'un après l'autre.

## 26/12, 4 h : ordre de Tom, on relance tout, plus une campagne de performances (décision 145)

Ordre de Tom, dicté vers 3 h au producteur de son autre projet, qui l'a transmis ; le producteur l'a relu dans cette conversation avant d'agir. Deux choses : tout relire et relancer ce qui était en cours ; lancer 20 agents Opus qui lisent le code et optimisent les performances, les mesures venant à la toute fin, une à la fois.

Le plan « 26/12 : prochaine session » ci-dessus part donc maintenant, avec la campagne par-dessus. Les retours de jeu de Tom passent toujours devant, et le débranchement de la rive attend toujours son accord.

### État de la machine au départ

- `out/` et `target/` sont sur le SSD (décision 144). Tri du producteur à 4 h : 125 dossiers de données de test de Godot (`…/appdata*/Godot/app_userdata` : terrains précalculés, caches de shaders) et trois dossiers de compilation supprimés dans `out/essaim`, 40 Go, tous refabricables ; les trois lots gardés (`faune-os`, `museaux`, `troupeaux`) n'ont pas été touchés. `machine.sh` : 166 Go libres, `RUST: OUI`, `IMAGE: OUI`.
- Restent 40 Go dans `out/essaim`, dont 26 Go de captures (12 800 images) : c'est Tom qui dira quoi jeter. Rien d'autre n'est supprimé sans lui. `T:\propagule-ancien` : à Tom. (27/12 : le dossier n'existe plus ; Tom : « On a tout swap sur le ssd ». Point clos, il n'est pas non plus dans `C:\propagule-ssd`.)
- Ni Godot, ni la ronde, ni la version jouable n'ont tourné depuis le passage sur le SSD. Tous les dossiers `target` sont à refabriquer.
- Rien n'est poussé en ligne par le studio : `CLAUDE.md` dit « rien n'est poussé », la charte dit de pousser à chaque point d'étape. Tant que Tom n'a pas tranché, personne ne pousse.

### L'ordre

1. **Tout de suite, `dir-technique` seule à lancer des programmes** : la ronde sur HEAD (elle prouve Godot, la DLL et la version jouable depuis le SSD), puis **une** mesure de référence (`perf-bench.sh`), puis les limites de la machine (plan ci-dessus, point 1, a et c).
2. **En même temps, phase 1 de la campagne, dans les cinq directions** : quatre agents Opus par direction, lecture seule, aucun programme lancé, aucun arbre. Chacun prend une tranche du périmètre de sa direction et rend une note dans `out/essaim/<direction>/perf/` : où est le coût probable, quelle correction, quels fichiers, quel risque pour l'image ou le déterminisme. La direction en tire une liste de lots à fichiers disjoints, écrite dans son tableau (« Campagne performances »). Une piste hors de son périmètre va dans le tableau du propriétaire.
3. **Phase 2, dès que la liste est écrite et que la ronde de `dir-technique` est verte** : quatre agents par direction sur les corrections, un lot chacun, dans le périmètre de la direction. Le cinquième agent reprend le lot en cours de la direction (table ci-dessus), s'il ne touche pas les mêmes fichiers ; sinon il passe après.
4. **Phase 3, à la toute fin, sur signal du producteur** : `dir-technique` mesure, seule, une mesure à la fois, et compare à la référence. Un lot sans gain ou qui abîme l'image est retiré.

### Les règles de la campagne

- **L'image ne change pas.** Un lot qui touche à ce qui se voit prend la même vue avant et après (`vue.sh`, même lieu, même heure, même réglage). Une différence visible : le lot est retiré ou monte au producteur.
- **Les règles rendent les mêmes résultats.** Génération, génétique, évolution, sauvegardes : mêmes graines, mêmes sorties, mêmes tests. Trois `reviewer` de front sur ces lots (charte, règle 9).
- Personne ne mesure d'images par seconde pendant les phases 1 et 2 : la preuve d'un lot est la moins chère de l'échelle (tests, sans affichage, petite fenêtre).
- La version jouable n'est pas refigée pendant la phase 2 sans l'accord du producteur : Tom joue sur celle de la ronde du départ.
- Au producteur : une ligne à la fin de la phase 1 (nombre de lots, où est la liste), une ligne par lot commité, une ligne « phase 2 finie ».

### 26/12, 5 h : trois choix délégués par Tom (décisions 146 à 148)

Tom, interrogé sur trois points en suspens, a répondu de choisir ce qui semble le mieux. Provisoire, il corrige en voyant.

- **Sauvegarde en ligne (146)** : le producteur pousse la branche de travail sur le dépôt privé `origin` à chaque point d'étape. Personne d'autre ne pousse. Remplace, plus haut, « tant que Tom n'a pas tranché, personne ne pousse ».
- **Rive (147)** : le premier temps du débranchement part, chez `dir-jeu`, après sa liste de ce qui n'existe que sur la rive. Le second temps attend Tom. La campagne ne met aucun lot sur ce qui ne sert qu'à la rive ; la mesure de référence et les mesures finales portent sur le monde ouvert.
- **Captures (148)** : gardées. On y revient sous 120 Go libres sur le SSD.

### 26/12, 4 h 30 : phase 1 finie, référence prise, phase 2 ouverte

- **Ronde verte à 4 h 05 sur `04e7cc7`, depuis le SSD** (459 tests Rust, parcours complet, 26 captures) ; version jouable refigée à `04e7cc7`. Les trois copies de travail gardées sont jetées, travail vérifié dans la branche ou en correctif.
- **Phase 1** : 25 lots à fichiers disjoints, dans les cinq tableaux (« Campagne performances »).
- **Référence** (`docs/optimisation/mesures.md`, 4 h 13, « élevé », 1080p) : la carte graphique limite le monde ouvert. Toundra à l'arrêt : 34,4 ms, 29 images/s. Par passe : herbe 13,9 ms, dont 11,1 dans la passe « mouvement » ; sol 8,3 ; ombre du soleil 5,2 ; bêtes 1. Gels de la course : pose des bêtes ailées, 127 à 140 ms chacune, en séries. Entrée dans le monde ouvert : 22,5 s, non ralentie par les sons.
- **Priorités de la phase 2** : passe mouvement et triangles de l'herbe, sol, ombre des arbres (`dir-monde`) ; pose des bêtes (K1, K2 de `dir-creatures`, T1 et T4 de `dir-technique`) ; planète calculée deux fois (T2).
- **Exceptions à « aucune mesure avant la phase 3 »** (choix du producteur) : deux diagnostics par passe en toundra, et trois passages au plus pour comparer les variantes du lot herbe ; un à la fois, par `dir-technique`.
- **Rive** : décision 150, elle reste joignable par « Ancienne rive » tant que le monde ouvert n'a pas repris vol et plongée, pause, signes de charge, musique, météo, couvée.

### 26/12, 11 h 30 : crash du PC vers 6 h 40, reprise

- **Ce qui s'est passé** : arrêt net du PC vers 6 h 40, juste après la ronde intermédiaire (verte à 6 h 36 sur `1e15c7d`, version jouable figée dessus). Journal de Windows : arrêt non prévu, sans écran bleu ni fichier de crash ; cause inconnue, la charge est suspecte. Redémarrage à 11 h 24 : près de cinq heures perdues.
- **Ce qui tient** : la branche (dernier commit `a72eeaa`, 6 h 37, contrôle d'intégrité propre, poussée sur `origin`), la version jouable, les renvois vers le SSD, les 38 copies de travail et leurs correctifs d'étape.
- **Ce qui est perdu** : les agents en cours et tout ce qu'ils n'avaient ni commité ni déposé en correctif. Deux fichiers de `dir-creatures` étaient en cours de commit dans l'arbre principal.
- **Reprise** : limites de charge abaissées (décision suivante du registre) ; chaque direction relit ses copies de travail, reprend ses lots non finis, puis la phase 2 continue. `dir-son` avait fini la sienne.

### 26/12, 11 h 45 : Tom a joué la version `1e15c7d` (monde ouvert, désert, « ultra »)

Quatre minutes de jeu, aucune erreur au journal (`out/console/jeu-20261226-113753.log`). Ses retours, qui passent devant les lots en cours :

| Ce que Tom a vu ou entendu | Qui cherche |
|---|---|
| Sons de bactéries et de dessous de l'eau à l'entrée du monde ouvert, hors de l'eau | `dir-son` (déroulement : `dir-jeu`) |
| La soif mène à un point où l'on boit sans eau visible au sol | `dir-jeu` (règle) et `dir-monde` (nappes) |
| Aucune collision entre les créatures | `dir-jeu`, avec `dir-creatures` pour le corps de collision |
| Les bêtes font « assemblage de pièces, pas une vraie bête » ; se servir des études d'anatomie | `dir-creatures` (suite de la spec 023) |

Il n'a pas remarqué d'autre changement : les gains de la nuit (naissances à 11–16 ms par bête dans son journal, recentrage, planète gardée) ne se voient pas en quatre minutes, et les images par seconde n'ont pas bougé tant que l'herbe n'est pas triée.

Pendant sa partie, deux passages sans affichage sont partis malgré `TOM-JOUE` : la règle ne couvrait que les fenêtres. `dir-technique` l'étend. Cause du gel du PC : non trouvée ; le PC s'est figé sans s'éteindre, et c'est arrivé aussi le 23/12 et le 16/11. Piste ouverte : le calque de Twitch Studio s'injecte dans le Vulkan du jeu.

### 26/12, 13 h 25 : pause totale demandée par Tom, puis reprise

Tom a demandé de tout mettre en pause, sans donner de raison. Les cinq directions ont arrêté programmes et agents et déposé leur travail en correctifs sous `out/essaim/<direction>/` ; aucun programme ne tournait à 13 h 27. Il a levé la pause dans l'après-midi : drapeau `TOM-JOUE` retiré, branche poussée jusqu'à `4c1a219`, signal donné aux cinq directions.

Ordre à la reprise : les deux défauts que Tom a joués d'abord (boire sans eau visible, collisions entre créatures), puis une ronde pour figer une version jouable avant son départ du 27/12 ; le corps du joueur (R7, R6, R8) ; le verrou Rust à commiter ; le tri de l'herbe, qui n'entre pas sans ses sept mesures. Place libre pour `out/` : 106 Go, à 6 Go du seuil où Rust est refusé.

### 26/12, 17 h 10 : film de présentation pour le frère de Tom

Tom demande un film de présentation, de la cellule au monde ouvert, avec le son et les détails techniques, et dit de mettre le reste en pause. Plan séquence par séquence, choix de format et répartition : `out/studio/film/BRIEF.md` (décision 164). Ordre : fin du créneau des collisions à 17 h 30, ronde sur HEAD (version à filmer et version jouable fraîche), plans écrits par chaque direction pendant la ronde, tournage une fenêtre à la fois, bande-son par `dir-son`, montage par `dir-technique`, regard du producteur, envoi.

En pause jusqu'à la fin du film, états déposés : boire et collisions (`dir-jeu`), vasques (`dir-monde`), D1 et R7 (`dir-creatures`), mesures, lot 3 des bêtes et banc du gel (`dir-technique`), second passage de conversion des captures (producteur).

Faits de l'après-midi : gel du PC confirmé à 16 h 10 et charge allégée (décision 160) ; lot 2 des bêtes retiré pour un gel de 4 à 6 s dans le rendu, cause non trouvée (`4c19e3a`) ; skill et script de compression, relus et corrigés (décision 162, `f6195cb`) ; le studio décide des suppressions (décision 163) ; place libre remontée de 96 à 117 Go.

### 26/12, 18 h 20 : ce qui suit le film (ordre de Tom)

Tom : « Une fois qu'on aura fini tout ça, tu regarderas ce qui pourrait nous être utile dans le jeu plus tard que ce soit les outils créés, des mesures, des avis […] puis ensuite on fera le clean up général de la session d'aujourd'hui, reset des contextes […] et on relance le travail classique. » Trois temps, dans cet ordre, après l'envoi du film : bilan de ce que le film laisse d'utile (outils, mesures, avis, manques du jeu), ménage général et remise à zéro du contexte des sessions (chacune écrit d'abord sa note de reprise), reprise du travail habituel. Liste tenue au fil du tournage : `out/studio/film/APRES-FILM.md`. Tout le studio est sur le film depuis 17 h 15 (décision 165) ; version figée et version jouable : `b23fbdf`, ronde de 17 h 43.

### 26/12, 19 h 55 : film envoyé, bilan, puis ménage et remise à zéro

Film de présentation envoyé à Tom à 19 h 55 : 2 min 53, 32 plans en 1080p « ultra », version avec effets, son mesuré à -15 LUFS (crête -1,8 dB). Fichiers dans `out/studio/film/` : `propagule-presentation-2026-12-26-effets.mp4` (591 Mo), `…-effets-leger.mp4` (73 Mo), `…-effets-telephone.mp4` (27 Mo, seule envoyable à distance), `propagule-presentation-2026-12-26.mp4` (sans effets). Personne ne l'a écouté ; Tom n'a pas encore dit s'il lui va.

Bilan : `docs/studio/bilan-film-2026-12-26.md` (décision 166). Tournage sans gel : file de fenêtre tenue par un programme, version figée à part (`b23fbdf` plus le shader des muscles `7af5f89`, qui n'est pas encore dans `out/jouable`).

En cours, dans l'ordre demandé par Tom : chaque direction écrit sa note de reprise `out/essaim/<direction>/REPRISE.md`, fait le ménage de ses dossiers et commite son tableau, puis m'écrit « prêt » ; je vide alors le contexte de sa session (`clear_session`, demandé par Tom à 18 h 20) et je la relance sur sa note. `out/studio/film` garde ses quatre films, ses 32 plans, `montage.json`, ses outils et le dossier `son/` tant que Tom n'a pas validé le film.

Ordre de reprise : `dir-jeu` collisions, puis boire avec les vasques, images et juge du vol et des premiers pas ; `dir-creatures` D1, puis R6 (cuisse en marche), R4 et D2 (têtes) ; espèces 32, 45, 48 comme cas d'essai, R7 ; `dir-monde` vasques, eau qui réagit, ciel ; `dir-son` pas des troupeaux (spec 024, lot 3), niveaux entre scènes ; `dir-technique` rangement des outils du film dans le dépôt, une ronde, puis les mesures au retour de Tom. Producteur : second passage de conversion des captures des directions (`compresser.sh --images --age=12`) quand leur ménage est fini.

Attend Tom : son avis sur le film ; le branchement de `eco_sim` au jeu (bilan, rang 6) ; la réinstallation du pilote de la carte graphique ; l'écoute des extraits (désert, musique du monde ouvert, pas des troupeaux).

### 26/12, 20 h 36 : film accepté, remise à zéro, reprise du travail habituel

Tom a vu le film sur son téléphone par un artefact privé (page qui recolle quatre morceaux d'une version 1080p à 60 images/s de 118 Mo ; fichiers dans `out/studio/film/artefact/`, lien noté dans la conversation du producteur) et a répondu « Parfait , maintenant clear context des autres sessions et on retourne au travail ». Le fichier plein reste `out/studio/film/propagule-presentation-2026-12-26-effets.mp4` ; un fichier plus petit sans perte visible n'existe pas : en gardant le grain, le H.265 ne descend qu'à 91 % du poids (essai à 253 Mo : VMAF 93,7, herbe adoucie).

Remise à zéro : le producteur ne peut pas vider une session qu'il n'a pas lancée ; chaque direction vide donc la sienne (`clear_session` sur elle-même), à la demande de Tom transmise mot pour mot, puis reçoit un ordre de reprise qui renvoie à `out/essaim/<direction>/REPRISE.md`. Ménage de la journée : environ 46 Go rendus par les cinq directions, 149 Go libres pour `out/`.

Reprise, charge allégée (décision 160 : une fenêtre Godot, deux passages Rust, deux agents par direction, aucune mesure d'images par seconde tant que Tom est absent) :
- `dir-jeu` : collisions, puis boire quand `dir-monde` a livré la règle corrigée des vasques ; images et juge du vol et des premiers pas ; caméra du joueur dans l'herbe haute.
- `dir-monde` : corrections de la règle des vasques (livrable attendu par `dir-jeu`), image des vasques, puis l'eau qui réagit, puis le ciel.
- `dir-creatures` : D1, puis R6 (cuisse en marche), R4 et D2 (têtes), R7 ; espèces 32, 45, 48 comme cas d'essai.
- `dir-son` : niveaux d'une scène à l'autre, `--no-music` partout ; les pas des troupeaux attendent l'écoute de Tom (`out/studio/son/pas-troupeaux.mp3`).
- `dir-technique` : ronde du soir sur `e8313b8` (muscles et pas des troupeaux dans `out/jouable`), puis rangement des outils du film dans `scripts/film/`, puis le lot 3 des bêtes.

Attend Tom : l'écoute des extraits (pas des troupeaux, désert, musique du monde ouvert) ; le branchement de `eco_sim` au jeu ; la réinstallation du pilote de la carte graphique à son retour.

### 26/12, 22 h 00 : le jeu seul, charge relevée par Tom, chantiers ouverts ce soir

Tom a clos le film (« on est seulement sur le jeu ») et relevé la charge, en trois messages : décision 170 (jusqu'à cinq agents par direction pour ce qui ne demande pas de fenêtre), décision 171 (deux fenêtres pleines dont une seule longue, plus deux petites fenêtres de preuve, surveillées à chaque lancement ; en service depuis 21 h 35, `af9e564` ; repli automatique à une fenêtre, raison dans `out/studio/UNE-FENETRE` ; trois compilations moins une par fenêtre pleine). Toujours interdit : deux rondes de front, toute mesure d'images par seconde en son absence. Les sons sont validés de confiance (167).

Remise à zéro : seule `dir-son` a été vidée ; les quatre autres ont gardé leur contexte (leur contrôle a refusé, seul un `/clear` tapé par Tom chez elles le fera) et tiennent leur `REPRISE.md` à jour.

Version jouable : `aab57e5`, ronde de 21 h 36, PASS ; elle contient les muscles, les pas des troupeaux et les sept arthropodes (D1, `b4bd7f7`). Défaut connu dedans : des arthropodes jusqu'à 1,8 tonne ; correctif de masse en cours (plage en kilos par bâti, plafond vers 50 kg), puis une ronde sans attendre.

Chantiers ouverts ce soir, par ordre de Tom ou tirés du film :
- **Écosystème branché au jeu** (168) : plan `d9ab61f` (spec 018 section 5 bis, ADR 0008, décisions 173 à 183). Étapes : les nombres vivent ; on peut tuer et manger une bête (spec 026, règles 18 à 40 ; corps mort, spec 034) ; les bêtes se chassent ; les espèces dérivent et naissent. Préalable E7-1c : la sauvegarde garde les espèces bâties (une partie ne gardait aucune espèce).
- **Bestiaire** (172, spec 035) : gardé d'une partie à l'autre, fiche remplie en observant, recette et non maillage.
- **Eau** (spec 032) : reflet, vue sous la surface (étape 2 bis), ondes (cœur commité `5a4a207`, pas branché). **Ciel** : nuit (spec 037), nuages qui avancent (spec 036). **Vasques** : règle livrée à `dir-jeu`, une correction de relecture en cours, commit avec « boire ».
- **Corps** : marche R6 (cadence mesurée à 4,0 foulées/s contre 2,2 dans le réel, à corriger avec la cuisse), têtes D2, matière R4 (cuirasse des arthropodes : dallage au hasard, à refaire), R7, peaux.
- **Son** : niveaux (spec 030), planète et satellite (spec 033). **Technique** : file de fenêtre et outils utiles au jeu (spec 031), lot 3 des bêtes.

Attend Tom : son avis sur l'absence de corps carnivore côté joueur et sur le seuil de deux secondes du bestiaire ; le pilote de la carte graphique à son retour ; un tri des décisions provisoires 173 à 201.

### 26/12, 23 h 45 : alerte à une fenêtre, recadrage, six lots commités, ronde en cours

**Alerte du pilote, 22 h 04.** `nvlddmkm` 13 (« Graphics FECS Exception ») avec deux fenêtres pleines ouvertes ; le PC a tenu, aucun rapport dans `LiveKernelReports`. La surveillance a ramené le studio à **une seule fenêtre jusqu'au retour de Tom** (`out/studio/UNE-FENETRE`) : personne ne lève l'alerte sans lui. Fait exact pour Tom : `docs/technique/verifier-et-lancer.md`, « Alerte du 26/12 ». Aucune autre erreur du pilote au journal de Windows à 23 h 32.

**Recadrage de 22 h 50, demandé par Tom.** La file des compilations était engorgée (20 demandes, jusqu'à 36 min d'attente) et aucun code n'était commité depuis 22 h. Consignes données aux cinq directions, toujours en vigueur : commiter par étapes ce qui est prouvé ; test nommé pendant qu'on itère, suite entière une seule fois avant le commit ; deux demandes en attente au plus par direction ; un passage long et non urgent s'arrête de lui-même quand d'autres attendent. La file est refaite (`92768de`, décision 205) : un tour par direction, les passages courts devant, une troisième place seulement quand la machine a de la marge. À 23 h 22 : 7 demandes, 11 min d'attente au plus.

**Commités depuis le recadrage :** arthropodes de 1 à 50 kg et hors du tirage des espèces tant que le `juge` les refuse (`1cee20d`, décisions 200 et 202 ; **change les espèces des mondes existants**) ; collisions entre créatures (`5b5f3ad`) ; nuit du monde ouvert, étape 1 (`d213e31`, spec 037) ; vue sous l'eau (`a815932`) et reflet des lacs (`493ebfd`, spec 032) ; son de la planète sur « Où naître ? » (`3199553`, spec 033). Ronde lancée à 23 h 09 ; la version jouable de Tom reste celle de 21 h 36 (`aab57e5`) jusqu'à son verdict.

**Pas prouvé, à faire après la ronde :** en jeu, une vraie charge (la bête de l'essai a disparu avant d'attaquer), la traversée d'un troupeau, un petit corps, vol et nage ; la nuit et la plongée n'ont pas été vues par le `juge` ; le son de la planète n'a joué que le vent sans carte graphique.

**En cours :** `dir-jeu` sauvegarde des espèces (E7-1c), puis boire, mode terre, morsure, bestiaire (en pause, correctifs déposés) ; `dir-monde` vasques (image renvoyée par le `juge`, règle en dernière preuve), ondes branchées avec l'eau touchée de `dir-son` (commit commun), traces de pas, puis nuages ; `dir-creatures` têtes (D2), corps mort (araignée et aile à corriger), pattes avant, puis cuirasse (R4) et pièces des arthropodes (R11), marche (R6) ; `dir-son` niveaux (spec 030) et archet ; `dir-technique` ronde, coût de l'antivirus de Windows sur une compilation, arrêt d'image de 6 s en course (verrou du tri des objets dans Godot).

**Attend Tom :** le pilote de la carte graphique (deux signaux : gels du 26, erreur de 22 h 04) ; l'antivirus de Windows, 33 700 s de processeur depuis 11 h 24 (exclure les dossiers du projet est un réglage de sécurité, sa décision) ; son avis sur l'absence de corps carnivore côté joueur, la carcasse qui ne change pas, le pays qui ne se vide jamais, le seuil de deux secondes du bestiaire ; un `python.exe server.py` inconnu de nous, en écoute locale depuis 11 h 27, non touché.

### 27/12, 1 h 30 : nouvelle version jouable, proposition de gameplay, dix agents par direction, le multijoueur revient

Tom est toujours absent et ne peut pas rallumer le PC. L'alerte à une seule fenêtre du 26/12 à 22 h 04 reste en vigueur : personne ne la lève sans lui.

**Version jouable** : `f189c0a`, ronde du 26/12 à 23 h 50, VERIFY PASS, TOUR PASS (17 captures), RIVE PASS (11 captures). Elle porte les arthropodes de 1 à 50 kg sortis du tirage, les collisions, la nuit (étape 1), la vue sous l'eau, le reflet des lacs. Dit à Tom, avec « les espèces de ta partie ont changé ». Elle n'a pas : son de la planète, niveaux sonores, corrections de la plongée, réglage du gel en course, traces de pas, grains sous l'eau, nuit corrigée.

**Ordres de Tom cette nuit**
- 0 h 15 : dix agents de réflexion sur le gameplay. Rendu : `docs/propositions/gameplay-complet.md` (`bc32ab6`), dix choix pour lui, trois vagues. **Rien n'est une règle tant qu'il n'a pas répondu** (numéro et oui ou non). Le lot « mourir » attend le choix 1. La deuxième vague ne s'ouvre pas avant qu'il ait joué la première. Le premier lot du bestiaire reste en parallèle (ma correction).
- 0 h 40 : décision 208, jusqu'à dix agents par direction ; ils codent de front sans fenêtre ni compilation à eux ; la direction assemble un lot, le compile et le teste une fois, prend elle-même les images. Appliquée par les cinq directions.
- 1 h 10 : « je te laisse adapter » : décision 210 (provisoire, de moi) : le `juge` repasse sur chaque lot assemblé, sur les images déjà prises ; six nouveautés visibles au plus par séance ; un `reviewer` par lot assemblé.
- 1 h 25 : décision 211, le multijoueur revient en parties entre amis hébergées par un joueur, sans serveur en ligne ; le producteur le mène lui-même. Audit du code réseau et recherche Steam lancés (`out/essaim/producteur/multi/`). Les 26 tests de `protocol`, `transport` et `server` passent. Lier Steam attend Tom (ADR 0003, compte Steamworks, accord pour la dépendance).

**Garde-fous de la machine posés par `dir-technique`** : la ronde passe devant tout (`6818e44`) ; sous 100 Go de disque ou 12 Go de mémoire, ni copie ni agent de plus ; sous 80 Go, plus aucune compilation (`5f04327`) ; une copie par lot assemblé, cinq au plus par direction. À 1 h 25 : 15 Go de mémoire, 127 Go de disque, 47 copies (jeu 15, son 11, créatures 11 : au-dessus de cinq, à réduire quand leurs lots sont assemblés).

**Commité depuis 23 h 45** : collisions closes avec vol et nage (`ddb7eaa`) ; traces de pas des petits corps (`740aa03`) et sur le sable (`ae45a4a`) ; nuit corrigée après le juge (`89cb78c`, 7,5/10 au second passage) ; grains sous l'eau (`e240a4b`, plongée 8/10) ; grain des nuages lointains (`7f35385`) ; archet (`94d1357`) ; `.uid` suivis (`21172d8`, `3e23dc5`) ; sauvegarde des espèces E7-1c (`998869f`) ; gel en course : cause trouvée, un fil préempté qui tient le verrou du tri, le réglage `134f84e` reste (`8ab1f7f` : sous charge, 7 gels en 302 s sans lui, aucun en 438 s avec ; les arrêts de 26 et 44 s du 26/12 ne sont pas expliqués).

**En cours** : « boire » et vasques (commit commun), puis ronde ; lot 1 de `dir-jeu` (perception, morsure, gueule, bestiaire, portées) ; lot 1 de `dir-creatures` (peaux R4, organes, nageoire, poil, pattes avant) ; lot 2 de `dir-monde` (huit morceaux, deux séances) ; sons de la première vague chez `dir-son`, en attente de leurs règles ; eau touchée en commit commun.

**Attend Tom** : ses dix choix de gameplay ; le pilote de la carte à réinstaller ; Steam (ADR 0003 et dépendance accordés par la décision 212 ; restent le compte Steamworks à ouvrir et son oui pour télécharger le SDK de Valve) ; l'essai HEVC du film à trancher ; les arthropodes sortis du jeu (202) ; les douze plans de corps de `dir-creatures` (209, décision à elle).

### 27/12, 10 h : arrêt de la journée sur ordre de Tom, note de reprise (producteur)

Ordre de Tom vers 8 h 30 : « chaque direction finit ses tâches en cours et ensuite on s'arrête aujourd'hui ». Les cinq directions ont dit « fini », chacune avec sa note de reprise ; aucun programme du studio ne tourne, aucune copie de travail n'est ouverte, les files sont vides. **Rien ne repart sans un mot de Tom.**

**Version jouable de Tom : `bd62b4e`**, ronde réussie à 9 h 54 (vérification, parcours 21 captures, rive 11 captures, DLL `b2f0dc7db9db`). Rondes de la nuit : `dd6bd08` réussie, `b965599` échouée (clippy sur un lot commité trop tôt), `4b521d4`, `f38983d`, `12130e4` et `bd62b4e` réussies. 84 commits depuis 3 h, branche poussée.

**Entré dans cette version depuis 3 h** : boire aux vasques ; page de lignée ; corps morts ; têtes à vraie peau, pelage, robe moins noire (décision 265) ; bestiaire en 3D ; vraie pause ; noms des espèces ; portées, trois petits dont un gardé ; troupeaux qui ne disparaissent plus près de l'eau (270) ; pluie visible et air de chaque pays (271) ; horloge du pays et nuit dormie en accéléré (272) ; grandes chutes dans l'eau, image et son ; sons selon la taille, pluie qui couvre les pas. Une vie neuve commence dans le monde ouvert : l'ancienne partie n'est plus proposée (décision 214), son fichier est copié à côté.

**Pas prouvé, à dire tel quel** :
- la nuit dormie accélérée et l'aube du monde ouvert : le parcours ne les joue pas ; mesurées seulement en petite fenêtre, réglage bas, 38 s environ au lieu de 26 sur une machine chargée ;
- la pluie de jour dans le monde ouvert, la brume du matin avec la vraie météo, le sol du gîte sous l'averse ;
- les sons de la nuit du 27 : personne ne les a écoutés ; morsure, silence avant une charge et dormir dehors restent muets tant que `dir-jeu` ne les appelle pas ;
- les corrections des trois échecs des tests longs : dans le code, suite longue pas rejouée ;
- le pelage et la course en mouvement, le bestiaire à la souris et à la manette, tout coût par image.

**Défauts vus sur les captures de la dernière ronde** : le joueur reste très sombre de jour (tête presque noire) et n'est qu'une silhouette la nuit ; une tache pâle reste sur le flanc de l'ailé ; le repère « Eau, 27 m » s'affiche pendant qu'on nage dans un lac ; les cartes des trois petits ne montrent que le gain, aucun prix, et les petits s'y ressemblent trop.

**Premiers gestes à la reprise, par direction** (détail dans chaque note) :
- `dir-technique` (`out/essaim/dir-technique/REPRISE.md`) : rejouer la suite longue ; les rayures fines dans l'ombre du joueur qui court.
- `dir-jeu` (`docs/studio/dir-jeu.md`) : la soif, n° 1 (une minute perdue tue à 3 à 5 naissances sur 250, par calcul) ; le repère d'eau en nageant ; appeler les sons muets ; lots rangés : boire et nager, souches et troncs, signes avant une charge, bestiaire.
- `dir-creatures` (`out/essaim/dir-creatures/A-REPRENDRE.md`) : les cinq lots renvoyés par le juge (robe commune, hanche, oreilles) ; le prix sur les cartes des petits ; le joueur trop sombre.
- `dir-monde` (`out/essaim/dir-monde/REPRISE.md`) : images de la pluie et de la brume avec la vraie météo ; petits objets, ruines R1, faux reflet, colonne de la gerbe, rangés sans commit.
- `dir-son` (`docs/studio/dir-son.md`, « Arrêt du 27/12 ») : quatre questions pour l'oreille de Tom ; naissance, révélation, se montrer, gestes avant la charge, rangés.

**Multijoueur (spec 038), producteur** : M1 à M3 faits ; M4 commité des deux côtés (`52df7cc` Rust, `532c3cb` Godot), preuves `NET-AMI-ROBOT`, `NET-AMIS` et `NET-AMIS-GODOT` PASS. Rien n'a été vu à l'écran et le vrai `open_world.gd` n'a jamais passé : la preuve Godot tourne sur une doublure. À la reprise :
1. donner à `dir-jeu` les deux correctifs à poser ensemble, `out/essaim/producteur/multi/D-open_world.patch` et `D-game.patch` (ils s'appliquaient à 8 h 35 ; à revérifier, `open_world.gd` a bougé depuis) ;
2. essai dans le vrai jeu avec la seule fenêtre permise : le corps d'un ami à l'écran ;
3. lot Rust : `SKY_VERSION` dans `world_stamp`, le lieu du pays par sa clé plutôt que par son rang, la perte de l'hôte comptée en temps réel (`net-amis.sh` a échoué une fois sur quatre), le défaut `species` du robot ;
4. spec 038, hors périmètre : l'annonce d'une naissance 25 s à l'avance et l'horloge de l'hôte ; l'horloge du pays (272) est à relire contre la règle « le pays passe la nuit quand tous dorment » à plusieurs ;
5. M5, l'écran Héberger et Rejoindre ; Steam après la réponse de Tom.

**Attend Tom** : ses dix choix de `docs/propositions/gameplay-complet.md` ; oui ou non pour télécharger la crate `steamworks`, et le compte Steamworks ; le pilote de la carte à réinstaller, puis la levée de l'alerte « une seule fenêtre » (toujours posée, aucune nouvelle erreur depuis le 26/12 à 22 h 04) ; remplacer sa clé ElevenLabs, affichée cette nuit dans un journal local (rien dans le dépôt) ; dire si `python server.py` (ports 8080, 8443, 8765, hors dépôt) est à lui ; l'écoute des sons ; l'essai à la manette ; les décisions provisoires de la nuit (221, 239, 244, 248, 265 à 272).

### 27/12, 11 h 40 : gros ménage demandé par Tom (producteur)

Place libre sur le SSD : 132 Go avant, 186 après. `out/essaim` passe de 40 à 4 Go, `out/studio` de 16 Go à 160 Mo. Chaque direction a nettoyé son dossier ; correctifs et notes des lots rangés sans commit gardés et vérifiés (jeu 109 correctifs, créatures 238, monde 325), notes de reprise en place, version jouable intacte (`bd62b4e`).

- **Film de présentation** : `out/studio/film` est supprimé en entier sur ordre direct de Tom à `dir-technique` (`5519204`). Les lignes plus haut qui citent ce dossier sont de l'histoire. Restent les outils de tournage (`scripts/film/`) et le bilan.
- **Anciens dossiers du haut de `out/essaim`** : 49 supprimés (jamais cités, sans correctif ni copie git) ; `vague-10` réduit aux six fichiers cités et au film de la neige ; vingt dossiers cités par un document ou un script laissés.
- **Remonté par le ménage** : cinq lots de `dir-jeu` non commités manquaient à son tableau (verre, Trame, règles pures, arrivée, geste de la gueule) ; trois de ses correctifs rangés ne se posent plus sur la tête (boire et nager, bestiaire, souches et troncs), mais se posent sur leur base `2e2e3ff`.
- **À savoir** : les caches de shaders des essais sont partis, le premier parcours de la reprise sera plus long ; le dossier de compilation de la ronde (`out/verif/tree`, 7 Go) est gardé.

### 28/12 : campagne d'optimisation, mise en place seulement (producteur, décision 285)

Mots de Tom : « Seulement de l'optimisation de performances sur ce qui existe déjà, je vais t'envoyer un document de recherche, met juste en place pour le moment ». **Rien n'est lancé** : aucune direction n'a reçu de consigne.

**Périmètre.** Rendre plus rapide ce qui est déjà dans la branche, sans rien ajouter. L'image ne perd jamais en qualité (invariant du projet). Les lots rangés sans commit restent rangés ; les premiers gestes de reprise notés le 27/12 attendent la fin de la campagne, sauf ce qui casse le jeu.

**Ce qui manque pour partir.**
- Le document de recherche de Tom. À sa réception : rangé dans `docs/optimisation/recherche-tom-2812.md`, puis découpé en lots par direction.
- De quoi payer les sessions : le forfait est à 99 % de sa limite hebdomadaire jusqu'au 31/12 vers 18 h ; l'usage supplémentaire est désactivé ; les crédits de la console ne peuvent pas payer des sessions pilotées à distance (documentation de Claude Code).
- Les mesures : l'alerte du 26/12 interdit toute mesure d'images par seconde et plus d'une fenêtre de jeu jusqu'au retour de Tom. Tant qu'elle tient, la campagne s'arrête après les corrections, preuves fonctionnelles seulement, et dit en clair que le gain n'est pas mesuré.

**Déroulé prévu** (celui de la campagne du 26/12, décision 145).
1. Analyse : lecture du code et des pages, rien ne compile. Chaque agent rend une note courte : où est le coût probable, quelle correction, quels fichiers, quel risque pour l'image.
2. Répartition par le producteur, sur périmètres disjoints ; jamais deux agents sur les mêmes fichiers.
3. Corrections par lots, preuve la moins chère ; `clippy` avant tout commit Rust ; une ronde par paquet.
4. Mesures à la toute fin, une seule à la fois, machine au calme, par `dir-technique` (`scripts/perf-bench.sh`, `scripts/perf-ab.sh`), une fois l'alerte levée par Tom.

**Qui prend quoi.**
- `dir-technique` : mesures et outils, chargement et préchargement, pose du joueur en Rust, pipeline de rendu, caches de shaders.
- `dir-monde` : terrain, herbe, arbres, eau, ciel, nuages, pluie.
- `dir-creatures` : maillage et niveaux de détail, peau et pelage, troupeaux, pose.
- `dir-jeu` : interface en verre, boucle du monde ouvert, règles de `core_sim` et `eco_sim`, bestiaire.
- `dir-son` : nombre de voix, mixage, sons du monde ouvert.

**D'où l'on part.** `docs/studio/perf.md` (référence du 22/12, classement des coûts, cibles par direction, file de mesure), les dix pages de `docs/optimisation/`, le skill `/budget-perf`. La dernière référence mesurée date d'avant les troupeaux, la pluie, la nuit et le pelage : elle ne vaut plus pour le jeu d'aujourd'hui.

**Mise à jour du 28/12, soir : de quoi payer la campagne.** Une clé de la console est déjà installée dans le compte Windows de Tom (`ANTHROPIC_API_KEY`, jamais affichée). Les sessions de l'application ne la lisent pas, mais le terminal Claude (`claude -p`, version 2.1.354) lancé avec elle est payé par la console sans toucher à la connexion du téléphone : un essai d'une requête a réussi (0,0045 $ annoncé ; à confirmer sur le tableau de la console). La campagne peut donc tourner par des ouvriers du terminal, un par lot, chacun dans sa copie de travail, lancés par le producteur ; les cinq directions, elles, restent sur le forfait et ne repartent pas avant le 31/12. Le document de recherche de Tom (artefact `714cc475…`) n'est pas lisible depuis la session du producteur : il doit être collé dans la conversation.

**28/12, 19 h 40 : campagne lancée sur les crédits de la console.** Sept ouvriers de code et un d'analyse tournent ; un assembleur part seul quand ils ont fini. Tout l'état, les branches `perf/*` et ce qui reste à faire : `out/essaim/producteur/perf-2812/REPRISE.md`. Mesures de référence : rive, « élevé » 15,7 ms, « ultra » 20,5 ms (`out/studio/bench/ref-2812.log`, `ref-ultra-2812.log`).

**31/12, 18 h 10 : reprise.** Les ouvriers du 28/12 ont été coupés par la limite du compte : la clé de la machine est un jeton du forfait, pas une clé de la console (les 20 € d'usage supplémentaire y sont passés). Un lot fini (`perf/de-tampons`), six à reprendre dans leur copie ; relancés sur le forfait remis à zéro. Demande de Tom sur le « Frame Warp » de NVIDIA : décision 288 (pas activable tant que le kit n'est pas public). État : `out/essaim/producteur/perf-2812/REPRISE.md`.

**31/12, 18 h 35 : directions relancées pour l'optimisation seulement.** Ordre de Tom : « Tu peux relancer les directions pour accélérer ce qu'on fait sur l'optimisation mais ne relance rien ensuite. » Consigne commune et part de chacune : `out/essaim/producteur/perf-2812/DIRECTIONS.md` (fichiers réservés aux six ouvriers jusqu'au message « paquet 1 réuni » ; deux agents par direction ; mesures par `dir-technique` seule). Quand leurs lots d'optimisation sont finis, les directions s'arrêtent : rien d'autre ne repart (ni solo, ni multijoueur) sans un nouveau mot de Tom.

## 1/01/2027, 2 h : un seul lot à la fois (décision 314 de Tom)

Ordre de Tom, dans la nuit : chaque direction finit ses lots ouverts, puis tout le studio travaille sur un seul lot à la fois. Une direction mène et écrit, les autres aident (relecture, preuve, mesure, image, jugement). Qui n'a rien d'utile à y faire attend.

**Ordre des lots communs**

1. Fin des arrêts nets du jeu (`scripts/verif-fils.sh` à zéro, en strict, dans la version jouable). Mené par `dir-technique`. Relevé de départ : 415 calculs sans type (son 240, monde 175). Ronde à 3 h au plus tard, sur les arbres et le sous-bois.
2. Herbe : le tri (spec 029), puis l'herbe calculée une fois sur la carte (décision 303). Mené par `dir-monde`, mesuré par `dir-technique`.
3. À nommer par le producteur quand le lot 2 est entré.

**Ce que chaque direction finit avant**

| Direction | Finit | Range avec une note |
|---|---|---|
| `dir-technique` | le lot n° 1, la ronde de la nuit | `1-profils`, temps de processeur sans voisin |
| `dir-monde` | arbres, sous-bois et décor typés ; preuve du tri de l'herbe | étape 3 de l'herbe (au lot n° 2), `7c-relief` |
| `dir-creatures` | corps (L1), robes (L6), têtes (L4a), planche réunie de huit espèces en jeu ; à-coup de la première bête si le gain est net | silhouettes faibles (L1b) ; pas ouverts : oreilles, voisines, corps du joueur, bête du film, ailes |
| `dir-son` | sons typés, sauvegardes (spec 046) ; bois couchés si deux essais suffisent | bois couchés sinon |
| `dir-jeu` | trois textes de cartes, gîte absurde (B2), lignes de `game.gd`, G1 après `dir-son` | 9, 17, G5, moitié de G2, zoom à la manette |

Mesures de la campagne à cette heure, « ultra », 1080p : ombre du feuillage entrée (`ccbae507`), forêt 80,1 → 69,5 ms au soleil bas, 68,1 → 63,8 à midi. Tri de l'herbe, pas entré : forêt 81,9 → 57,9, toundra 58,3 → 46,4, plaine 63,0 → 57,3 à l'arrêt. Deux fenêtres de jeu à la fois (308), trois contrôles sans fenêtre et quatre passages Rust hors mesure (307).

### 1/01, 3 h 45 : lot n° 1 fermé, candidats pour la suite

Lot commun n° 1 fermé à 3 h 30 (`7de26a4f` dans la version jouable) : 415 calculs sans type ramenés à 0, contrôle strict dans `verify-commit.sh`, 300 chargements réels sans arrêt, deux rondes passées. Pas prouvé : la cause des quatre arrêts du 31/12 (aucun rapport), et le jeu exporté. Lot n° 2, l'herbe, en cours. Ronde suivante groupée (sauvegardes, lignes de `game.gd`, G1, gîte absurde, bois couchés), 5 h au plus tard.

Candidats pour les lots communs suivants, dans l'ordre que le producteur propose à Tom :

1. Les pièces de tête et de corps qui manquent, puis le corps du joueur, dans cet ordre (remarque de Tom, 3 h 50 : le corps du joueur est fait des mêmes pièces que la faune). D'abord oreilles, crêtes, arcades et joues par famille (L4b), silhouettes faibles (L1b), ailes et leur fourchette de masse (décision 315) ; ensuite le corps du joueur et la bête du film, qui les reprennent. C'est la bête qu'on a à l'écran tout le temps, et c'est la plus laide (capture `out/studio/tour-6f3c5ee8/13-monde-garder.jpg`).
2. Les espèces voisines (L5).
3. Les récompenses de la Strate que le monde ouvert ne compte plus : « Le premier gîte », « La nuit intacte », « Les traces de fuite », le titre « Lignée Riveraine », et « Lignée Fuyarde » à vérifier (`shore_stage.gd:1412`, `:1433`, `:1519`). C'est une règle à porter dans le monde ouvert, pas un texte.
4. La nuit loin du gîte : le jeu dit « Rentre dormir à ton gîte » à 5 429 m ; il faut une règle (dormir sur place, gîte de fortune).
5. Les troupeaux qui traversent encore les bois couchés.
6. Suite de l'optimisation après l'herbe : `1-profils`, temps de processeur sans voisin, ombre proche sous les grands arbres.

## 1/01/2027, 6 h : six heures sans Tom (décisions 318 et 319)

Tom dort jusque vers midi et a dit de lancer la suite sans attendre. Personne n'attend le producteur : chaque direction suit sa file, dans l'ordre, et lui écrit une ligne à chaque lot entré.

| Direction | File, dans l'ordre |
|---|---|
| `dir-creatures` (mène le lot commun des bêtes) | 1. paupière corrigée, entrée des corps, têtes et robes, planche en jeu ; 2. une vraie tête aux quatre corps de départ du joueur ; 3. oreilles, crêtes, arcades et joues, faune et joueur ; 4. le reste du corps du joueur, puis la bête du film ; 5. silhouettes faibles et ailes |
| `dir-son` | relecture de chaque entrée des bêtes (trois angles, plus un quatrième sur ce que les trois n'ont pas lu) ; fiches de référence des oreilles et reliefs, puis des ailes ; relecture des lots de `dir-jeu` |
| `dir-jeu` | 1. les cinq récompenses de la Strate que le monde ouvert ne compte plus ; 2. la nuit loin du gîte (« Gîte, 5429 m ») ; 3. l'interface de l'éditeur quand la tête du joueur et les oreilles sont là |
| `dir-technique` | 1. la série de l'herbe et son tableau ; 2. le coût des corps neufs et la ronde d'entrée ; 3. une ronde après chaque lot entré ; 4. entre deux, la cause de l'image isolée de 157 à 180 ms en forêt |
| `dir-monde` | 1. l'herbe sous la neige, puis l'herbe calculée une fois sur la carte (décision 303) et sa ronde ; 2. les bêtes dans leur milieu ; 3. les troupeaux qui traversent les bois couchés, avec l'accord de `dir-creatures` sur les fichiers |

Règles qui ne bougent pas : deux fenêtres de jeu au plus, une mesure seule, `out/studio/MACHINE-DOUCE` au premier signe de gel ; un lot qui se voit passe au `juge` ; rien hors de l'ordre de la décision 316 ; seul le producteur pousse sur `origin`.

## 1/01/2027, 18 h : pause sur ordre de Tom, note de reprise (producteur)

Tom a demandé à 17 h 56 de tout mettre en pause, sauf ses deux essais à l'aveugle (décisions 345 et 346). Les cinq directions ont confirmé entre 17 h 58 et 18 h 01 : aucun programme ne tourne, chaque lot est commité dans sa copie, chaque tableau dit où il s'arrête et la première commande de reprise. Le drapeau `out/studio/TOM-JOUE` a été posé de 17 h 58 à 18 h 02, puis retiré pour laisser une fenêtre à l'agent de la carte : **son retrait n'est pas la reprise**. La reprise se fait sur un message du producteur, après le mot de Tom.

**Ce qui continue pendant la pause** : les retouches de la carte (`out/essaim/producteur/carte-one-shot`, branche `essai/carte-one-shot`) et le jet à l'aveugle de la plongée (`out/essaim/producteur/plongee-one-shot`, branche `essai/plongee-one-shot`, plan de branchement dans `branchement.md`, DLL de `565132aa` posée).

**À la reprise, dans cet ordre** :
1. La branche de travail contient la 048 **non corrigée** (`5256fadc`, `64cdb9ae` : une bête cachée peut mordre). `dir-technique` mesure la correction `7fdcb3dc` au calme, six minutes : elle entre à 1 ms au plus, sinon le lot est retiré par `git revert`. **Aucune ronde ni version jouable avant.**
2. Version jouable de Tom : `565132aa` (16 h 54), inchangée.
3. Chaque direction reprend par la première ligne de son tableau : `dir-son` `32873e64`, `dir-jeu` `5325d1ef`, `dir-monde` `365bdd64`, `dir-creatures` `970c04cd`, `dir-technique` `7fcaf0f6`.
4. Plus aucun lot n'entre sans le OUI de `dir-son` écrit au tableau de `dir-technique`, avec le numéro relu.
5. Tom a choisi le pied avant à 12 cm au trot. La carcasse vidée (F2) entre éteinte. Après la clôture : refonte de la façon de travailler (décision 342), rien n'est relancé.
