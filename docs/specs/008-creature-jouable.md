# 008 — Créature jouable : la première nuit

**Statut :** à faire. Spec écrite le 22/12/2026, choix provisoires à valider par Tom.
**Source :** `docs/propositions/le-jeu-complet.md` (sections 2 à 4), `corps-et-competences.md`, spec 005, décisions 18, 27, 30, 31, 34 et 40 à 52.

## But

La plus petite tranche de l'âge du Souffle : dix minutes d'un seul tenant, solo, sur la rive existante. On sort de l'eau, on mange, on boit, on échappe à une chasseuse, on passe la rivière, on trouve un gîte avant la nuit, et à l'aube **on choisit lequel de ses petits on devient**.

**Le but donné au joueur, en une phrase :** « Trouve un gîte avant la nuit. »

Tous les chiffres sont des points de départ, regroupés dans un seul fichier de réglages Rust.

## Déroulé visé

| Temps | Ce qui se passe |
|---|---|
| 0:00 | Première inspiration, premiers pas sur la rive. Fin d'après-midi |
| 0:40 | Premier arbuste secoué, premier repas, puis boire |
| 2:30 | La Coureuse s'annonce, charge, renonce |
| 4:30 | Croissance : le corps grandit, l'allure change |
| 5:30 | Passage de la rivière, par le gué ou à la nage |
| 6:30 | Le gîte (conduit dans un talus) ; on y pond |
| 7:30 | La nuit et le froid tombent |
| 8:00 | Aube : trois petits, on en choisit un |
| 8:30 à 10:00 | Le nouveau corps, la Coureuse de nouveau, bilan |

## État initial

- **Terrain :** un carré de 240 m au centre du paysage proche (`godot/landscape`). Départ rive gauche, gîte rive droite, à environ 90 m.
- **Joueur :** créature à quatre pattes de 3 à 6 kg au départ, bâtie par `creature_core::plan::Plan`, limites lues dans `Capabilities`. Stade 0.
- **Réserves** (0 à 10 000) : faim 6 000, soif 5 000, chaleur 10 000, matière 0. Souffle plein.
- **Monde :** 14 arbustes à fruits, 20 touffes de larves, 1 gué, 1 gîte, 5 plaques de hautes herbes, 1 Coureuse à plus de 60 m, 1 Lamelle (éclat de verre, décor sans règle). Places tirées de la graine de la partie, le gîte et le gué étant toujours atteignables.
- **Répit :** aucune chasse pendant les 90 premières secondes.

## Commandes

| Action | Clavier-souris | Manette | Action Godot |
|---|---|---|---|
| Marcher | ZQSD ou flèches | Stick gauche | `creature_left/right/up/down` |
| Regarder | Souris | Stick droit | `look_*` |
| Courir (maintenir) | Maj | Gâchette droite | `creature_run` |
| Bondir | Espace | A | `creature_jump` |
| Se tapir (maintenir) | Ctrl | Gâchette gauche | `creature_crouch` |
| Agir : secouer, manger, boire, pondre, se reposer | E ou clic gauche | X | `creature_act` |
| Choisir un petit | 1, 2, 3 ou ← → puis E | Croix, puis A | `choose_1` à `choose_3` (existantes) |
| Pause | Échap | Start | existante |

- Touches physiques (AZERTY et QWERTY). Une seule action contextuelle : la cible la plus proche dans un cône devant la tête.
- Nager est automatique dès que l'eau dépasse 60 % de la longueur de patte.
- Maintien ou bascule pour courir et se tapir, dans les options.

## Règles

