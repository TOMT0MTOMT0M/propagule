# État de PROPAGULE au 31 décembre 2026, 20 h

Relevé au commit `a5adfa0`, d'après l'historique, les tableaux du studio, les pages de `docs/systemes/`, le code et le journal des rondes. **Rien n'a été lancé pour l'écrire.** Des lots avancent en ce moment : revérifier avant de se fier à une ligne. Détail ligne par ligne : [CHECKLIST.md](CHECKLIST.md). La page [reste-a-faire.md](studio/reste-a-faire.md) date du 27/12 à 2 h 15 et n'a pas été refaite.

**Les mots.** *Branché* : le jeu l'appelle. *Prouvé* : dit par quoi. *Ronde* : vérification et parcours automatique ; elle prouve que le jeu tourne, pas que c'est beau ni juste. *`juge`* : note d'un agent sur des images. *Rangé* : écrit, hors de la branche, à l'arrêt. **« Jamais joué »** : aucun humain ne l'a essayé.

**Le lieu de jeu et de preuve est le monde ouvert** (décision 291, Tom, 31/12). L'ancienne rive n'est plus qu'une réserve de pièces à y reprendre : une preuve prise sur elle ne dit rien du jeu d'aujourd'hui.

**Version jouable de Tom** : `bd62b4e`, ronde du 27/12 à 9 h 54, tout PASS (21 captures du parcours, 11 de la rive). Elle porte tout le travail de la nuit du 26 au 27.

**La dernière partie connue de Tom** date du 26/12 à 11 h 45, sur `1e15c7d` : quatre minutes, au désert, en « ultra ». Rien trouvé qui dise qu'il ait joué depuis : tout ce qui est arrivé après n'a donc été joué par personne.

## En bref

- **Ce qui marche** : une partie va du menu au monde ouvert, avec sa propre créature, et s'y poursuit jour après jour.
- **Ce qui ne va pas** : en « ultra », là où Tom joue, le jeu tourne à 12 à 19 images par seconde, et au ralenti. Les bêtes sont jugées « moches » (décision 293).
- **Ce qui avance** : l'optimisation, et la reprise de l'allure des bêtes. Rien d'autre (décisions 285, 293 et 294).
- **Ce qui est arrêté** : le solo, les parties entre amis, les sons.

## Ce qu'on peut jouer aujourd'hui

1. **Menu** : « Continuer », « Nouvelle lignée », « Reprendre le monde ouvert », « Monde ouvert » (départ direct), la Strate, les options, et tout en bas « Ancienne rive ». Trois lignées, une vie chacune. Prendre la place d'une lignée ouvre une page qui montre celle qu'on quitte (`7250e4d`, `ab9e335`).
2. **Naissance** : un globe montre la planète de la partie, tirée de la graine (`9fdb0f5`), on y choisit l'un de dix lieux (`706facf`), puis un film descend jusqu'à la goutte (`a449646`).
3. **Cellule** : manger, grandir, se diviser contre des rivales, dans une mare tirée de la graine (`cf22d99`). Phase fermée par Tom le 25/12 : plus de retouche.
4. **Sortie de l'eau, puis La Trame** : squelette, chair, yeux et bouche, robe (`c2e8c28`, `30d83ba`).
5. **Monde ouvert** : la créature composée y vit (`a4d4de5`).
   - Manger, dormir au gîte, mourir et revenir (`6233fb3`) ; boire là où l'on voit de l'eau, dans les lacs et les vasques (`422a727`).
   - Marcher, nager, voler, plonger (`3879639`).
   - Des troupeaux paisibles et des bêtes dangereuses (`cacd4fd`, `930443d`). Chaque espèce a un nom (`2e2e3ff`).
   - Une vraie pause, qui arrête tout et garde la partie (`2e2e3ff`).
   - La pluie, le sol mouillé, les flaques (`c2010e0`), et un air propre à chaque pays (`573346f`).
   - Une nuit dormie jusqu'à huit fois plus vite (`18f9ebc`).

Les parties d'avant le 27/12 au matin ne sont plus proposées : une vie neuve commence, l'ancien fichier est copié à côté (décision 214).

