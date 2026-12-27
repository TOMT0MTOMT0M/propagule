# État de PROPAGULE au 27 décembre 2026, 2 h 15

Relevé au commit `9f0965a`, d'après l'historique, les tableaux du studio, les pages de `docs/systemes/` et le journal des rondes. **Rien n'a été lancé pour l'écrire.** Des lots avancent en ce moment : revérifier avant de se fier à une ligne. Ce qui reste : [studio/reste-a-faire.md](studio/reste-a-faire.md) ; détail ligne par ligne : [CHECKLIST.md](CHECKLIST.md).

**Les mots.** *Branché* : le jeu l'appelle. *Prouvé* : dit par quoi. *Ronde* : vérification, parcours automatique et contrôle de la rive ; elle prouve que le jeu tourne, pas que c'est beau ni juste. *`juge`* : note d'un agent sur des images. **« Jamais joué »** : aucun humain ne l'a essayé.

**Version jouable de Tom** : `4ad71df`, ronde du 27/12 à 2 h 13, tout PASS (17 captures, plus 11 sur la rive). La précédente était `f189c0a` (26/12, 23 h 50).

**La dernière partie de Tom** date du 26/12 à 11 h 45, sur `1e15c7d` : quatre minutes, au désert, en « ultra ». Tout ce qui est arrivé depuis n'a été joué par personne.

## Ce qu'on peut jouer aujourd'hui

1. **Menu** : « Nouvelle lignée », « Continuer », « Monde ouvert » (départ direct), et en bas « Ancienne rive ». Trois lignées, une vie chacune (`a4d4de5`).
2. **Naissance** : un globe montre la planète de la partie, tirée de la graine (`9fdb0f5`), on y choisit l'un de dix lieux (`706facf`), puis un film descend jusqu'à la goutte (`a449646`).
3. **Cellule** : manger, grandir, se diviser contre des rivales, dans une mare tirée de la graine (`cf22d99`). Phase fermée par Tom le 25/12 : plus de retouche.
4. **Sortie de l'eau, puis La Trame** : squelette, chair, yeux et bouche, robe (`c2e8c28`, `30d83ba`).
5. **Monde ouvert** : la créature composée y vit (`a4d4de5`). Manger, boire, dormir au gîte, mourir et revenir, jour après jour (`6233fb3`) ; marcher, nager, voler et plonger (`3879639`) ; des troupeaux paisibles et des bêtes dangereuses (`cacd4fd`, `930443d`).
6. **Ancienne rive** : reste joignable tant que le monde ouvert n'a pas repris ce qui n'existe que là (décision 150, [liste](systemes/rive-vers-monde-ouvert.md)). Aucun nouveau lot dessus (décision 140).

**Ce qui manque le plus pour jouer** : on ne peut ni mordre, ni tuer, ni intimider ; aucune portée dans le monde ouvert, donc le corps ne change plus après La Trame ; pas de vrai menu de pause dans le monde ouvert ; aucune météo ; « Crier » n'y fait rien ; mourir ne coûte presque rien. C'est l'objet de la [proposition de gameplay](propositions/gameplay-complet.md) (`bc32ab6`), qui **n'est pas une règle** tant que Tom n'a pas répondu à ses dix choix.

## Commité, mais pas dans la version jouable

Un seul commit du jeu depuis `4ad71df` : `b061b1d`, la lune qui change de forme, les nuages de nuit argentés, l'aube sans marches et les fougères qui s'éclaircissent devant la créature.

## Système par système

### Monde ouvert

