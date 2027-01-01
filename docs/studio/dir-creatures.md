# Direction Créatures : tableau

> **Fermé le 1/01/2027 (décision 349).** Ce tableau garde l'état du 1er janvier et ne s'écrit plus : le chantier en cours est dans [chantier.md](chantier.md), les lots rangés dans [reste-a-faire.md](reste-a-faire.md).

Session `dir-creatures`. Périmètre : `godot/locomotion/**`, `godot/creature/**`, `godot/flight/**`, `crates/creature_core/**`, `crates/creature_mesh/**`. Tenu à jour à chaque lot ; une session coupée repart d'ici.

## Pause du 1/01, 18 h, à la demande de Tom : où chaque lot s'arrête

**Rien ne repart avant le message de reprise du Producteur.** Aucun de ces lots n'est entré dans le jeu. Tout est commité dans sa copie, jamais sur la branche de travail. Détail et consignes : `out/essaim/dir-creatures/allure/L1b-NOTES.md`, à la fin. Ce tableau passe avant celui d'en dessous.

| Lot | Dernier numéro | Où il s'arrête | Première chose à la reprise |
|---|---|---|---|
| **Tête de l'Éventail** (spec 047), avec l'onglet de `dir-jeu` | `a9439ca7` sur `allure/crane`, DLL `allure/crane/dll/a9439ca7.dll` | oui sous conditions de `dir-son`. `creature_mesh` et clippy verts ; les cinq autres crates, `FURKEYS`, `FILS` et `HEADLESS-CHECK` pas rejoués ; deux images dues. En fenêtre, `gape` reste figé à la sortie : cause supposée, pas prouvée (le semis du duvet et `_close` s'attendent), peut-être déjà dans le jeu | `allure/crane/REPRISE.md` : le petit banc de blocage, le correctif à part, puis `final.sh` ; ensuite `dir-jeu` (`trame/fusion`) fait photos et juge |
| **Carcasse entamée** (spec 054), plaies | `f94af366` sur `carcasse/e0` | plaie et gestes acceptés au banc par le `juge`. La carcasse vidée (F2) n'est pas finie : éteinte, limite écrite dans `creatures-mort.md` | `allure/carcasse/entree.sh` sur ce numéro exact (`BITES`, `FILS`, monde ouvert), copie autorisée par `dir-technique` ; puis `dir-son`, départ `75721404` |
| Carcasse, le geste qui mord, tire et avale (E5) | `567b1813` sur `carcasse/e0` | écrit, **jamais lancé**. Se branche après l'entrée de la règle et du pont de `dir-jeu`, sans attendre la marche | `allure/l4a/e5.sh a --meals=15:31`, puis `slab:7` et `46:40` |
| Petits corps ronds couchés, et coude en broutant | `69074694` et `36117f4d` sur `carcasse/e0` | pose : 9 corps, 0 défaut sur le vrai code, 149 corps sur 160 inchangés, chute de justesse (0,098 pour 0,10), 6,7 ms une fois à la mort, sans la peau. Broutage : **jamais compilé dans sa forme finale**. Pas une image | `allure/carcasse/mesure-pose/` : coût sur la peau et fautes avant et après ; puis essais sur les fichiers commités, clippy, DLL, images |
| **Poitrail** (spec 045, règle 28) | `c9b41d78` sur `allure/poitrail` ; dernier essayé `aee4da49` | refusé par `dir-son` à 17 h 15 : la carène file sous le cou des bêtes à cou bas. Correction écrite, **jamais compilée**. Crânes : rouge sur la chair du matin (11 ratés), aucun verdict sur la chair finale. Échasses, +8,1 % de triangles, accepté | ôter `allure/l6/passage/PAUSE`, puis `bash carene.sh figee carene1` dans `allure/l6/` |
| **Marche** (décisions 325 et 326) | `dbe6ce8f` sur `allure/marche`, puis `7a735e90` sur `allure/marche-suite` ; dernier prouvé et filmé `9a0a80fa` | pattes arrière réglées en jeu sur six prises. **Choix de Tom, 1/01 : pied avant à 12 cm au trot, comme avant** ; remis, **jamais compilé**. Poignet à 124° et non 136 : l'ancien chiffre suivait un appui raté. S31 trop pressée en montée, plafonnée à 15 % au-dessus d'Alexander, pas prouvé. S37 en descente pas reprise. Entre après les plaies | prouver `dbe6ce8f` seul, DLL propre, puis `dir-monde` filme S03 et S31 au trot |
| **Oreilles** | `64c1823c` sur `allure/oreilles-pose` | essais verts et planche acceptée, oui de `dir-son` ; **jamais vues en jeu** | réunir l'Éventail définitif, suite entière, images en fenêtre |
| **Ours** | `b880e924` sur `allure/ours-oreilles` | deux essais rouges (creux du front, cinq ours sans un repère) ; œil à 7 % **jamais compilé** | `allure/l4a/variantes.sh`, puis `ours.sh essais` et la planche |

Ordre d'entrée : Éventail et onglet, poitrail dès qu'il est bon, plaies, oreilles, ours, marche. `dir-technique` demande avant chaque entrée le oui de `dir-son` sur le numéro définitif.

## Allure des bêtes (depuis le 31/12, décisions 293, 294, 296) : priorité du moment

[Spec 045](../specs/045-allure-des-betes.md). Dossier : `out/essaim/dir-creatures/allure/`.

| Étape | État |
|---|---|
| Relevé chiffré, 40 mondes, 2 033 espèces | **fini** (`releve/passage-1/resume.md`) ; outil `allure` commité sur `allure/releve` (`03f6929`), 272 essais verts, à réunir avec L1 |
| Trois fiches de référence corrigées | **commité** (`8a02f52`) |
| Planche « avant » (`bd62b4e`, 1080p, « élevé ») | **faite**, 27 bêtes (`avant/images/*.jpg`) ; à reprendre avec l'« après », même cadre, plus une série face à un joueur de 15 kg (`avant/REFAIRE.md`) ; `juge` : **3 admises sur 27**, sauvages 11,0 sur 20, joueur et film 3,9 (`avant/JUGE.md`, grille de l'« après » dans `GRILLE-JUGE.md`) |
| L1 bâti, masse, refus | **accepté**, `151c654a` sur `allure/l1b`, quatre relectures, essais verts ; avant-bras refait sur de vraies mesures d'os (2,05 → 1,02 fois l'humérus), chasseurs et charognards sur sabots 22,9 → 0,5 % à 15 kg. Pas fusionné : attend L6. **Jamais vu en jeu**, silhouettes seulement |
| L6 robe et œil | **accepté et relu**, `9cce8f21` sur `allure/l6`, réuni dans `allure/l4a` ; motif net sur 63 % des bêtes à poil, sur la couleur affichée. Ensuite : bord des paupières (`allure/l6/PAUPIERE.md`), points G1 à G5 (`allure/l6/REPRISE.md`) |
| **Entrée de la faune** : bâtis, têtes, robes (L1, L4a, L6) | **entrée le 01/01**, `37064fd2` ; tous les essais et les six contrôles du monde verts, 47,0 ms en forêt contre 49,0 au témoin, `juge` 12,3 sur 20 contre 10,3 (`allure/l4a/JUGE-uni.md`). Dans la version de Tom depuis 9 h 04 (`dcd3ecac`). Suite : les trois lignes dessous, puis S41, oreilles, poil du crâne, yeux, S15 et S36 trop proches |
| **1. Vrai bout du museau** (spec 047, règles 13 et 14) | **entré le 1/01**, `fe82f8e2`, ronde réussie, dans la version de Tom. Charge de S15 filmée : 2,9 cm dans le joueur au contact, contre 7,2. `juge` : net progrès, mais tête tendue le nez entre encore 0,2 s, et les antennes du joueur traversent la gueule (hors de la règle 13, noté dans `docs/a-auditer.md`). S49 vue de profil : bonne. Reste : nage et broutage en images |
| **2. Poitrail, épaule et cuisse** (spec 045, règle 28) | première forme **renvoyée sur image** (S31 : toujours un ballon, creux au milieu, rayures cassées). Nouvel essai écrit, `9e5e0f53` sur `allure/poitrail` : pointe d'épaule reculée, omoplate en plaque, carène au milieu ; **jamais compilé**. La robe (`730b2c84`) touche toutes les bêtes rayées et se juge à part. Essai des mille têtes : l'ancienne chair échoue aussi dès que la grille bouge de 1 %, décision à prendre sur l'essai |
| **3.** Vraie tête du joueur (spec 047, règles 1 à 12 ; choix de la tête, spec 052), l'Éventail d'abord | forme **figée** le 1/01, vue au banc avec ses oreilles (`allure/crane/planche-eventail-5.jpg`) ; plafond de bouche par type et part d'écran écrits, `c5fe587b` sur `allure/crane`, **essais pas passés**. Le numéro définitif du `4b` va à `dir-jeu` |
| **5.** Marche accroupie des bêtes sauvages (décisions 325 et 326, sur la branche) | écrite et relue, empreinte des espèces posée, `589c67e8` sur `allure/marche`. S03, S31, S37 et S41 restent les mêmes bêtes ; les `sloper` à tronc en carène et tête en coin baissent de 31 %, coût accepté. Reste : bornes, vitesses face aux corps du joueur, marche du joueur inchangée au bit près, relevés pour `dir-son`, images |
| Paupières fines pour toute la faune | à ouvrir après l'Éventail : le code neuf ne sert qu'à sa tête, les bêtes gardent l'anneau épais |
| **5 bis.** Carcasse entamée, morceaux E et F ([spec 054](../specs/054-la-carcasse-entamee.md), décision 333, demande de Tom) | E0, le banc d'image, lancé (branche `carcasse/e0`) ; forme d'une bouchée proposée à `dir-jeu`. Passe devant la tête des ours, mise de côté sur `allure/tete-ours` (`8124770d`, un essai rouge), et devant les volants |
| **6.** Tête des ours (S15, S36) : taille, gorge, œil, et narine de toutes les bêtes | plan `allure/l4a/TETE-S15.md` ; écrit, `86e0a16a` sur `allure/tete-ours`, **jamais compilé**. Leur bouchée raccourcit de 5 % (décision provisoire 331, sur la branche) : trois relecteurs, et la charge de S15 à refilmer |
| **7.** Petits volants, à deux avec `dir-monde` ([spec 053](../specs/053-un-ciel-habite.md), décision 332) | spec corrigée et acceptée par `dir-monde` (`9b13b1bf`) ; trois relecteurs à passer ; rien d'écrit en code. Commence après l'Éventail, la marche, le poitrail et les oreilles |
| L4c reliefs de tête, puis mouvement (genou, descente de la tête) | après ; notes dans `allure/L1b-NOTES.md` |
| L1b silhouettes faibles | **rangé** (décision 314), `4507f206` sur `allure/l1b`, pas fusionné : genoux, pieds d'oiseau, belette, loutre, sauteuse faits ; fouisseur et parts à moitié ; **deux essais rouges sans cause connue** (carcasse, monde 3 qui perd 6 espèces), dernière retouche pas compilée. Reprise : `out/essaim/dir-creatures/allure/l1/L1B-RANGE.md` |
| **4.** L4b oreilles, puis mouvement et crinières | principe accepté (`allure/oreilles-2/planche-4-face.jpg`) ; pied, bords et bouts refaits, `613d7dd6` sur `allure/oreilles`, **jamais compilé**. Planche 5 avec les vraies bêtes du jeu ensuite ; rien n'entre avant que tous les types soient finis |
| Corps du joueur, bête du film, silhouettes faibles, ailes, L2, L5, L7 | pas ouverts ; L5 prend aussi les espèces qui s'étendent vers un milieu étranger au leur |