**Ce qui manque le plus pour jouer** : on ne peut ni mordre, ni tuer, ni intimider ; aucune portée dans le monde ouvert, donc le corps ne change plus après La Trame ; « Crier » n'y fait rien ; les signes avant une charge n'y sont pas ; mourir ne coûte presque rien ; ni neige, ni orage, ni rivière dessinée. La [proposition de gameplay](propositions/gameplay-complet.md) **n'est pas une règle** tant que Tom n'a pas répondu à ses dix choix.

## Ce qui est en cours

### L'optimisation (décisions 285 à 287)

But : jouer en « ultra » à 60 images par seconde, soit 16,7 ms par image, sans rien perdre à l'image. Mesures du 31/12, vrai jeu, à l'arrêt, de jour, 1080p, RTX 3060 Ti ([perf.md](studio/perf.md), « Monde ouvert, ultra »).

| Lieu | Réglage | Temps par image | Images/s |
|---|---|---|---|
| Prairie | ultra | 53,3 ms | 19 |
| Toundra | ultra | 61,2 ms | 16 |
| Forêt | ultra | 80,6 ms | 12 |
| Toundra | élevé | 33,6 ms | 30, juste au plancher |

- **La carte graphique limite partout.** Deux gros postes : **l'herbe**, 38 ms en toundra et 40 en forêt ; **l'ombre du feuillage**, 17,8 ms en forêt, dont environ 15 au plus à prendre.
- Le soleil était bas (14°) pendant ces mesures. À midi, la forêt descend à 67,4 ms. Presque tous les temps de processeur du jour sont provisoires, à refaire au calme.
- **Sous 25 images par seconde, le jeu passe au ralenti** : en « ultra » il avance à 50 à 75 % de sa vitesse. Laissé tel quel jusqu'à la fin de la campagne (décision 292).
- **Pas mesuré** : la nuit, la pluie, un lac dans la vue.

| Lot | État |
|---|---|
| Place de l'herbe écrite seulement si elle change (`8d2ac3f`) | gardé : 2,1 ms de processeur en moins en « élevé », **aucune image par seconde de plus**, la carte limite |
| La Trame plus légère (`d75f4f3`) | commité ; sans effet sur le monde ouvert |
| Recentrage du monde (`a5adfa0`) | commité, scripts ramenés de 38 à 10 ms en toundra, machine chargée ; preuve en fenêtre et images par seconde pas faites |
| Tri de l'herbe sur la carte ([spec 029](specs/029-herbe-triee-et-cuite.md)) | en cours, `dir-monde` |
| Ombre du feuillage | en cours, `dir-monde` |
| « Paquet 1 » : sept lots de calcul (pose, peau, troupeaux, corps) | réunis sur la branche `perf/paquet-1`, **pas dans la branche de travail**, gain pas mesuré |

**À ce jour, aucun lot commité de cette campagne ne rend l'image plus rapide.**

### L'allure des bêtes (décisions 293 et 294)

Tom demande de reprendre toutes les bêtes : la faune, le corps du joueur et la bête du film. Cinq études sont rendues, l'ordre de travail est écrit (`out/essaim/producteur/creatures-3112/SYNTHESE.md`), les fiches de référence sont corrigées (`8a02f52`). **Aucun code n'est commité.** Première étape : une planche des bêtes telles qu'elles sont dans le jeu, pour comparer ensuite.

### Les textes (décision 289)

Un outil relève tous les textes du jeu et une page privée permet à Tom de les relire et de les corriger (`eb4218f`, [page](technique/textes.md)). Douze lignes ont été reprises après une lecture entière (`9790c3e`).

## Ce qui est à l'arrêt

Rien ne repart sans un mot de Tom.