| Sujet | État | Preuve et limites |
|---|---|---|
| Planète tirée de la graine | branché : `311308f`, `706facf` | dix graines en test ; version 7. La version 8 vient avec les vasques. Création longue, acceptée par Tom (décision 137) |
| Sols, herbe, arbres, sous-bois | branché : `ac50701`, `1451d77`, `6934c3a`, `da54721` | herbe jugée « à reprendre » le 25/12, retouchée, pas rejugée ; pied des troncs 7/10 |
| Lacs et reflets | branché : `d7f66fd`, `493ebfd` | `juge` 7,5/10 |
| Vue sous l'eau | branché : `a815932`, `0bbdeef`, `e240a4b` | `juge` 8/10 ; herbe de prairie au fond des lacs, textes presque illisibles en mer |
| Eau touchée : sillage, gouttes, ronds, sons | branché : `ff408bd` | contrôles et rive PASS ; jamais vus : troupeau dans l'eau, mer agitée ; la mer n'a pas les ondes |
| Nuit | branché : `d213e31`, `89cb78c`, puis `b061b1d` (lune) | étape 1 : 7,5/10. Lune : à reprendre (nuit 7, aube 7,5). Manquent les étoiles et la mer de nuit |
| Nuages | grain de l'horizon commité : `7f35385` | ils sont **immobiles** ; leur mouvement est écrit, pas commité |
| Traces de pas | branché : `49d2abd`, `740aa03`, `ae45a4a` | seize sols et plus ; un corps de 4 kg ne laisse rien de visible sur le sable sec |
| Rivières | **pas dessinées** | le jeu laisse encore boire sur leur lit sec ; corrigé par « boire » et les vasques |
| Météo | règle écrite ([spec 028](specs/028-meteo-du-monde-ouvert.md)), pas commitée | rien dans le monde ouvert |

### Créatures

| Sujet | État | Preuve et limites |
|---|---|---|
| La Trame | branchée, quatre temps ; prix du squelette `8c61324` | dans le parcours de la ronde ; Tom ne l'a pas rejouée depuis sa refonte |
| Queue choisie, deux ou quatre pattes | codés (`b95a4b8`, `bbd2269`), **pas branchés** | aucun bouton ; le bipède est refusé par le `juge` |
| Chair, pieds, têtes de la faune | branché : `04f7f98`, `3fa0ab7`, `4d5c0e4` | Tom, le 26/12 : « assemblage de pièces, pas une vraie bête » |
| Peaux, organes, nageoire, pelage (lot 1) | assemblés, **pas commités** | essais Rust verts, images à prendre |
| Têtes (D2), pattes avant (R7), marche (R6) | écrits, **pas commités** | D2 et R7 en reprise ; R6 attend la pose par le pont |
| Muscles sous la peau | branché : `7af5f89` | `juge` jamais passé, coût jamais mesuré |
| Sept arthropodes | codés (`b4bd7f7`), **sortis du tirage** (`1cee20d`, décision 202) | le `juge` refuse les sept ; ils reviennent un par un |
| Collisions entre créatures | branché, clos : `5b5f3ad`, `5a875a0`, `ddb7eaa` | `juge` 8/10, trois relectures, ronde. Pattes, queues et cous se croisent encore |

### Faune et écosystème

- **Branché** : 56 espèces au plus par planète, tirées de la graine (`d24da46`) ; troupeaux, menaces et charges ; naissance protégée trois jours (`65b8479`).
- **Une partie garde ses espèces** : E7-1c, `998869f`, dans la version jouable. Celles déjà bâties ne changent plus quand le générateur change. Celles que personne n'a approchées, si.
- **Pas branché** : `eco_sim`. Aucune crate ne l'appelle ; le nombre de bêtes est fixe, aucune ne naît ni ne meurt, aucune ne chasse une autre, aucune ne mute.
- **Dans l'ordre** ([spec 018](specs/018-especes-du-monde.md), section 5 bis) : E7-1a (le pays simulé à terre) est écrit et relu, pas commité ; E7-1b (le brancher) n'est pas commencé et attend l'horloge du pays ; viennent ensuite tuer, la mémoire du pays, la chasse entre bêtes, puis les mutations et les espèces nouvelles.
- **Défauts lus dans le code** : dans un lac, les bêtes ne savent pas que nous sommes dans l'eau ; Calme, Vive et Rude ne changent rien pour elles ; une chasseuse nous voit à 40 m, même tapi et de nuit. Correctif écrit, pas commité.