## Campagne d'optimisation (depuis le 31/12, décisions 285 à 291)

Seulement de l'optimisation, prouvée dans le monde ouvert. Les lots rangés le 27/12, plus bas, ne reprennent pas sans un mot de Tom.

| Lot | État |
|---|---|
| Trame : pose lue une fois par image, os proches et cadrage gardés | **commité** ; script de l'écran de 2,75 à 0,77 ms (gueule) et de 3,02 à 1,11 ms (yeux), relevé sans affichage sur machine chargée ; calculs identiques sur 80 750 points et 2 050 cadrages, `headless-check.sh --start=trame` PASS. Aucun effet sur le monde ouvert ; aucune image prise |
| Petites bêtes de la rive (7-D) | **arrêté** par la décision 291 : reste sur la branche `perf/creatures-libre` (`151df4e`), non réuni ; gain très faible |
| **4-G première moitié (gel à la première ailée)** | **fini**, `4439211`, mesuré en forêt « ultra » par `dir-technique` : espèce 9 de 219-236 à 167-172 ms, espèce 31 de 95-115 à 49-53 ms, le niveau d'avant le paquet 1 |
| Calculs typés dans les scripts lancés sur des fils | **commité**, `dbd577d2` ; `headless-check`, banc du montage et corps identiques PASS ; `world-check` en file, `veil_birth_proof` à relancer après la pose de la DLL |
| **Préchauffer la première créature** au chargement | en cours, `perf/chauffe` ; la première coûte 124 à 141 ms en toundra, les suivantes environ 5 |
| 7-A, 2-F, 4-B, 4-E | plans prêts (`out/essaim/dir-creatures/perf-prep/ORDRE.md`), **après l'allure** : paquet 1 réuni et ronde PASS (`2a4b5f1`). Pose des bêtes mesurée le 31/12 : 8,3 → 7,0 ms pour 24 bêtes et le joueur en « ultra » ; la carte graphique limite, le gain ne se voit pas encore à l'image (`out/studio/bench/h1-*.log`). `motor` à 35 µs : 2-F utile |
| 2-H (rayon au sol) | **abandonnée** : `motor` à 35 µs par corps, sous le seuil de 40 |
| 4-F, 4-G seconde moitié | écartées, sauf mesure contraire |

## À lire en premier : arrêt du 27/12, par où reprendre

Tom a arrêté la journée le 27/12 au matin. Rien ne tourne, aucune copie de travail ouverte. Notes et correctifs : `out/essaim/dir-creatures/A-REPRENDRE.md` ; constats du `juge` : `juge/2026-12-27-matin.md`, dans le même dossier.

**Fait et commité le 27/12** : marche (`4059ab7`), peaux et organes (`21e2feb`), bestiaire (`85e4404`, `fd92768`), corps morts (`12130e4`), clarté des robes (`0d6c9f6`), pelage (`c94f7d1`), portées (`5f5c3c9`), lueur du bulbe (`7a95430`). Le `juge` renvoie les cinq lots du matin (3,5 à 6,5 sur 10).

**Pas prouvé** : le pelage et la course jamais vus en mouvement dans le jeu ; nuit sans lune ; bestiaire à la souris et à la manette ; nuance de robe du petit « Comme toi » pas posée.

**À reprendre, dans cet ordre** (rien de commité pour les trois premiers) :