- **Parties entre amis** (décisions 211 à 213, [page](systemes/parties-entre-amis.md)) : le lien, la rencontre et le corps d'un ami sont écrits et prouvés sans fenêtre (`9a686f3`, `52df7cc`, `532c3cb`). `open_world.gd` ne les appelle pas : **rien n'est jouable, rien n'a été vu à l'écran**, ni essayé entre deux machines. Manquent l'écran « Héberger, Rejoindre » et Steam.
- **Lots rangés le 27/12**, écrits mais pas commités : boire et nager (second tour), souches et parois du gîte, signes avant une charge, regard et écran du bestiaire ([dir-jeu](studio/dir-jeu.md)) ; robe commune, hanche, oreilles ([dir-creatures](studio/dir-creatures.md)) ; petits objets, ruines, gerbe ([dir-monde](studio/dir-monde.md)) ; naissance des petits, se montrer, gestes avant la charge ([dir-son](studio/dir-son.md)).
- **Sons** : laissés tels quels jusqu'à une reprise complète, quand tout le jeu en aura (Tom, 31/12, `90cb98a`).

## Système par système

### Monde ouvert

| Sujet | État | Preuve et limites |
|---|---|---|
| Planète tirée de la graine | branché : `311308f`, `706facf` ; version 8 depuis `422a727` | dix graines en test. Création longue, acceptée par Tom (décision 137) |
| Sols, herbe, arbres, sous-bois | branché : `ac50701`, `1451d77`, `6934c3a`, `da54721`, `6cd051e` | galets au ras du sol, boue et fond des lacs repris le 27/12 ; herbe près de l'œil 8,5/10 ; sols par pays jugés 5/10 le 25/12, pas rejugés |
| Eau : lacs, vasques, mer, sillage, grandes chutes | branché : `493ebfd`, `ff408bd`, `422a727`, `d647948` | `juge` 7 à 8/10 ; jamais vus : troupeau dans l'eau, mer agitée |
| Vue sous l'eau | branché : `a815932`, `0bbdeef`, `e240a4b` | `juge` 8/10 |
| Nuit et aube | branché : `d213e31`, `b061b1d`, `98ccc7f`, `7a542a1` | `juge` 7,5 à 8/10 ; reste l'étape des étoiles (spec 037) |
| Pluie, flaques, air des pays | branché : `e070ebb`, `c2010e0`, `573346f` | flaques 8, arbres 8, ensemble 7 ; pas vus avec la vraie météo : averse de jour, brume du matin ; le corps ne se mouille pas |
| Neige, orage | **rien** dans le monde ouvert | étapes 3 et 4 de la [spec 028](specs/028-meteo-du-monde-ouvert.md) |
| Nuages | **immobiles** | leur mouvement est commité mais éteint (`d647948`, `--clouds=move`) |
| Rivières | **pas dessinées** | l'eau douce est dans des vasques le long de leur tracé |
| Traces de pas | branché : `49d2abd`, `740aa03`, `ae45a4a` | un corps de 4 kg ne laisse rien de visible sur le sable sec |
| Lieux remarquables, ruines | [spec 042](specs/042-lieux-remarquables.md) écrite | rien dans le jeu ; premier banc rangé |

### Créatures

| Sujet | État | Preuve et limites |
|---|---|---|
| La Trame | branchée, quatre temps | dans le parcours de la ronde ; Tom ne l'a pas rejouée depuis sa refonte |
| Queue choisie, deux ou quatre pattes | codés (`b95a4b8`, `bbd2269`), **sans bouton** | le bipède est refusé par le `juge` |
| Marche, peaux, têtes, pelage, robes moins noires, corps morts | commités le 27/12 (`4059ab7`, `21e2feb`, `f373f62`, `c94f7d1`, `0d6c9f6`, `12130e4`) | **le `juge` renvoie les cinq lots, 3,5 à 6,5/10** : pièces d'une autre couleur que le corps, couture à la hanche, têtes sans oreilles, morts mal posés |
| Muscles sous la peau | branché : `7af5f89` | **refusé** par le `juge` ; seconde version rangée |
| Sept arthropodes | codés (`b4bd7f7`), **hors du tirage** (`1cee20d`) | le `juge` refuse les sept |
| Collisions entre créatures | branché : `5b5f3ad`, `ddb7eaa` | `juge` 8/10. Pattes, queues et cous se croisent encore |

### Faune et écosystème