### Survie

- **Branché** : faim, soif, chaleur, blessure, maladie, gîte, mort et retour (`6233fb3`), plantes semées selon le sol (`97ec556`), premiers repères (`99266a8`, `juge` 6,5/10), vol et plongée (`3879639`, 5,5/10).
- **« Boire là où l'on voit de l'eau »** (demande de Tom, décision 155) : règle, dessin des vasques et repère écrits, preuves en jeu en cours, **pas commités**. L'image des vasques est acceptée (7 à 8/10).
- **Mordre, tuer, manger une bête** : règle, réponse des bêtes et geste de la gueule écrits et assemblés dans le lot 1 de `dir-jeu`, trois relectures sans bloquant ; **ni commités, ni joués**. La pose du corps mort est acceptée, pas commitée. Aujourd'hui, aucune bête ne peut mourir.
- **Couvée** : seulement sur l'ancienne rive. Première planche : quatre petits sur douze se distinguent. Les formes sont à changer d'abord.

### Bestiaire

[Spec 035](specs/035-bestiaire.md) écrite (`ff44c57`). Rien dans le jeu. La règle (B1) est dans l'assemblage de `dir-jeu` ; le regard (B3), la bête en 3D (B2) et l'écran (B4) sont écrits, B3 et B4 jamais compilés.

### Sons

- **Branchés** : milieux, pas, voix et pas des troupeaux (`e0ee956`, `60a5e92`), musique du monde ouvert (`1bf31a3`), niveaux d'une scène à l'autre (`6485165`), planète sur « Où naître ? » (`3199553`), archet (`94d1357`), eau touchée (`ff408bd`).
- **Jamais écoutés**, sauf la musique du film par Tom : tout est mesuré. Tom les a validés de confiance (décision 167) ; il corrigera en jouant. Extraits : `out/studio/son/`.
- **En attente de leur règle** : se montrer, morsure, nuit dehors, naissance des petits.

### Interface et sauvegardes

- Affichage de la rive repris dans le monde ouvert. Le lot « messages et repères » est écrit, pas joué. La « page de lignée » est écrite ; le `juge` l'a refusée, dernière reprise en cours.
- **Sauvegardes** : une vie par lignée, copie de secours, écriture contrôlée (`a4d4de5` : 556 cas de panne essayés). Une vie survit à un changement de planète : corps, jour et besoins restent, on repart au lieu de naissance (`d0cbaa7`).
- **Pas encore séparé** : l'heure, le jour et les plantes mangées sont rangés dans la vie du joueur. Il faut les en sortir avant de faire vivre le pays, et avant de jouer à plusieurs.

### Performance et stabilité

- **Images par seconde** : une seule référence, le 26/12 à 4 h 13, sur `04e7cc7`, en « élevé », 1080p : **29 images/s dans la toundra**, sous le plancher de 30. L'herbe, le sol et l'ombre du soleil coûtent le plus. **Rien n'est mesuré depuis** ; les mesures attendent le retour de Tom ([mesures](optimisation/mesures.md)).
- **Image bloquée 1 à 6 s en course** : cause trouvée, réglage posé (`134f84e`, `8ab1f7f`), dans la version jouable. Sous charge : sept gels en 302 s sans lui, aucun en 438 s avec. Deux arrêts de 26 et 44 s ne sont pas expliqués ([page](technique/image-bloquee.md)).
- **Gels du PC du 26/12**, vers 6 h 40 et à 16 h 10 : cause non trouvée. Une erreur du pilote de la carte est tombée à 22 h 04, avec deux fenêtres ouvertes ; le PC a tenu ([alerte](technique/verifier-et-lancer.md)).
- Depuis, **une seule fenêtre du jeu à la fois** pour tout le studio. Personne ne lève l'alerte sans Tom.

### Multijoueur entre amis