| Règle | Valeur de départ |
|---|---|
| **Mouvement** | Celui de `godot_bridge/src/walker.rs`, déplacé côté simulation. Croisière, sprint, saut, souffle : `Capabilities`, jamais un nombre écrit à la main |
| **Faim** | Pleine à vide en 8 min, plus le coût des efforts |
| **Soif** | Pleine à vide en 6 min. Boire : +2 000 par seconde, sans pouvoir courir |
| **Réserve à zéro** (faim ou soif) | Souffle maximal réduit de moitié, puis mort après 90 s |
| **Manger** | Secouer un arbuste fait tomber 2 ou 3 fruits (+900 faim, +500 soif, +700 matière) ; il repousse après l'aube. Larves : +600 faim, +900 matière |
| **Bruit** | Courir ou secouer s'entend à 25 m, marcher à 8 m, se tapir à 2 m |
| **Se cacher** | Tapi dans les hautes herbes : invisible au-delà de 3 m, sauf si la chasseuse vous voyait déjà y entrer |
| **Croissance** | À 10 000 de matière : stade 1, une seule fois. Longueurs × 1,15, capacités recalculées. La matière revient à 0 |
| **Pondre** | Au gîte, stade 1, faim et soif au-dessus de 3 000. Sans partenaire (décision 42) |
| **Repos** | Après la ponte, maintenir l'action : la nuit passe en 20 s |
| **Horloge** | Crépuscule à 6:30, nuit à 7:30, aube à 10:00 si l'on ne se repose pas |

### Trois dangers