- **Branché** : 56 espèces au plus par planète (`d24da46`) ; troupeaux, menaces et charges ; naissance protégée trois jours (`65b8479`) ; une partie garde ses espèces (`998869f`). Les bêtes qui tournaient sur place et les groupes qui disparaissaient près de l'eau sont corrigés (`63e30aa`, `32b0dfd`), pas regardés en jeu.
- **Écrit, mais pas appelé par le jeu** : mordre, tuer, manger une bête, ce qu'elle voit et ce qu'elle répond (`5fefceb`, `c77257b`) ; il manque le pont. Calme, Vive et Rude changent la conduite des bêtes depuis le 01/01 (`HerdSim.set_temper`).
- **Pas branché** : `eco_sim`. Le pays simulé à terre est commité (`37d7c7c`), aucune crate ne l'appelle : le nombre de bêtes est fixe, aucune ne naît, ne meurt, ne chasse une autre ni ne mute.

### Survie, bestiaire, couvée

- **Branché** : faim, soif, chaleur, blessure, maladie, gîte, mort et retour, plantes, repères et phrases refaits (`174d5f1`). L'heure et le jour sont au pays, plus à la vie du joueur (`18f9ebc`).
- **Bestiaire** ([spec 035](specs/035-bestiaire.md)) : la règle et la bête en 3D sont commitées (`5fefceb`, `85e4404`) ; aucun écran ne les montre.
- **Couvée** : trois petits distincts (`5f5c3c9`), **sur l'ancienne rive seulement**. Dans le monde ouvert, la [spec 040](specs/040-couvee-du-monde-ouvert.md) est écrite, aucun code. Le tirage de pièces rares (décision 221) est écrit, pas codé.

### Sons

- **Branchés** : milieux, pas, voix, musique, planète, eau touchée, grandes chutes, pluie qui couvre les pas, bruits selon la taille (`5dc8321`, `adf5ac4`).
- **Prêts, que le jeu n'appelle pas** : morsure, bête mordue, silence avant une charge, sommeil dehors.
- **Jamais écoutés**, sauf la musique du film par Tom : tout est mesuré.

### Sauvegardes et stabilité

- **Sauvegardes** : une vie par lignée, copie de secours, écriture contrôlée ; `SAVE SAFETY: PASS` sur 908 cas (`2e2e3ff`).
- **Image bloquée 1 à 6 s en course** : cause trouvée, réglage posé (`134f84e`, `8ab1f7f`). Deux arrêts de 26 et 44 s ne sont pas expliqués ([page](technique/image-bloquee.md)).
- **Gels du PC du 26/12** : cause non trouvée. Une erreur du pilote de la carte est tombée le même jour à 22 h 04. Depuis, **une seule fenêtre du jeu à la fois** ([alerte](technique/verifier-et-lancer.md)). Les mesures, elles, sont de nouveau permises par Tom (décision 286).
- **Tests longs** : trois échecs corrigés le 27/12, la suite entière n'a pas été rejouée depuis.

## Défauts connus de la version jouable

- **Images par seconde et ralenti** en « ultra » : voir plus haut.
- **La soif au départ** : une minute perdue tue à 3 à 5 naissances sur 250, par calcul (`f60f71f`). C'est le premier lot que `dir-jeu` doit reprendre, rien n'est codé.
- Le corps du joueur reste très sombre la nuit, avec une tache pâle sur le flanc de l'ailé.
- Le repère « Eau » s'affiche pendant qu'on nage dans un lac.
- Les nuages ne bougent pas.
- À bout de souffle, la créature monte encore ; un même corps vole ou non selon ce que la cellule a mangé, sans que rien ne le dise.
- « Monde ouvert », au menu, donne un corps d'essai bien plus lourd (230 kg) que celui d'une vraie lignée.
- Les bêtes ne savent pas qu'on vole : elles poursuivent par-dessous.
- La caméra dans le gîte est refusée par le `juge` (5/10) ; au-delà de 186 kg, le corps dépasse du toit ; on traverse encore les parois et le bois mort.
- Des rayures fines sur le corps en pleine course.
- Un corps né au-dessus de 140 m n'est plus enfoui (`37af205`) : prouvé sans fenêtre, jamais vu en montagne.

## Jamais essayé