Tom l'a rouvert le 27/12 (décisions 211 à 213) : deux à quatre amis, l'un héberge, aucun serveur en ligne. Le producteur le mène seul.

- La cellule passe déjà par le serveur local. **Le monde ouvert, non** : 58 appels directs aux règles.
- Le socle (étapes M1 à M3 de la spec 038) est commité (`9a686f3`) : l'invité sait en 10 s que l'hôte est parti, un joueur local et des joueurs réseau sous un même serveur, « la rencontre » (qui est là, avec quel corps, où). Prouvé par 68 tests sur `protocol`, `transport` et `server`, clippy propre, et `NET-AMIS: PASS` à trois processus. **Rien de visible à l'écran, jamais essayé entre deux machines.** Page : `docs/systemes/parties-entre-amis.md`.
- Steam : ADR 0003 validé (`36c64bf`). Le reste attend le compte de Tom.

## Défauts connus de la version jouable

- **Un corps né au-dessus de 140 m d'altitude est enfoui sous le sol** ; sous -60 m, il flotte. Vaut aussi pour un voyage ou une partie reprise. Prouvé sans fenêtre, pas vu en jeu ; correction en cours.
- On boit sur un lit de rivière sec.
- Les nuages ne bougent pas ; ni pluie, ni neige dans le monde ouvert.
- À bout de souffle, la créature monte encore. Un même corps vole ou non selon ce que la cellule a mangé, sans que rien ne le dise.
- « Monde ouvert », au menu, donne un corps d'essai de 230 kg ; une vraie lignée en pèse 15 à 20.
- Le repère « Eau » peut viser très loin alors qu'on nage dans un lac ; les repères sautent quand le monde se recentre.
- Bêtes : la cuisse gonfle en marche, le cou se pince en fuite, les peaux font jouet. En course, des hachures sur l'aile repliée du joueur.
- Galets étirés vus au ras du sol ; points noirs sur l'écorce au soleil bas.
- Caméra serrée dans le gîte ; un gros tronc peut cacher un petit corps.
- Signalé le 25/12, **pas revérifié** : on traverse les parois du gîte et le bois mort.

## Jamais essayé

- **La manette**, dans aucun écran. **Le son**, à l'oreille.
- Une partie entière de « Nouvelle lignée » jusqu'au troisième jour, par un humain.
- Un coup de bête qui tue pour de vrai, la nuit et la plongée jouées à la main, le gîte sur la glace.
- La durée et la difficulté : toutes les valeurs de jeu sont provisoires.

## Ce qui attend Tom

1. **Jouer** la version de 2 h 13 et dire ce qui ne va pas : ses retours passent devant tout.
2. **Les [dix choix de gameplay](propositions/gameplay-complet.md)**. Seul le premier (« mourir doit-il coûter ? ») retient un lot de la première vague.
3. **Réinstaller le pilote de la carte graphique**, puis lever l'alerte. Les mesures et le tri de l'herbe en dépendent.
4. **Steam** : ouvrir le compte Steamworks et accepter le contrat de Valve ; avis juridique avant la vente.
5. **Trancher** : les deux règles du vol ci-dessus, l'absence de corps carnivore pour le joueur, le seuil de deux secondes du bestiaire, et les décisions provisoires (121 à 213 pour les plus récentes) de [decisions.md](propositions/decisions.md).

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

Pause : Échap ou Start. Dans le monde ouvert, Échap ramène au menu.

## Comment le studio travaille

Cinq directions et un producteur ([charte](studio/README.md)). Jusqu'à dix agents par direction écrivent de front ; la direction assemble un lot, le compile et l'essaie une fois, puis prend elle-même les images (décision 208). Le `juge` et un relecteur repassent sur chaque lot assemblé (décision 210). Tableaux, qui font foi pour l'avancement : [jeu](studio/dir-jeu.md), [monde](studio/dir-monde.md), [créatures](studio/dir-creatures.md), [son](studio/dir-son.md), [technique](studio/dir-technique.md). Journal du producteur : [session.md](studio/session.md).
