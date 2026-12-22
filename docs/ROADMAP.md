# Feuille de route de PROPAGULE

État relevé le 22/12/2026 après-midi (commit `d8b3b2f`), d'après l'historique, les tableaux du studio et les specs. Ni Godot ni cargo n'ont été lancés pour l'écrire : « fait » veut dire que le code est là et branché, pas qu'il a été rejoué. Des sessions écrivaient encore dans le code. Vue d'ensemble et retours de l'essai de Tom : [ETAT.md](ETAT.md).

Index des documents : [README.md](README.md). Décisions : [propositions/decisions.md](propositions/decisions.md). Qui fait quoi (cinq directions et un producteur) : [studio/README.md](studio/README.md).

## Où on en est

« Jouable » : dans `scenes/game.tscn`. « Démonstration » : scène autonome, non reliée à la partie. « Document » : rien dans le code.

| Partie | Jouable | Démonstration ou code isolé | Document seulement |
|---|---|---|---|
| **Phase cellule** | Menu, trois lignées de départ, lieu, ouverture, nage, nourritures, série, effort, frôlement, division, ébauches nées du vécu, Kyste (rangement à l'abri), fenêtre des bouches, tempéraments, zones sombres à lueurs, mort et renaissance, trois lignées rivales, fin au quatrième palier avec bilan et classement ([spec 009](specs/009-regles-cellule-complements.md)) | `kyste_proof`, `abyss_proof` | Champs locaux et soir, nouveaux organites, grappe et Étiage pluricellulaire |
| **Phase créature** | Sortie de l'eau jouée, rive ([spec 010](specs/010-assemblage.md)) : corps hérité de la cellule, marche, course, saut, nage, plongée, vol, faim, soif, froid, chaleur, chute, maladie, chasseuse, gîte, aube, portée de trois petits | `locomotion_proof` (sept corps), `creature_proof`, `flight_proof` ; Affût et Aplomb (écrits, endormis) | Éditeur de créature ([spec 011](specs/011-la-trame-editeur-de-creature.md)), fouissage et grimpe jouables, organes étranges sur la créature jouée |
| **Monde** | Dix sites dont un caché, chacun avec sa rive, son relief, son abri, sa nourriture et son arrivée ; rivière à courant ; neige en relief creusée par les corps | `eco_sim` (dix sites, évolution, non relié), `landscape_proof` | Parties différentes à chaque fois ([spec 012](specs/012-la-donne-tirage-par-partie.md)) ; éléments interactifs |
| **Météo** | Pluie, neige, vent, tonnerre et crue sur la rive ; ciel de nuit et événements rares visibles ; froid et pluie dans la règle | `weather_proof` | Portage des règles météo en Rust |
| **Son** | Cellule, ouverture, ambiances de la rive, pas selon le sol, cris des créatures, musique adaptative sur un motif de quatre notes | `audio_proof`, `voice_proof` ; sons de rive écrits et pas tous branchés | Voix tirée de la partie (spec 012) ; rien n'a été jugé à l'oreille |
| **Interface** | Menu principal, HUD, pause, options (volume, touches, confort, commandes, image), guide, voile de mort, cartes d'ébauches et de portée, bilans, HUD de la rive | | Crédits ; style et police uniques sur tous les écrans |
| **Progression** | Ébauches ; Strate à cinq couches, silhouettes et pourcentage global ; profil local, annonce, écran ([spec 007](specs/007-deblocages-premier-lot.md)) | | Pistes de Lignée, variantes, carnet |
| **Multijoueur** | Rien (mis de côté) | `server`, `protocol`, `transport` (mémoire et UDP, testés avec des robots) ; `steam.rs` vide | Relais Steam, salons |
| **Phases suivantes** | Rien | Rien | Écho, Empreinte, Autre (décision 40, qui remplacerait tribu, civilisation et espace) |

## Jalons

On ne commence un jalon que si le précédent est fini et amusant seul (`CLAUDE.md`). États : **fait**, **en cours** (commencé, pas fini), **à faire**.

### J1. Phase cellule complète

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Boucle de base : retours, série, perles, effort, frôlement, division, ébauches, mort | [boucle-de-jeu §8](propositions/boucle-de-jeu.md), [spec 004](specs/004-recompenses-et-effort.md) | `crates/core_sim`, `godot/game` | fait | Chaque événement de la spec 004 se voit et s'entend en partie |
| Guide en jeu | décision 36 | `godot/game/guide*.gd` | fait | Il commente les événements réels et se coupe dans les options |
| Jouer à la main, clavier puis manette, et régler vitesses, coûts, densités | [boucle-de-jeu §9](propositions/boucle-de-jeu.md), [a-auditer](a-auditer.md) | `core_sim/src/rules.rs`, `godot/game` | à faire | Tom a joué dix minutes et quatre réponses sur cinq de la §9 sont bonnes |
| Déblocages, étape 1 : compteurs, profil local, six dépôts, annonce | [progression §7](propositions/progression.md) | `core_sim`, `server`, `protocol`, `godot/ui` | premier lot fait côté Godot (`godot/game/progress/`, `godot/ui/strate/`, [spec 007](specs/007-deblocages-premier-lot.md), 22/12/2026) ; profil et serveur à faire | Un dépôt gagné est encore là après relance du jeu ; test des compteurs et du profil |
| Déblocages, étapes 2 à 5 : pistes liées au vécu, écran de la Strate, parures, variantes | [progression §7](propositions/progression.md) | idem, `creature_core/src/cell` | à faire | L'écran affiche un pourcentage et une ébauche dit pourquoi elle est proposée |
| Éditeur (Kyste) relié aux règles | [phase-cellule §5](propositions/phase-cellule.md), ligne 14 de [boucle-de-jeu](propositions/boucle-de-jeu.md) | `godot/editor/kyste.gd`, `protocol`, `server` | en cours (ouvert en jeu, à l'abri, une fois par palier ; forme appliquée en rouvrant l'eau, rien ne s'y achète) | Une forme modelée en partie est validée par le serveur et change la nage |
| Règle manquante : fenêtre des bouches | décision 6, [spec 009](specs/009-regles-cellule-complements.md) | `core_sim`, `godot_bridge` | fait | Un test prouve qu'une proie trop petite n'est pas avalée |
| Règles manquantes : caractères d'espèces, zones, creux sombre et soir | [boucle-de-jeu §8](propositions/boucle-de-jeu.md), lignes 9 et 12 | `core_sim`, `godot/scripts/cell_dusk.gd` | en cours (tempéraments faits ; zones sombres sans effet ; pas de soir) | Trois conduites distinctes ; une zone sombre change nourriture et dangers |
| Organites obtenus par le vécu, nouveaux organites (Écope, Vanne…) | décision 5, [monde §4](propositions/monde.md), [phase-cellule §4](propositions/phase-cellule.md) | `creature_core/src/cell`, `core_sim` | en cours (vécu fait ; aucun nouvel organite) | Une ébauche dépend d'un geste compté, et chaque organite a un effet testé |
| Effet du site sur les règles (trois premiers : Rues-Basses, Mare de Fonte, Fosse Rouge) | décision 14, [monde §8 et §12](propositions/monde.md), [spec 009](specs/009-regles-cellule-complements.md) | `core_sim`, `godot_bridge` | en cours (température, lumière, richesse, courant ; pas d'espèces propres) | Même graine, deux sites : eau, nourriture, espèces et pilotage diffèrent, mesurés par un test |
| Fin de phase au quatrième palier : bilan, arbre de lignée, classement des rivales | décisions 4 et 23, [boucle-de-jeu §6](propositions/boucle-de-jeu.md) | `core_sim`, `godot_bridge`, `godot/game` | en cours (bilan et classement faits ; pas d'arbre) | Une partie peut se terminer et affiche le bilan |
| Image : les 12 corrections de l'audit | [audit d'image](audits/photorealisme-cellule.md) | `godot/shaders`, `godot/scripts`, `godot/ui` | en cours (sept faites, cinq à juger à l'image) | Captures avant et après jugées |
| Ouverture : la vue de l'espace suit le site choisi | décision 29, [ouverture](propositions/ouverture.md) | `godot/opening`, `godot/game/game.gd` | fait, à juger en jeu | Deux sites donnent deux arrivées différentes |

### J2. Première créature jouable

Ordre de [corps-et-competences §8](propositions/corps-et-competences.md). Source du jalon : [le-jeu-complet](propositions/le-jeu-complet.md) et [spec 008](specs/008-creature-jouable.md) (la première nuit).

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Calcul du corps : masse, allures, saut, vol, nage, fouissage, grimpe | [spec 005](specs/005-corps-et-capacites.md) | `crates/creature_core` | fait | `cargo test -p creature_core` passe |
| Passer les capacités et le maillage à Godot | spec 005, [creature-mesh](perf/creature-mesh.md) | `godot_bridge`, `creature_mesh` | fait | Une recette s'affiche en jeu avec son maillage calculé |
| Marche, course et saut pilotés par le corps calculé | [locomotion](references/locomotion.md), [biomecanique](references/biomecanique.md) | `godot/locomotion`, `godot_bridge/src/walker.rs` | fait | Trois corps de référence se déplacent visiblement différemment, vitesses issues de Rust |
| Dans le vrai paysage | [spec 010](specs/010-assemblage.md) | `godot/shore` | fait | La créature marche sur la rive à la place de la gélule du marcheur |
| Peau et yeux en jeu, avec niveaux de détail | [passes-de-rendu §5](references/passes-de-rendu.md) | `godot/creature`, `godot/shore` | en cours (en jeu ; sans niveaux de détail, non mesuré) | Même matière au studio et dans le paysage, 60 images/s mesurées |
| Voix d'après le corps | décision 37, [voix-creatures](references/voix-creatures.md) | `godot/audio/voice` | en cours (en jeu ; réglée surtout par préréglage) | La créature jouée crie avec une voix tirée de sa recette |
| Planer puis voler, nager, puis creuser et grimper | décisions 31 et 34, [corps-et-competences §3 et §6](propositions/corps-et-competences.md) | `godot_bridge`, `godot/shore` | en cours (vol et nage en jeu ; creuser et grimper absents) | Chaque déplacement est jouable et refusé à un corps qui n'en a pas les moyens, avec la raison |
| Éditeur de créature (« la Trame ») | [spec 011](specs/011-la-trame-editeur-de-creature.md), décisions 66 à 69 | `godot/editor`, `creature_core`, `creature_mesh`, `godot_bridge` | à faire (spec écrite) | Changer un choix change les chiffres et le corps |
| Chaque partie différente (« la Donne ») | [spec 012](specs/012-la-donne-tirage-par-partie.md), décisions 70 et 71 | `core_sim`, `creature_mesh`, `godot/landscape`, `godot/weather` | à faire (spec écrite) | Deux graines donnent des créatures et des événements différents |
| Organes étranges de l'an 6200 (quatre d'abord : lanternes, voile de vent, estomac à plastique, flancs électriques) | décisions 32 et 35, [corps-et-competences §7](propositions/corps-et-competences.md) | `creature_core`, `creature_mesh`, `godot/creature` | en cours (parure visuelle sur les corps de démonstration ; aucun effet) | Les quatre se voient, pèsent, coûtent et changent le jeu |

### J3. Monde vivant

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Rivière avec courant | [monde-procedural §4 et §5](references/monde-procedural.md) | `godot/landscape`, `godot_bridge/src/walker.rs` | fait (tracé fixe) | Un corps qui nage dérive ; l'eau se brise sur les pierres |
| Météo branchée, règles portées en Rust | [spec 006](specs/006-meteo.md) | `core_sim`, `godot/weather` | en cours (sur la rive ; règles météo en GDScript) | Le temps du site arrive par `Snapshot` et a un effet (boire, froid, traces) |
| Événements rares | décision 39 | `godot/weather` | en cours (tirés en partie, peu visibles) | Ils se produisent en partie, tirés par le serveur |
| Plantes comestibles | [idées 03](idees/03-plantes-comestibles.md) | `godot/landscape`, `core_sim/src/shore.rs` | fait | Manger une plante rend de l'énergie |
| Petite faune, vent, pollen, rosée, selon la taille | décision 27, [sélection §2 et §3](idees/00-selection.md) | `godot/landscape` | en cours (insectes et vent en place) | Chaque couche s'éteint hors de sa plage |
| Éléments interactifs, bois mort, litière | [monde-procedural §3 et §5](references/monde-procedural.md) | `godot/landscape`, `core_sim` | en cours (bois mort et litière ; manger et boire seuls) | Pousser, casser, secouer, se cacher changent l'état côté serveur |
| Matériaux et lumière | [passes-de-rendu](references/passes-de-rendu.md), [veille](references/veille-textures-eclairage.md), [ADR 0004](adr/0004-passage-a-godot-4.8.md) | `godot/landscape`, `godot/shaders` | en cours (Godot 4.8, ombres de contact) | 60 images/s en 1080p mesurées, carte libre |
| Écosystème relié au jeu | [spec 002](specs/002-ecosysteme-l2.md), décision 24 | `eco_sim`, `server` | en cours (bibliothèque seule) | Surchasser fait baisser une population en partie ; chasseurs présents sur chaque site |

### J4. Passage cellule vers créature, boucle complète

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Grappe pluricellulaire et Étiage (à prototyper à part) | décision 4, [phase-cellule §6](propositions/phase-cellule.md) | `core_sim`, `godot` | à faire | La grappe se dirige comme un corps et franchit le chenal |
| Héritage de la cellule vers la recette de créature | [phase-cellule §11](propositions/phase-cellule.md), [monde §10](propositions/monde.md) | `creature_mesh/src/families.rs` | fait (le site n'y entre pas) | Deux lignées différentes donnent deux corps de départ différents |
| Transition jouée et sauvegarde de partie | [MASTER_PROMPT](../MASTER_PROMPT.md), [spec 010](specs/010-assemblage.md) | `godot/game` | fait, jamais joué à la main | On va du globe à la créature, on quitte, on reprend |

### Plus tard

| Sujet | Source | État |
|---|---|---|
| Multijoueur : les bots du solo remplacés par des joueurs | décision 30, [phase-cellule §9](propositions/phase-cellule.md), [net](perf/net.md) | mis de côté par Tom ; réseau déjà écrit, budget dépassé au dernier palier |
| Site irradié caché (l'Anneau Muet) | décision 17, [monde §6](propositions/monde.md) | en partie (sur le globe, rive irradiée ; aucune règle d'irradiation) |
| Tribu, civilisation, espace | [MASTER_PROMPT §7](../MASTER_PROMPT.md) | à faire |
| Revue juridique : GPL et Steam, noms d'organites | [decisions](propositions/decisions.md), [ADR 0003](adr/0003-gpl-et-steamworks.md) | à faire, avant toute sortie commerciale |
| Contact avec l'équipe de Thrive | [ADR 0002](adr/0002-reprise-thrive.md) | Tom l'écrit lui-même (leur projet refuse les messages rédigés par une IA) |

## Décisions de Tom qui cadrent tout

Résumé de [decisions.md](propositions/decisions.md), qui fait foi.

1. Solo d'abord ; des bots tiennent la place des futurs joueurs (30).
2. On commence par la phase cellule, vue de dessus ; troisième personne ensuite (1, 18).
3. Photoréaliste et jouable : 60 images/s en 1080p sur une RTX 3060 Ti (11).
4. La vraie Terre vers 6200, après la catastrophe de 2200 ; on choisit où naître, et cela compte (13, 14, 16).
5. Étrangeté assumée : faune dystopique, mais sur un socle scientifique (32, 35).
6. Le corps décide : os, muscles, biomécanique ; vol et nage en priorité (31).
7. Déblocages gardés d'une partie à l'autre, sans achat, qui élargissent les choix et non la puissance (33).
8. Ce qu'on affiche dépend de la taille du joueur (27).
9. Interface « Membrane » ; guide, météo, voix des créatures (15, 36, 37, 39).
10. Pas de questions à Tom : choisir, noter, continuer ; il corrige en voyant ([CLAUDE.md](../CLAUDE.md), « Rythme »).
11. Un éditeur de créature à la sortie de l'eau, et des parties différentes à chaque fois (66 à 71).
12. Le travail est organisé en studio : cinq directions et un producteur ([charte](studio/README.md)).

## Dette de vérification

De [a-auditer.md](a-auditer.md) et de [perf/](perf/).

- **Essai à la main** : Tom a joué à midi le 22/12 (« bonne ébauche », retours dans [ETAT.md](ETAT.md)). Jamais vérifiés : manette, durée réelle d'une journée, son à l'oreille. Réglages de vitesse, coûts et densités provisoires.
- **Mesures faussées ou périmées** : cellule (mesurée avant la refonte du rendu) ; paysage (autres fenêtres Godot ouvertes, version finale non mesurée) ; météo (à refaire au repos).
- **Jamais mesuré** : milieu sans soleil, peau des créatures, HUD aux niveaux allégé et minimal, carte plus faible, version exportée.
- **Hors budget** : débit réseau au dernier palier (26,6 Ko/s pour 16) ; maillage d'aperçu des corps extrêmes (au-delà de 30 ms) ; cuisson des motifs de peau (près de 5 min pour trois créatures).
- **Défauts connus** : plis et sauts de poids aux jonctions, membres granuleux, écailles facettées ; empreintes peu lisibles ; rectangle gris dans la capture des options.
- **Non relu** : specs 001 à 003 par le `reviewer` ; écosystème (plafond de 40 espèces, constantes à la main, références citées de mémoire).
- **Licences** à vérifier : bruit et hachage de la peau des créatures.
- **Périmé dans `a-auditer.md`** : les arbres ont désormais des niveaux de détail et la poutre d'acier a été retirée ([landscape-proof](perf/landscape-proof.md)).
- **Performance** : mesure et optimisation reportées à l'intégration complète (décision de Tom).

## Demandes de Tom pas encore servies

Les retours de l'essai du 22/12 à midi sont dans [ETAT.md](ETAT.md) et dans les tableaux du [studio](studio/README.md).

| Demande | Ce qui manque | Jalon |
|---|---|---|
| Le lieu de naissance change l'eau, la nourriture et les dangers (14) | Rive, relief, abri et nourriture propres à chaque site ; chasseuse identique partout | J1, J3 |
| Déblocages et écran de complétion (33) | Strate à cinq couches en jeu ; pistes de Lignée et carnet à faire | J1 |
| L'ouverture suit le site choisi (29) | Fait, à juger en jeu | J1 |
| Chasseurs et espèces minimales sur chaque site (24) | `eco_sim` non retouché depuis la décision | J1, J3 |
| Abysses : noir profond, éclair d'alarme adouci (25) et bioluminescence en zones sombres (19) | Lueurs en jeu ; éclair adouci non appliqué | J1 |
| Corps à os et muscles, compétences, vol et nage (31, 34) | Creuser et grimper | J2 |
| Faune étrange de l'an 6200 (32) | Organes étranges absents de la créature jouée | J2 |
| Voix des créatures (37) | En jeu ; à juger à l'oreille | J2 |
| Météo par région avec conséquences (39) | Climat de la rive ; rien à boire dans les flaques, traces sans effet | J3 |
| Détail selon la taille (27) | Fait pour le décor ; pas de chargement du lointain selon la taille | J3 |
| Lieu caché (17) | Sur le globe et jouable ; pas de règle d'irradiation ni de mémoire dans la sauvegarde | plus tard |
| Outil 3D « bob » ([CLAUDE.md](../CLAUDE.md)) | Non installé : exécutable Linux seul, à réévaluer | hors jalon |