- **La manette**, dans aucun écran. **Le son**, à l'oreille.
- Une partie entière de « Nouvelle lignée » jusqu'au troisième jour, par un humain.
- Un coup de bête qui tue pour de vrai, la nuit et la plongée jouées à la main.
- La nuit dormie accélérée et l'aube du monde ouvert dans le parcours automatique.
- La durée et la difficulté : toutes les valeurs de jeu sont provisoires.

## Ce qui attend Tom

1. **Jouer** la version `bd62b4e` et dire ce qui ne va pas : ses retours passent devant tout.
2. **Les [dix choix de gameplay](propositions/gameplay-complet.md)**, dont le premier : « mourir doit-il coûter ? ».
3. **L'allure des bêtes** : confirmer sur image la cible retenue, le « presque connu » : une bête juste partout, un seul écart net (décision 294, provisoire).
4. **Relire les textes** du jeu dans la page privée (décision 289).
5. **Réinstaller le pilote de la carte graphique**, puis lever l'alerte d'une seule fenêtre.
6. **Steam** : oui ou non pour télécharger la dépendance `steamworks` ; ouvrir le compte et accepter le contrat de Valve ; avis juridique avant la vente.
7. **Après l'optimisation** : dire ce qui repart, entre les lots rangés du solo et les parties entre amis.
8. **Sécurité** : remplacer la clé ElevenLabs, affichée le 27/12 dans un journal local (rien dans le dépôt).
9. **Trancher** ou laisser faire : les décisions provisoires (221 à 284, puis 288, 290, 292 et 294) de [decisions.md](propositions/decisions.md).

## Lancer

Double-clic, à la racine. Tous ouvrent la version jouable figée ; le mot `travail` à la suite lance l'arbre de travail.

| Fichier | Ouvre |
|---|---|
| `JOUER.cmd` | le menu |
| `MONDE-OUVERT.cmd` | droit dans le monde ouvert |
| `MONDE-OUVERT-DEBUG.cmd` | le même, avec le [menu de debug](systemes/debug-monde-ouvert.md) (F1) |
| `SATELLITE.cmd` | la planète vue d'en haut |

Consoles du jeu : `out\console\` (la dernière : `dernier.log`). Version figée : `out\jouable\JOUABLE.txt` ; historique : `out\studio\rondes.log`. Seule `dir-technique` pose la DLL et fige la version jouable, par `bash scripts/ronde.sh` ([procédure](technique/verifier-et-lancer.md)).

Touches par défaut, réassignables dans les options :

| Cellule | Clavier et souris | Manette |
|---|---|---|
| Nager | ZQSD, flèches, ou clic gauche maintenu | stick gauche |
| Effort | Espace ou clic droit | A ou gâchette droite |
| Se diviser | F | Y |
| Choisir une ébauche | 1, 2, 3 | croix gauche, haut, droite |
| Former le Kyste (à l'abri) | E | X |

| Créature | Clavier et souris | Manette |
|---|---|---|
| Se déplacer, regarder | ZQSD ou flèches ; souris, molette | stick gauche, stick droit |
| Courir | Maj | gâchette droite |
| Bondir ; **tenir** : voler, remonter | Espace | A |
| Se baisser, piquer, plonger | Ctrl | gâchette gauche |
| Manger, boire, dormir (maintenir) | E ou clic gauche | X |
| Crier (sans effet dans le monde ouvert) | V | Y |

Pause : Échap ou Start, dans le monde ouvert aussi : tout s'arrête et la partie est gardée.

## Comment le studio travaille

Cinq directions et un producteur ([charte](studio/README.md)). Depuis le 31/12, les directions ne travaillent que sur l'optimisation, à deux agents chacune ; `dir-creatures` mène aussi l'allure des bêtes. En temps ordinaire, jusqu'à dix agents par direction écrivent de front ; la direction assemble un lot, le compile et l'essaie une fois, puis prend elle-même les images (décision 208). Le `juge` et un relecteur repassent sur chaque lot assemblé (décision 210). Tableaux, qui font foi pour l'avancement : [jeu](studio/dir-jeu.md), [monde](studio/dir-monde.md), [créatures](studio/dir-creatures.md), [son](studio/dir-son.md), [technique](studio/dir-technique.md). Journal du producteur : [session.md](studio/session.md).