| Danger | Signal | Règle | Parade |
|---|---|---|---|
| **La Coureuse** | Insectes muets, puis cri bas et corps tassé pendant 1,5 s au moins | États : errer, flairer, suivre, avertir, charger, renoncer. Son corps est une recette : sprint 10 à 25 % plus rapide que le joueur, durée de sprint plus courte. Elle renonce à bout de souffle, à l'eau profonde ou après 12 s. Première morsure : blessure (vitesse − 20 % pendant 60 s) et elle lâche. Deuxième dans ce délai : mort | Garder du souffle, bondir au moment de la charge (la morsure rate tant qu'on est en l'air), herbes, eau |
| **Le courant** | Écume, grondement, feuilles qui filent | Vitesse de l'eau lue dans la table de la rivière ; on dérive selon l'immersion et la masse. Nager vide le souffle ; vide, on boit la tasse et l'on perd 1 000 de chaleur par seconde | Le gué (lent, à découvert) ou la diagonale à la nage |
| **Le froid de la nuit** | Lumière rasante, buée, frisson | Hors du gîte : − 100 de chaleur par seconde la nuit, le double si mouillé (30 s après l'eau), moitié si tapi. À zéro : mort | Le gîte ; à défaut, se tapir au sec |

### Deux récompenses

1. **La croissance.** Le corps grandit à l'image, la foulée et le saut s'allongent, le guide dit ce qui a changé (« tu cours plus vite : 6,1 → 6,8 m/s », valeurs réelles).
2. **Le choix du petit.** Trois petits au gîte, chacun avec **une** différence, tirée de façon déterministe parmi : pattes plus longues, pattes palmées, muscles du bond, torse et souffle plus grands. Le premier dépend de ce qu'on a le plus fait (courir, nager, bondir). Chacun montre son geste, avec un gain et un coût calculés par `Capabilities`. Le petit choisi atteint le stade 1 en 20 s.

### Mourir

- **Avant la ponte :** reprise à la rive de départ, faim et soif à 5 000, stade gardé, Coureuse éloignée, horloge conservée (ramenée avant le crépuscule s'il est passé).
- **Après la ponte :** la vue rejoint le gîte à l'aube, avec **deux** petits au lieu de trois.
- Cause affichée en une phrase, contrôle rendu en moins de 5 s.

### Fin de tranche

90 s après le choix, ou dès que l'on sème la Coureuse avec le nouveau corps : bilan (nuit passée, petits vivants, morts, distance), puis « Continuer librement », « Recommencer » ou « Menu ».

## Passage depuis la cellule

1. Le joueur se divise au quatrième palier (`lineage_tier` = 6) et garde une ébauche. Le serveur émet `ShoreReady`.
2. L'eau baisse pendant 15 s, les autres cellules s'éloignent, plus rien ne menace. Godot affiche l'Étiage court : lumière qui monte, son qui s'étouffe. La grappe pluricellulaire viendra plus tard s'insérer ici.
3. Le joueur maintient `creature_act` 3 s : c'est la première inspiration (`Breathe`). La vue passe du blanc de l'eau à la rive ; le paysage a été chargé pendant l'étape 2.
4. **Héritage,** fonction pure `inherit(cellule, site) -> recette` :

| Cellule | Créature |
|---|---|
| Contour allongé / rond | Tronc long et fin / court et épais |
| Nombre de Battants | Longueur et muscle des pattes |
| Taille du Grenier | Torse plus gros, réserves qui baissent moins vite (15 % au plus) |
| Taille de la Braise | Part de fibres rapides |
| Pigment de la livrée, s'il existe | Teinte de la peau |

Le résultat reste entre 3 et 6 kg, avec un sprint d'au moins 5 m/s et une nage d'au moins 0,8 m/s : l'héritage colore, il ne condamne pas. Un accès direct (`-- --creature`, et une entrée de menu une fois la rive atteinte) évite de rejouer la cellule.

## Qui fournit quoi

**Rust (règles, serveur local)**
- `core_sim`, nouveau module `shore/` : monde, horloge, réserves, nourriture, bruit, Coureuse, mort, ponte. Aucune dépendance à Godot. Entiers partout, sauf le mouvement.
- **Table de la rivière** en entiers, une ligne tous les 50 cm : axe, demi-largeur, niveau, profondeur au centre, vitesse. Elle est la référence ; un test la compare à `river_x`, `river_half` et `water_y` de `ground.gd` (écart de 10 cm au plus).
- Les règles sont **planes** (x, z) : la hauteur du sol ne sert qu'à l'affichage dans cette tranche.
- `Command` : `Walk { dx, dy, pace }`, `Jump`, `Crouch { active }`, `Act { active }`, `Choose { index }`, `Breathe { active }`.
- État du joueur : position, cap, vitesse, hauteur du bond, milieu (sol, air, eau, gîte), souffle, faim, soif, chaleur, matière, stade, blessure, mouillé, cible de l'action, heure.
- Entités : genre, position, cap, vitesse, état (dont celui de la Coureuse), stade. Recettes envoyées une fois par espèce.
- `Event` : `ShoreReady`, `FirstBreath`, `Shaken`, `Fed`, `Drank`, `Warned`, `Charged`, `Escaped`, `Bitten`, `SweptAway`, `Grew`, `Dusk`, `Laid`, `Dawn`, `Offspring { recettes, gains, coûts }`, `Became`, `Died { cause }`, `SliceDone`.
- `PROTOCOL_VERSION` augmente ; `MAX_RECIPE_BYTES` (256) est trop petit pour une recette de créature (2,4 Ko au plus).

**Godot (affichage, sons, entrées)**
- Corps et peau par la classe de `godot_bridge/src/creature.rs`, animation de `godot/locomotion`, pose au sol sur la hauteur du terrain, caméra derrière la créature.
- Lumière du soir, nuit, aube, buée ; insectes qui se taisent ; herbes, fruits, éclaboussures ; voix selon le corps.
- HUD : souffle seul en permanence ; faim, soif et chaleur sous 40 % ; mot d'action près de la cible ; direction du gîte seulement au crépuscule, par un vol d'insectes. Rouge-orangé pour le danger, jaune pour l'objectif.
- Guide : cinq phrases au plus, déclenchées par les événements.
- **Aucune règle :** Godot ne calcule ni distance de chasse, ni gain, ni mort.

## Sauvegarde minimale

- **Contenu :** en-tête `PROPAGULE`, version du format, version des règles, graine, site, âge, horloge, état du tirage, joueur (recette, réserves, stade, position), Coureuse, nourriture consommée, ponte, compteurs, somme de contrôle. Moins de 64 Ko.
- **Quand :** première inspiration, croissance, ponte, choix du petit, et en quittant.
- **Où :** dossier utilisateur, `lineage_1.sav`, un seul emplacement, avec une copie précédente. Le chemin est donné au serveur par Godot ; **le serveur écrit** (fichier temporaire, puis renommage).
- **Lecture :** fichier abîmé, reprise sur la copie précédente ; version plus récente, refus sans y toucher ; version plus ancienne, copie gardée puis migration, ou message clair.
- **Menu minimal :** Reprendre (si une partie existe), Nouvelle lignée, Options, Quitter. « Nouvelle lignée » demande confirmation avant de remplacer.
- La phase cellule n'est pas sauvegardée en cours de route dans cette tranche.

## Fini quand

1. **D'un seul tenant :** du globe à l'écran de bilan sans relancer le jeu ; et par l'accès direct, le bilan est atteint en 8 à 12 minutes.
2. **Déterminisme :** même graine et mêmes commandes donnent la même empreinte d'état après 10 minutes simulées (test Rust, sur la même machine).
3. **Le corps décide :** deux recettes différentes donnent deux vitesses de pointe et deux hauteurs de bond égales à celles de `Capabilities`, à 5 % près (test).
4. **La Coureuse est juste :** sur 200 graines, `Warned` précède toute morsure d'au moins 1,5 s ; un bot qui sait réagir survit au moins 9 fois sur 10, un bot qui marche droit est mordu au moins 1 fois sur 2.
5. **Le courant porte :** un corps immobile en eau profonde dérive vers l'aval ; un bot traverse par le gué et à la nage.
6. **La nuit compte :** dehors et sec, on meurt de froid en 90 à 110 s ; au gîte, la chaleur ne baisse pas (test).
7. **Toujours finissable :** sur 200 graines, un bot simple atteint le gîte et pond avant la nuit au moins 8 fois sur 10 ; gîte et gué toujours accessibles.
8. **Le choix change le jeu :** une portée a toujours trois petits. Chacun gagne au moins 10 % sur la capacité annoncée, 5 % ou moins si la lignée est au bout de ses formes, ou ressemble à sa mère sans rien gagner ni perdre (test).
9. **Sauvegarde :** quitter puis reprendre à chaque point rend la même empreinte ; un fichier tronqué ne fait pas planter et la copie est reprise (tests).
10. **Manette et clavier :** la tranche se finit avec l'un comme avec l'autre, sans toucher l'autre.
11. **Image :** `scripts/verify.sh` rend PASS, dont `SMOKE: PASS` ; 60 images/s en 1080p mesurées sur la RTX 3060 Ti au moment de la charge et au crépuscule ; captures : premiers pas, avertissement, traversée, gîte de nuit, choix du petit, passées une fois devant le `juge`.
12. **Plaisir :** Tom joue dix minutes sans explication ; il peut dire pourquoi il est mort et pourquoi il a choisi ce petit.

## Ordre de réalisation

1. Module `shore`, mouvement déplacé, table de la rivière, tests (sim-dev).
2. Protocole, serveur, pont ; créature qui marche et saute dans le paysage à la place de la gélule (godot-dev).
3. Besoins, nourriture, croissance. **Premier essai à la main ici.**
4. Coureuse, courant, froid.
5. Gîte, ponte, choix du petit, bilan.
6. Sauvegarde et menu minimal.
7. Passage depuis la cellule.
8. Sons, guide, réglages, captures.

Les étapes 1 à 5 se jouent par l'accès direct. Si le temps manque, livrer avant l'étape 7.

## Hors périmètre

Vol, plané, fouissage, grimpe, plongée ; chute et relief dans les règles ; partenaire, souches, Disette ; meute et autres chasseurs ; maladie, chaleur, météo en règles, zone irradiée ; éditeur et modelage au gîte ; déblocages de la Strate ; grappe pluricellulaire ; plusieurs emplacements ; effet du site au-delà de l'héritage ; multijoueur.

## Risques

- **Le mouvement en flottants** n'est pas garanti identique d'une machine à l'autre : admis en solo, le critère 2 vaut sur une même machine.
- **D'autres travaux touchent** `godot/landscape`, `creature_mesh` et `godot_bridge` en ce moment : reprendre leur version livrée avant l'étape 2.
- **Règles planes sur terrain en relief :** un talus raide peut paraître franchi trop vite. Garder l'aire de jeu sur les pentes douces ; la hauteur viendra avec la chute et le plané, et demandera un ADR.