1. Une seule robe pour toutes les pièces, et l'aile qui se plie : `teintes/tout.patch`, contrôle des couleurs encore en échec. Dire aussi au roux de ne plus être un orange de jouet, et au dos replié de faire des voiles, pas des lames.
2. Peau de la hanche et de l'épaule : `hanche/en-cours.patch` ne tient que R7 (pattes avant) ; le défaut est mesuré, la correction pas commencée.
3. Oreilles des mammifères et cornes : `oreilles/en-cours.patch`, jamais compilé.
4. Corps morts : poser le tronc au sol d'abord ; pédoncules, œil, ailes, points encore allumés.
5. Pelage au contour, puis pupilles et museaux, puis pieds au trot et dans la pente.
6. Portées : trop de petits fidèles après la cinquième génération (`portees/suite.md`).

## Lots du 26 et du 27/12

Cinq lots en cours depuis 21 h 20 (décision 170), fichiers disjoints. Détail de chaque lot, correctifs et prochain geste : `out/essaim/dir-creatures/REPRISE.md`.

| Lot | État | Correctif (hors du dépôt) |
|---|---|---|
| D1, plans de corps | commité, dans la version jouable depuis la ronde de 21 h 36 ; vu au pas dans le monde ouvert (« élevé », 1080p) : `juge` **à reprendre**, trois tiennent presque (araignée, fourmi, mante), quatre non ; suites : masse bornée (décision 200), cuirasse (R4), pièces (R11 de la spec 023) | |
| Masse des arthropodes (décision 200) et retrait du tirage (décision 202) | **commité** (`1cee20d`), dans la version jouable depuis la ronde de 23 h 50 (`f189c0a`, PASS) ; **dû** : petit relevé des graines refusées (`monde 12`), film pour le `juge` après R11 | |
| **Juge, 27/12, 8 h 12 : les cinq lots du matin sont à reprendre** | marche 4,5 ; peaux et têtes 5 ; pelage 6 ; clarté 6,5 ; morts 3,5. Trois défauts d'abord : pièces d'une autre couleur que le corps et couture à la hanche ; têtes sans oreilles ; morts dont le tronc ne repose pas au sol. Les photos ne montrent ni l'aile à plat ni l'œil fermé qu'annonce `12130e4` | en cours : `teintes/`, `hanche/`, `oreilles/` ; ensuite les morts, le contour du pelage, les pupilles, les pieds au trot (`juge/2026-12-27-matin.md`) |
| R6 : marche, cou en fuite, patte d'amont, numéro de patte | **commité** le 27/12 : 151 essais, pose du pont égale à `rig.gd` à 2 mm sur les sept corps, planches regardées (`cuisse/planche-cou-fuite.jpg`, `sc-versant.jpg`, `sc-nage.jpg`) ; **dû** : le mouvement vu en jeu, `juge` | dir-jeu enchaîne avec « boire » (`rig/drink.rs`) ; dir-son peut lire la patte de chaque pas |
| B2 : la bête en 3D et sa silhouette (spec 035) | **commité** le 27/12 : 4 essais sur 104 corps, `SHEET: PASS`, planches regardées (`bestiaire/planche.jpg`, `voiles.jpg`) ; second passage **commité** le même jour (cachée, elle arrête son calcul ; ailées cadrées sur l'aile repliée ; corps sans patte refusé ; planche de huit bêtes, `bestiaire/planche-quart.jpg`) ; **dû** : l'écran qui l'appelle, souris, manette et bête en mouvement, `juge` | B4, dir-jeu |
| D2, têtes, bouches en étoile comprises | **commité** le 27/12, accepté sur planches du banc ; **dû** : le jeu, après la DLL (yeux d'un corps grandi, famille Dalle) | |
| Lot 1 : R4 (matière, cuticule, tatou, tortue), R9 (organes, nageoire de queue) | **commité** le 27/12, organes vus dans le monde (1080p, plein écran), matières et têtes vues au studio en vraie peau ; **dû** : `juge`, varan en carreaux et triton craquelé (lot 2), tige des branchies encore plastique (lot 3), corps mouillé puis à demi sec, raccords et œil la nuit | |
| Peaux (font jouet) | cause trouvée (`peaux/diagnostic.md`) ; pelage C5a refusé, refait, **commité** le 27/12, vu au studio seulement ; **dû** : une bête à poil vue en jeu, mouillé, `juge` ; ensuite R2 et C5 | `pelage/` |
| Corps presque noir (Producteur, 27/12) | **commité** le 27/12 : plancher de clarté, vrai brun, mouillé à la moitié, pastilles à la couleur de midi ; `robe_check.gd` PASS sur 694 apparences, planche regardée (`clarte/planche.jpg`, 1080p, « élevé ») ; **dû** : `juge`, nuit sans lune | R2 : lumière du corps la nuit |
| Corps mort (spec 034) | **commité** le 27/12 : pose et chute bonnes sur coureur, bipède et tortue (images regardées, banc Godot, plein écran seul) ; **dû** : corps à longues pattes en arche (tronc versé à 64°, deux essais ratés, `mort/reprise-godot.jpg`), points lumineux encore allumés, arthropodes jusqu'à R11 ; appelé par personne tant que `dir-jeu` ne tue pas | |
| R7, pattes avant du joueur | rangé, pas commité ; essais en partie verts | `hanche/en-cours.patch` |
| R6a, repli de l'aile | rangé, pas commité, jamais vu dans le monde | `teintes/aile.patch` |
| K3, pose en Rust | correctifs jamais empilés ni compilés sur la branche | `k3/`, notice `k3/branchement.md` |
| Muscles du jeu | commité (`7af5f89`) ; `juge` du 27/12 : **refusé** (fibres 6, ventres 4, tendons 5, matière 6, trois corps 4) ; deuxième version acceptée au banc, à voir dans Godot | `muscles/muscles.patch` |
| K1, K2, K4, R1 | commités | |

**Prochains lots :** R2 (peaux au soleil), puis `species_kin` (spec 018, règles 71 à 75 et 79), après R4 et D2.

Ordre ensuite : reste de R6, R9, R8, R2, R3 (après R4 : même `species.rs`), R5, C4, C5, K3. Les têtes relèvent de R4 et D2 dans la spec 023 (R2 y est la brillance).

## Ce qui ne tient que par les anciens corps (décision 172, 26/12)

Lu dans le code, rien d'essayé, rien de supprimé.

**À régler d'abord, avant le bestiaire** : une partie ne garde pas ses espèces. Le fichier garde la graine, la cellule et le corps du joueur (`open_world.gd:51`) ; les bêtes se refont de la graine à chaque ouverture (`herds.rs:192`). Une mise à jour du générateur change donc les bêtes d'une partie commencée, et `SPECIES_VERSION` n'est écrite dans aucune sauvegarde : seul un test la lit. La règle « une espèce rencontrée reste la même » demande de garder la recette en octets (`dir-jeu`, avec la spec du bestiaire et E4).

| Ce qui reste d'avant | Qui s'en sert encore | Si on l'enlève |
|---|---|---|
| Promesse « un corps sauvegardé ne change pas » (spec 023 : R7, R8, note sous les lots) | des preuves sommet par sommet à chaque lot | **gain tout de suite** : promesse levée, il suffit qu'une ancienne partie se charge |
| Ancienne grammaire `species_body`, `species_drawn` | aucun script du jeu ; `build_proof.gd:179`, exemples et tests | simple après R0, qui met de vraies espèces au banc ; `Sketch::draw` reste, le tirage actuel l'appelle |
| Lecture des formats de recette 1 et 2 (`codec.rs`) | anciennes parties seulement | une vieille partie ne s'ouvre plus : **avec l'effacement**, pas avant |
| Chasseuses fixes : `fixed_bodies.gd`, `families::{hunter, ambusher, plunger}` | la rive, quand le tirage manque (`shore_cast.gd:63`) ; quelques essais | la rive sans tirage n'a plus de chasseuse : à garder tant que ce repli existe |
| Corps d'exemple 0, 1 et 2 (`samples.rs`) | bancs de marche, de nage, de peau, tests du pont | bancs à refaire sur de vraies espèces : souhaitable, un par un |

**À ne pas prendre pour des restes** : les quatre corps de départ (`families.rs`, exemples 3 à 6) sont ceux du joueur et de ses secours (`shore_stage.gd:232`, `open_world.gd:202`). Les empreintes des tests gardent le déterminisme, pas les anciens corps : une empreinte se change avec sa raison, elle ne s'enlève pas. `families::heir` est l'héritage de la cellule, une règle du jeu.

## Où part le temps de la carte graphique (`dir-technique`, 26/12, 4 h 23, à lire avant de choisir un lot)

Un seul passage, au calme : toundra de la naissance à l'arrêt (`24,23784`, graine 1), « élevé », 1080p, version `04e7cc7`. Une famille cachée à la fois, dans la même fenêtre. Total **34,3 ms** (quatre témoins : 34,1 à 34,5) ; 13,7 M de triangles, 4 180 appels. Il faut passer sous 33,3 ms partout, viser 16,7.

| Rang | Famille | Gain si elle disparaît | Où | Triangles (vue + ombres) | Appels (vue + ombres) |
|---|---|---|---|---|---|
| 1 | **Herbe** (`cover.gd`, `grass.gdshader`) | **13,9 ms** | mouvement 11,1 ; prépasse 3,0 ; ombres 0,6 | 5,5 M + 1,5 M | 1 790 + 690 |
| 2 | **Sol** | **8,3 ms** | passe opaque 6,4 ; prépasse 2,0 | 0,6 M + 0,7 M | 10 + 60 |
| 3 | **Ombre du soleil**, toutes familles | **5,2 ms** | 4,0 à la dessiner, le reste à la lire | 6,1 M | 1 830 |
| 4 | Bois entiers (arbres et sous-bois) | 3,9 ms | ombres 2,9, déjà comptées au rang 3 | 1,4 M + 3,0 M | 500 + 1 010 |
| | dont arbres / sous-bois | 2,8 / 0,6 ms | | 0,5 + 1,4 M / 0,7 + 1,5 M | 100 + 770 / 320 + 240 |
| 5 | Lissage (FSR2) | 1,0 ms | | | |
| 6 | Éclairage global (SDFGI) | 0,9 ms | | | |
| 7 | Corps du joueur / 24 bêtes au plus | 0,7 / 0,3 ms | | 0,1 + 0,2 M / 0 + 0,5 M | |
| 8 | Profondeur de champ, lacs, mer | 0,4 / 0,2 / 0,2 ms | aucun lac dans la vue | | |

- **La passe « mouvement » (13,4 ms) est la plus chère** : elle redessine ce qui bouge, donc l'herbe au vent. Piste, pas vérifiée : le programme de sommet y calcule la place d'aujourd'hui et celle de l'image d'avant, donc le vent et ses lectures deux fois par brin, en plus de la prépasse.
- Occlusion ambiante, SSIL, SSR, brume volumétrique, halo : rien de mesurable ici.
- Les familles se recouvrent (les arbres comptent aussi dans l'ombre) : ces gains ne s'additionnent pas. Un seul lieu, de jour, sans pluie : la forêt et la nuit auront un autre ordre.
- Ce que le passage ne dit pas : la part des sommets et celle des pixels dans l'herbe.

**Conclusion pour vos lots** : les bêtes et le corps du joueur pèsent à peine 1 ms de carte graphique. Vos gains sont au processeur, sur les gels : la pose des bêtes ailées (127 à 140 ms chacune).

## Campagne performances (26/12, décisions 145 et 147)

Phase 1 faite : quatre notes en lecture seule dans `out/essaim/dir-creatures/perf/` (`maillage.md`, `recette.md`, `peau.md`, `mouvement.md`), avec lignes de code, risque et preuve. **Les gains sont des estimations** sauf mention « mesuré ». Rien pour la rive seule.

- **Gel des bêtes ailées** : `VeilRig.add_bones`, boucle GDScript sur tous les sommets, refaite à chaque bête alors que le résultat ne dépend que de l'espèce (confirmé au banc sur l'espèce 42, puis corrigé : K1).
- **Par image** : dans le monde ouvert, le joueur et les 24 bêtes sont posés par `rig.gd` (0,62 ms par corps mesuré) au lieu de la pose Rust (0,05 à 0,07), pour une raison périmée. Gain estimé : 7 à 13 ms par image.
- **Carte graphique** : 60 000 triangles visés par bête, sans niveau de détail, même à 130 m.
- L'image à 138 ms n'est pas la pousse du duvet : c'est celle de la première naissance d'un groupe. Environ 100 ms y restent sans cause prouvée.

**Lots de la phase 2, fichiers disjoints** (en cours depuis le 26/12, 04:15). Cible du producteur : aucune pose au-dessus de 30 ms.

| Lot | Contenu | Fichiers | Preuve | État |
|---|---|---|---|---|
| K1. Voiles | os des ailes et grille des voiles gardés par recette ; un seul objet de rayon réutilisé | `locomotion/veil_rig.gd`, `veil_cloth.gd`, `creature/scripts/veil_sheet.gd` | tableaux égaux entre gardé et recalculé, sur deux bêtes ; trace de voile égale | **fini** : `95ca439`, `46fad88`. Monde ouvert, graine 1, machine chargée : première ailée 247 ms puis 110, suivantes 212-309 puis 17-44. `wing_bones` (`26d67f0`) sert dès la prochaine DLL. Pas vérifié dans l'éditeur ni sur la rive en fenêtre |
| K2. Peau par espèce | maillage, tri des sommets et teinte des paupières montés une fois, puis préparés en fond ; buée partagée ; duvet posé seulement près de la caméra | `creature/scripts/living_skin.gd`, `organs.gd` | mêmes octets de surface avec et sans mémoire ; film d'approche pour le duvet | commité : mémoire par espèce, préparation en fond, buée partagée, `shader_bones`. Monde ouvert, graine 1, machine chargée : première à duvet 54 ms puis 28, première ailée 87, les 22 autres 11 à 30. Reste le duvet posé de près seulement (`k2/k2-4-duvet-pres.patch`) : film d'approche à faire, faute de mémoire vidéo |
| K3. Pose et corps | `rig.gd` accepte le moteur de la faune par `lead`, `crest` compris ; `feet_mesh` ignoré au recentrage ; météo cherchée une seule fois ; ensuite, pose à chaque image et fin de l'allègement une image sur deux | `locomotion/rig.gd`, `creature.gd` | `--rig=both` ; recentrage, menace et nage regardés | recentrage commité (`760f315`), à voir en course ; pose Rust en cours ; branchement chez `dir-technique` (T1, T5) |
| K4. Rust | empreinte d'une peau (exemple `mesh_print`) **avant tout le reste** ; vue calculée une fois par œil ; peau en pousse qui écoute l'arrêt ; index réduits pour les bêtes lointaines | `creature_core/src/senses.rs`, `creature_mesh/src/{field,refine,mesher,coat,lib}.rs`, `lod.rs` et exemple neufs | empreintes égales avant et après, même machine ; niveaux de détail : paires d'images à 10, 30 et 80 m | à faire ; les niveaux de détail se branchent après K2 |

**En réserve, après les lots en cours** : une validation au lieu de deux par mise à l'échelle (`fauna.rs`, après D1) ; motif plus rapide à résultat égal (`coat.rs`, après D2) ; peau sans le `discard` de l'éditeur (`skin.gdshader`).

**Écarté** : baisser la fréquence des bêtes lointaines (invisible seulement au-delà de 32 m par m/s) ; couper écailles ou plis au loin (l'image change).

**Cinquième agent, lots en cours, dans l'ordre** : D1 plans de corps (`out/essaim/dir-creatures/diversite/CONSIGNE-D1.md`), D2 museaux (`museaux/CONSIGNE-D2.md`), C4 cornes et oreilles (`diversite/CONSIGNE-C4.md`). D1 ne partage aucun fichier avec K1 à K4 ; D2 attend K4 (`coat.rs`). Les copies `faune-os/tree` et `museaux/tree` peuvent être jetées : leurs correctifs, identiques, s'appliquent sur `HEAD`.

## Reprise à neuf (25/12/2026)

Historique : [archives/dir-creatures-2212.md](archives/dir-creatures-2212.md).

### Fait et prouvé

| Quoi | Commit | Preuve |
|---|---|---|
| Pose calculée en Rust par défaut, corps hors écran sautés | `f00bb44`, `c6c61d3` | vérification, banc : 6,15 ms à 1,29 ms pour sept corps |
| Pattes au repos : chaque patte se range une fois, un `footfall` est un vrai pas (spec 015, lot 1) | `4c4f186` | dans la DLL et la version jouable `414768f` ; `--rig=both` au repos : aucun écart ; film regardé |
| Vitesse de pointe : corps hérité de 19 kg à 9,5 m/s au lieu de 14,4 (lot 2, décision 95) | `077582b` | même DLL ; tests Rust ; jamais jugé à la main par Tom |

### Fait, pas prouvé jusqu'au bout

| Quoi | Commit | Preuve | Manque |
|---|---|---|---|
| Manger et boire (spec 015, lot 3) | `bdde1a0`, `7f22e87` | tests Rust, clippy, `HEADLESS-CHECK: PASS`, `SHORE-CHECK: PASS`, film regardé, `juge` : accepté à la 2e itération (quadrupède 8,5, échasses 7,5, dalle 7) | **non branché** : demande écrite chez `dir-jeu` ; jamais vu de derrière à la caméra de jeu ; détails : tête de la dalle qui ne hoche pas en buvant, mastication peu visible de loin, cuisse des échasses à plat pour la chair |
| Personne sous la montagne, course et saut | `7b7a5eb`, `b49b103` (`dir-technique`), puis le garde du bassin en saut | banc de pentes de 30 à 65° et marche, 8 corps, 60 et 20 images/s : 0 image sous le relief, 0 pied sur le plan d'eau (joueur : 1 593 avant) ; films identiques ; `SHORE-CHECK: PASS` | jamais vu sur une vraie pente de la rive ; garde du saut : DLL à la prochaine ronde |
| Squelette affiché sans la peau, D5 | `48aed7f` | banc `--bones` : PASS, 28 choix, 58 à 64 ms au pire ; `HEADLESS-CHECK: PASS` ; `lot-os/images/planche-os.png` regardée | **non branché** : demande écrite chez `dir-jeu` ; `juge` : accepté (squelette 7, choix 8, passage 7, familles 9) ; à reprendre : tige à yeux des échasses sans crâne, os plat sous les côtes de la dalle, ailes de l'éventail en fils droits ; montage de la peau : encore 37 à 306 ms d'à-coup (`LivingSkin.dress`) ; temps à confirmer au calme |
| Yeux posés à la place visée (décision 104) | `07cf3a6` | tests `creature_core`, `creature_mesh`, `core_sim`, `godot_bridge`, clippy ; `HEADLESS-CHECK: PASS` et `SHORE-CHECK: PASS` avec la DLL du lot ; écart de plus de 5 mm : 7,8 % des places à 0 ; planches regardées (`lot-peau-yeux/planche-herites.png`, `planche-places.png`) | s'applique aux corps existants dès la prochaine DLL, jamais regardé en jeu (contrôles sans image) ; `juge` pas passé ; un chasseur du ciel sur 47 corps a un œil déplacé de 64 mm ; bouche sur la tête : 32 mm d'écart en médiane, 124 au pire, laissé tel quel ; œil à 200 % au pied d'un pédoncule laid ; certaines places des échasses cachées par une patte |
| Bipède ou quadrupède, D3 (décision 103) | `bbd2269` | tests `creature_core`, `creature_mesh`, `core_sim`, `godot_bridge`, clippy ; marche, course, virage et repas filmés au banc ; planches et films regardés (`lot-appuis/iter-2-*.png`) ; `HEADLESS-CHECK: PASS` avec la DLL du lot ; `juge`, 2e itération : **refusé** (bras 8, marche des échasses 7, course de la dalle 6,5 ; croupe de la dalle sans queue 5, course des échasses) | **à corriger avant de brancher** : échasses à deux pattes en course (pied levé 43 mm sous le sol, course « à genoux », tronc qui bascule), dalle sans queue (croupe à raccourcir ou à effiler). **Non branché** : clé `supports` du pont demandée (`pont.md`), bouton et prix chez `dir-jeu` ; en descente, foulée des échasses encore 169 mm derrière la masse ; deux pattes et queue basse refusées dans 6 cas sur 66 ; bras du chapelet confondus avec la bouche de loin |
| Queue choisie, D2 (décision 102) | `b95a4b8` | tests `creature_core`, `creature_mesh`, `core_sim`, `godot_bridge`, clippy ; `HEADLESS-CHECK: PASS` avec la DLL du lot ; marche filmée sur 28 corps ; planches regardées (`lot-queue/planche-iter2.png`, `planche-queue-arriere.png`) ; `juge`, 1re itération : refusé pour le port « basse », corrigé et tenu par un test ; 2e itération : **accepté** avec réserve (sur la dalle et l'éventail, « basse » raccourcit la queue d'un tiers) | **non branché** : boutons, prix et `lines_ranked` demandés chez `dir-jeu`. Garde mince au départ de la marche : dalle longue-basse 3 mm environ une fois sur huit (le corps s'écrase de 6 cm, cause dans la pose, non trouvée), chapelet 6 à 14 mm sur 20° de pente. Laid : queue dressée à travers l'aile de l'éventail, membrane tirée par la queue basse, bosse de l'éventail sans queue. Environ 0,4 % des espèces tirées au hasard changent de corps. `--rig=both` : l'éventail s'écarte déjà entre Rust et GDScript, 2 à 85 mm selon le banc, cause inconnue |
| Pose libre des yeux et de la bouche, D6 (décision 101) | `bec0e20` | tests `creature_core`, `creature_mesh`, `core_sim`, `godot_bridge`, clippy ; `HEADLESS-CHECK: PASS` avec une DLL d'essai ; grille regardée sur quatre familles (`lot-pose/grille-tout.png`) | **non branché** : `TrameSim.spots` demandé dans `pont.md`, visée chez `dir-jeu` ; environ 2 % des yeux posés de 2 à 24 cm trop loin quand une patte ou un pétale passe devant (`coat.rs`, `skin_along`), un œil de tronc encore tourné selon son attache (`placed_eyes`) : à corriger avant la visée ; quelques points isolés sur les pétales de la Dalle |
| Choix de squelette et de chair, D1 (décision 96) | `bece3f5`, pont `30fa712` | tests Rust, 1 024 combinaisons valides par famille ; planches regardées | **non branché** : prix et boutons (`dir-jeu`) |

### Textures de peau et d'ailes (23/12, passe close à 14 h)

En jeu : couleurs franches et peau mouillée plus claire (`skin.gdshader`, `skin_presets.gd`), motifs d'aile irréguliers et accordés à la peau (`wing_coat.gdshaderinc`). Preuve : `SHORE-CHECK: PASS` sur l'état livré ; `juge`, 2e itération : peau acceptée avec réserve (6 partout), ailes acceptées avec réserve (ouverte 8, repliée 5, naturel 6, raccord 6, couleur 6). Les dernières teintes (faune froide, pattes du joueur hérité) ont été retouchées après le `juge` et regardées par la direction seule. Images : `out/essaim/dir-creatures/peau-1/planche-terne.png`, `coureuse.png`, `herite.png`, `peau-ailes/planche-ensemble.png`. Page : `docs/systemes/creatures-peau.md`.

**Non fini :**

- Terne : gain modeste. Saturation mesurée avant les dernières retouches : joueur hérité +8 %, « Roux » 0 %, Aplomb +20 %, pour +30 % visés. Le dos du joueur hérité et du « Roux » reste sombre, la brillance mouillée faible, l'Aplomb fait un peu céramique peinte.
- Ailes : motif peu lisible repliée et à 15 m ; ambre en plein soleil, rayons raides ; ouverte à 15 m à l'ombre, celle du joueur hérité ressort moins qu'avant.
- Raccords (lot 2) : rien de fait. Piste non vérifiée sur image : dans `skin.gdshader`, `knot` et `limb` changent d'un coup d'un os au suivant (`UV2.x`).
- Variété dans une même espèce (lot 3) : rien de fait ; repris par la spec 018, lot E4.
- Pas regardé dans l'état livré : contre-jour, ailes mouillées en « Roux », vue de l'éditeur, le jeu lui-même. Affût absent du banc. Coût : peau 14,4 à 14,6 ms par image avant comme après, ailes non mesurées ; à confirmer au calme.

### En cours (un arbre et un dossier par lot, `out/essaim/dir-creatures/`)

| Lot | Dossier | Contenu |
|---|---|---|
| E2, spec 018 : vingt espèces distinctes, deux faunes | `especes-2` | commité ; voir « Clôture du 25/12 » |

### Fixé à la main, à retirer (Tom, 23/12 : toute la faune est tirée de la graine de la partie)

| Élément | Où | Par quoi le remplacer |
|---|---|---|
| Trois essences de chasseur (Coureuse, Affût, Aplomb) : masse centrale fixe (37,7, 51,4 et 37 kg), règles de forme et de vitesse | `fauna.rs`, `HunterKind` | une façon de chasser portée par une espèce tirée ; règles chez `dir-jeu` (spec 018, règle 26) |
| Corps de chasseur entièrement fixes, servis si la partie n'est pas tirée ou si le pont manque | `godot/creature/scripts/fixed_bodies.gd`, `shore_cast.gd` `recipe` | l'espèce tirée, toujours |
| Corps de repli quand aucun essai ne tient | `fauna.rs`, `safe_hunter` et fin de `species_drawn` (le chapelet) | retirer une autre graine |
| Matière de peau, œil, duvet et tailles d'écaille des chasseurs : un préréglage par genre (n° 5, 4, 3), échelle fixe ; seules les couleurs et le motif sont tirés | `skin_presets.gd` `walker`, `shore_cast.gd` `BODIES`, `shore_stage.gd` `_step_draw_runner` | `Looks.species` (lot E2, en cours) |
| Organes « hunter » posés de la même façon sur les trois genres | `organs_heritage.gd`, clé `organs` | organes de la recette |
| Timbre de voix par préréglage (`voice`), tiré seulement par individu | `skin_presets.gd` | tiré de l'espèce, avec `dir-son` |
| Visage des bêtes à mât (boule, trois gros yeux jaunes), encore posé sur les chasseurs de la rive ; retiré des espèces tirées (remarque de Tom, 23/12) | `organs.gd`, `_plan_face` | les yeux de la recette, agrandis dans le tirage si le regard ne se lit pas |
| Cinq familles de teinte pour toute la faune | `fauna.rs`, `HUES` | palette du lot E2 |

Le corps du joueur et ses quatre familles de départ ne sont pas concernés : c'est lui qui les façonne.

### Reste à faire, dans l'ordre

1. Lot 3 : image dans le jeu, de derrière, une fois branché (la DLL est posée).
2. D3 : course des échasses et croupe de la dalle (ci-dessus), puis D4 jambes, l'écart Rust et GDScript de l'éventail (`RIGDIFF`, présent aussi sur les corps hérités), la dalle qui s'écrase de 6 cm au départ de la marche, la bouche visée sur la tête (avec son shader).
3. Ailes dressées à la verticale (cause trouvée : couchées le long du dos, elles suivent le corps qui s'incline comme la pente, 73° sur 65°) qui barrent l'écran contre une pente très raide : `out/essaim/dir-jeu/preuve-images/camera-pente.jpg`, à rejouer par `run.sh` du même dossier (vue « pente »). Le joueur y a été posé par un outil : à confirmer en jeu d'abord.
4. Squelette d'abord : D4 jambes (à plat, sur les doigts, sur la pointe) ; attention, `supports.rs` fixe les angles de la patte du bipède.
5. D1, points à revoir : le cuir pèse mais ne se voit pas ; l'éventail grand ou cuirassé ne fait plus que planer ; dalle petite, courte et cuirassée : sprint à peine au-dessus de la croisière.
6. Pic à la naissance d'un corps (`take_skin` jusqu'à 240 ms, habillage 65 ms), relectures compactes du pont, `BodyRig.lead` pour l'Affût et l'Aplomb.
7. Un joueur à moins de 5,5 m/s peut être dépassé par la Coureuse tirée (5,7 m/s au plus bas) : à trancher avec `dir-jeu`.

### À regarder (bancs, 1152×648 pour les films, pas des images du jeu)

- Pattes au repos : `out/essaim/dir-creatures/lot-015-1/repos.avi`, `planche-repos.jpg`.
- Manger et boire : `out/essaim/dir-creatures/lot-repas/iter-2/repas.avi`, `planche-boire.png` ; `lot-repas/planche.png`, `echasses-boivent.png`, `dalle-prise.png`.
- Tailles, pattes, muscles, corpulence : `out/essaim/dir-creatures/lot-d1d2/planche-d1-*.png` (quatre familles).

### Clôture du 25/12 à midi, à lire en premier

Rythme de la prochaine session : décision 139 (lots d'une heure, une image regardée puis commit, le retour de jeu de Tom passe avant tout). Aucun agent ne tourne.

**Commité, dans le jeu dès la prochaine DLL :**

- C1b, os et têtes de la faune : monde ouvert ouvert sans erreur (petite fenêtre, qualité 0, graine 1, 24 bêtes). Silhouettes au banc : `faune-os/silhouettes-4-2312.png`, `silhouettes-4-7841.png`, `chasseurs.png`. **Jamais vu avec la peau, ni en mouvement, ni passé au `juge`.** Avis de l'agent : 18 et 17 corps crédibles sur 20. Faible : même museau plat en bec de canard, presque rien que des mammifères et des oiseaux, ni oreilles ni cornes, n° 19 de 7841 raté.
- Nage : ligne d'eau, nez levé, pattes et queue noyées. Lac du monde ouvert : PASS, 30 s de nage ; images `nage/nage-avant-apres.png`. Reste : la dalle et la faune lourde gardent le garrot dehors ; éventail et dalle traînent les pattes sans pagayer ; pente raide pas acquise (chapelet, pattes hors de l'eau) ; la dalle remonte de 7 cm en une image après une plongée ; quai et houle jamais essayés.
- Lampe de nuit (`b8829fe`) : vue à 15 h, jamais la nuit. Fuites à la fermeture (`d8c6849`).

**À corriger d'abord :** chaque naissance d'une bête ailée fige l'image environ 0,24 s (graine 1, planeur de 214 kg, machine chargée), contre 0,04 s pour les autres. Cause non cherchée. La bête à cuir de la graine 1 n'existe plus : le tirage a changé, `dir-jeu` peut recompter les 56 espèces.

**D1, plans de corps nouveaux (26/12) : commité.** Araignée, scorpion, coléoptère allongé, fourmi, mante, scolopendre, cloporte, avec leur tête, leurs yeux et deux crochets par patte ; détail dans [creatures-faune.md](../systemes/creatures-faune.md). Preuves : tests de `creature_core` et `creature_mesh`, planches du banc regardées (`planches-d1/tetes-9.jpg`, `pente-9.jpg`), quatre relectures. **Jamais vus avec leur peau, ni en mouvement dans Godot, ni passés au `juge`** : il faut la prochaine DLL. Faible : scorpion trop étroit et petites pinces, coléoptère proche d'un staphylin ; en mangeant au sol, fourmi, scolopendre et cloporte y entrent un peu, araignée et scorpion restent 15 cm trop haut. Au désert, ni cloporte ni échassier au niveau −1, cause non cherchée.

**Hors de la branche, gardé dans `out/essaim/dir-creatures/` :**

- Pas de serpent : `rig` refuse un corps sans pattes.
- D2, cinq familles de museaux : rien de fait, seulement un outil de banc ; suite dans `museaux/etat.txt`.

**Ordre ensuite :** lots R de la spec 023, puis D2, C4 (oreilles et cornes, avec ADR), C5 (robes et peaux), C6, C7.

### Pour reprendre (25/12)

**Priorité depuis le retour de Tom du 25/12 : [spec 023](../specs/023-corps-credibles-et-catalogue.md)** (créatures trop irréelles, pas assez diverses ; bien plus de pièces, communes à la faune et à l'éditeur). Tom autorise trois éclaireurs. Fiches versées dans `docs/references/` (`anatomie-mammiferes`, `anatomie-aquatique`, `pieces-de-surface`). **Lot C1, la chair : commité**, page [creatures-chair](../systemes/creatures-chair.md), images `out/essaim/dir-creatures/chair-1/chair-banc.png` et `chair-marche.png` ; dans la version jouable depuis la ronde de 7 h 06 (`04f7f98`, PASS) ; vu avec la peau sur la rive le 25/12 (qualité 2, 15 h, journal sans erreur) : la chair se voit peu sur le corps du joueur, couvert par ses voiles repliées. **Marche, pieds et têtes (C2, C3) : commité**, pas encore dans la version jouable. Images au banc `chair-2/{corps,pieds,tetes,galop}.png` ; dans Godot avec la peau, `chair-2/verif/` (douze instants de marche, joueur et chasseuse sur la rive), journaux sans erreur. Aucune bête du jeu n'a encore ces têtes : il leur faut un museau (C1b). À reprendre : nuque trop ronde, petits yeux, carnivore et omnivore trop proches, corne sans matière (`pont.md`), 12 corps sur 72 encore reliés par la peau entre deux pattes (os croisés au tirage). Les « pattes en anneaux » venaient des plis d'articulation de `skin.gdshader` : adoucis (avant et après : `chair-2/verif/plis-1.jpg`). À corriger au lot C5 : le grain qui saute au genou en arête droite ; les robes au même motif très contrasté partout, à assombrir au dos, éclaircir au ventre et éteindre sur les pattes et le museau. Le `juge` du point 5 n'est pas passé.
Contrat des lots d'espèces, cibles chiffrées : `out/essaim/dir-creatures/especes-2/CONTRAT.md`. Ordre du producteur :

1. **Taille et carrure selon le niveau : commité, pas branché dans le jeu.** Décision 125. Six suites `creature_mesh` et clippy verts, relancés sur l'état commité. Silhouettes : `especes-2/silhouettes-1-2312.png`, `silhouettes-1-7841.png` (tirées avant la dernière retouche des palettes et du niveau 0). Pas passé au `juge`.
2. **Plans de corps variés (statures) : commité, pas branché dans le jeu.** Treize statures, quotas tenus sur 100 mondes, faune de vingt complète face aux quatre corps de joueur, tailles jusqu'à 48. Images : `especes-2/silhouettes-2-2312.png`, `silhouettes-2-7841.png`, `joueurs-2.png`. Pas passé au `juge`, jamais vu en mouvement. Face à une dalle ou des échasses, la carrure tient toujours, la hauteur pas toujours.
3. **Lisibilité et traits étranges : commité, pas branché dans le jeu.** Anse, boule, fourche et flèches retirées ; yeux d'un sixième de la tête au moins. Planches Godot avec la peau (ancienne chair) : `especes-2/planche-3-2312.png`, `planche-3-7841.png`. L'agent juge 23 corps crédibles sur 40 ; la direction est plus sévère : pattes en anneaux, épines dorsales presque partout, trop de têtes en boule ou en trompe. **Pas tenu** : à 15 m, 7841 n° 8 se perd dans l'herbe, n° 4 et 5, 2312 n° 14 et 19 ressortent mal. Suite : lot C1b, contrat `out/essaim/dir-creatures/faune-os/CONTRAT.md`.
4. **Glissade : commité, pas branché.** Demande à `dir-technique` dans `pont.md` : `out/essaim/dir-creatures/glissade/monde.patch`, avec la prochaine DLL. Images : `glissade/ruban-avant-apres.jpg`, `seq-b.jpg`, `banc-3.jpg`. À revoir : corps un peu figé pendant la glisse, à juger en mouvement ; bipède face à l'aval encore haut ; ni poussière ni éboulis ; `rig.gd` ne l'a pas, donc ni l'Affût ni l'Aplomb ; le trébuchement (`wobble`) ne se voit toujours pas.
5. **Puis le `juge`** sur deux planches de vingt, graines 2312 et 7841.

**Monde ouvert, retours de `dir-jeu` (25/12)** : les espèces tirées y vivent depuis `cacd4fd` (graines 1 et 2).

- Duvet : gel à la naissance corrigé (`2456a3b`, ronde PASS à 8 h 41) ; `dir-jeu` mesure 30 à 40 ms par bête au lieu de 1,65 s. **Reste** une image à 138 ms pendant la pousse du premier duvet d'une peau (148 et 18 ms à mon banc), cause non cherchée.
- Bête à cuir (graine 1) : crédible. Échassier à duvet (graine 2, 23 kg) : faible, corps en œuf, cou en tuyau, articulations en boules ; confié à C1b. Son duvet se lit comme une peau lisse : lot C5.
- Robes trop blanches : clarté à plafonner à 205 sur 255 dans le tirage (provisoire, pas mesuré) ; confié à C1b.
- Lanière de peau entre les deux pieds d'un bipède : corrigée dans le maillage (C2), à revoir en jeu ; reste à écarter les pattes croisées au tirage.
- Prévenir `dir-jeu` quand le tirage est stable : ils recomptent les 56 espèces.

- Banc des planches : `especes-1/banc-b/tout.sh`, à copier dans `especes-2` ; son `banc.sh` pointe encore sur l'ancienne copie `peau-ailes/tree`, à remplacer par `especes-2/tree`.
- Ménage du 25/12 : dix copies de travail retirées. Banc de voilure jamais commité gardé dans `peau-1/banc-voilure` et `peau-ailes/banc-voilure`.
- Ensuite : E3, E4. Accord avec `dir-jeu` pour E4 : `core_sim::fauna` donne graine, traits, climat ; `creature_mesh::species` rend corps, robe et numéro d'essai ; la référence du joueur est sauvegardée avec l'espèce.
- Squelette, premier lot après la faune : la course des échasses à deux pattes. Banc et mesures : `lot-appuis/banc/`, `rapport.md`.
- Un agent ne copie pas `godot/.godot` (refusé par une règle) : Godot refait le cache de l'arbre par `--headless --import`.
- `dir-jeu` a quatre branchements de cette direction en attente : manger et boire, squelette affiché, queue, pose libre (après `TrameSim.spots`).

### Leçons de la nuit

1. **Temps perdu** : les parcours complets et les vérifications en file (plusieurs jamais finis), et une borne de vitesse de la Coureuse réglée à tâtons en quatre essais, faute d'avoir mesuré d'abord le corps le plus lent possible.
2. **A bien marché** : un contrat écrit (noms, entrées, sorties, fichiers de chacun) avant de lancer deux agents ensemble ; ils se sont emboîtés du premier coup.
3. **À garder** : la parité par traces rejouées, qui prouve le Rust sans attendre la DLL ; un arbre par agent dès que deux touchent la même crate.
4. **À changer** : écrire le branchement chez l'autre direction en même temps que le lot, sinon la pièce attend ; passer le `juge` au premier film, pas à la fin.
5. **À changer** : grouper les demandes de DLL ; `--rig=both` ne veut rien dire tant que la DLL est plus vieille que le code, un message devrait le signaler.

## Demandes reçues

| De | Demande | État |
|---|---|---|
| `dir-jeu` (23/12) | `footfall` devrait donner la patte (un entier par patte), pour que `footstep(leg)` évite le même son deux fois | demandé |
| `dir-jeu` (23/12) | Motif de robe sur les ailes : l'éditeur envoie déjà `motif`, mais `wing.gdshader` (après la ligne 117) et `veil.gdshader` ne le lisent pas ; seul « Uni » s'y voit. Images : `out/essaim/dir-jeu/editeur2/img/planche-motifs.jpg` | fait : les cinq motifs se lisent aile ouverte, peu repliée ; à revoir dans l'éditeur |
| `dir-jeu` (23/12) | `Creature.setup` fige l'image 0,30 à 0,53 s quand une chair neuve est posée dans l'éditeur (peau déjà prête) : à étaler ou à passer hors du fil principal | demandé |
| `dir-jeu` (23/12) | Os et robe vus par le `juge` (5 et 6 sur 10) : ailes repliées en faisceau d'aiguilles plus long que la queue, orbites en anneaux détachés du crâne, ni bassin ni omoplate lisibles ; pattes arrière vertes et épines roses quelle que soit la teinte ; « Uni » garde des rayures. Images : `out/essaim/dir-jeu/editeur2/img/` | demandé |
| `dir-jeu` (23/12) | Pattes trempées presque noires : essayer `* 0.45` au lieu de `* 0.2` à `skin.gdshader:545` (non essayé) | fait : `* 0.36`, saturation 1,35 |
| `dir-jeu` (23/12) | Première prise à 1,27 s de médiane, cible 1,2 : dans `feeding.gd`, `State.LOOK`, essayer `var wait := 0.15 + 0.3 * sqrt(_neck)` au lieu de `0.3 + …` (gain estimé 0,15 s, non essayé) | proposé |
| `dir-jeu` (23/12) | Boire : la bouche ne lape jamais, quatre approches sur quatre rendent `miss` (corps hérité, bord à 0,55 à 0,95 m). Cause non cherchée, peut-être dans la visée de la rive. Relevé : `out/essaim/dir-jeu/repas2/water-after.log`, banc `water.gd` | à chercher par `dir-jeu` d'abord |
| `dir-monde` (23/12) | Le bout lumineux de l'antenne bave dans les flous d'objectif (profondeur de champ, bougé). Cause probable, non essayée : le voile translucide (`veil.gdshader`) n'écrit pas la profondeur. Image : `out/essaim/dir-monde/objectif/lot2/juge/` (`antenne`) | mineur |
| `dir-jeu` (23/12) | Joueur et chasseurs sous le relief : rayons partis de plus haut. Diagnostic : `out/essaim/dir-jeu/retours/diagnostic-rive.md` | fait, `7b7a5eb` |
| `dir-jeu` (23/12) | Squelette d'abord, D2 à D6 : `docs/systemes/trame-squelette-dabord.md`, sections 3 et 5 | « Reste à faire » 4 |
| `dir-jeu` pour `dir-monde` (22/12) | Pose de corps couché pour la carcasse échouée | plus tard |
| `dir-son` (23/12) | Un signal par instant du repas (`bite`, `chew`, `lap`, `swallow`, `lift`) | fait : signal `Creature.fed`, à relier par `dir-jeu` |
| `dir-technique` | Saut vers le haut d'une pente : corrigé dans `walker.rs` (`b49b103`, DLL à la prochaine ronde). Votre banc, 60 images/s, joueur : le plus bas passe de −2,49 à −0,23 m à 50°, de −5,81 à −0,72 m à 65°. Le reste est dans vos fichiers : 1) `rig/trunk.rs`, `clear_ground` sort dès que `self.flying`, vrai pour un simple saut : le laisser agir quand `motion.air == Flight` hors de l'eau et sans voilure ouverte ; 2) la hauteur suit `floor_height`, le sol de l'image d'avant (0,33 m de retard à 65°) : `locomotion/motor.gd`. Banc et journaux : `out/essaim/dir-technique/saut/banc/` (`run.sh`, `apres-60.log`) | fait : garde du bassin en saut (0 image dessous) ; le retard d'une image ne se voit plus, le garde le rattrape |

- `dir-son` (26/12), ne bloque pas : **la foulée au galop est trop rapide**, une fuite sonne comme un roulement boiteux au lieu d'un galop. Vrais contacts : 4,0 foulées par seconde à 83 kg et 2,6 à 555 kg ; Heglund et Taylor (4,19·M^-0,15, `docs/references/science-du-vivant.md`) donnent 2,2 et 1,6 au passage trot-galop. Point supposé, pas essayé : `Gait::advance` de `crates/creature_mesh/src/rig/gait.rs`, où `stride` est bornée par `1.25 * reach / duty`. Le son suit les contacts, rien à y changer ; après la retouche, `dir-son` refait la mesure (`out/essaim/dir-son/pas-preuve/freins.py`).

## Relevé de ronde (`dir-technique`, décision 89)

(vide)

## Pistes de performances reçues de `dir-technique` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-technique/perf/`. Gains estimés sauf mention « mesuré ».

1. **`Creature.setup`** (`locomotion/creature.gd:170-211`) : 24 à 43 ms par bête, 113 à 122 par ailée, mesuré ; un gel par naissance. Partager par espèce ce qui ne dépend pas de l'individu, étaler le reste ; les `Clock.mark` disent quel poste coûte.
2. **Ailes** (`veil_rig.gd:230`, `add_bones`) : boucle GDScript par sommet, 175 à 195 ms mesurés dans l'éditeur. J'écris la fonction du pont (lot T4) et je vous donne le point de branchement ; de même pour la boucle de `living_skin.gd:353`. Ne pas les réécrire de votre côté.
3. **Régime allégé** (`creature.gd:585`) : ne s'applique jamais sous 60 images/s, donc pas quand on en a besoin.
4. `living_skin.gd:517` : huit tableaux hachés à chaque naissance pour retrouver le duvet. `veil_rig.gd:128` : un objet par rayon d'aile et par image. `creature.gd:709` : `find_children` sur tout l'arbre toutes les 600 images.
5. Fermeture : une peau en pleine pousse n'écoute pas l'arrêt et peut bloquer plusieurs secondes (déduit du code). Il faut un drapeau lu entre deux étapes dans `creature_mesh` ; je le brancherai.
