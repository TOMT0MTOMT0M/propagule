# Feuille de route de PROPAGULE

État relevé le 22/12/2026 sur la branche `feat/001-preuve-phase-cellule` (commit `e499548`), en lisant le code et l'historique. Ni Godot ni cargo n'ont été lancés pour l'écrire : « fait » veut dire que le code est là et branché, pas qu'il a été rejoué. D'autres travaux avancent en parallèle : revérifier avant de se fier à une ligne.

Index des documents : [README.md](README.md). Décisions : [propositions/decisions.md](propositions/decisions.md).

## Où on en est

« Jouable » : dans `scenes/game.tscn`. « Démonstration » : scène autonome, non reliée à la partie. « Document » : rien dans le code.

| Partie | Jouable | Démonstration ou code isolé | Document seulement |
|---|---|---|---|
| **Phase cellule** | Choix du lieu sur le globe, ouverture, nage, quatre nourritures, série, effort, frôlement, division, sœurs, choix d'ébauches, mort et renaissance, trois lignées rivales (bots) | `kyste_proof` (éditeur sur un modèle de nage provisoire ; en jeu, E n'ouvre qu'une maquette), `cell_proof`, `abyss_proof` (milieu sans soleil, faux monde) | Fenêtre des bouches, zones et soir, caractères d'espèces, nouveaux organites, fin de phase |
| **Phase créature** | Rien de jouable ; scène de vol `flight_proof` (`godot/flight/`) | `locomotion_proof` (trois corps écrits en GDScript), `creature_proof` (peau en studio), `landscape_proof` (marcheur simple) ; en Rust : `creature_core` (corps format 2, capacités calculées) et `creature_mesh` (maillage), non reliés à Godot | Vol, nage, fouissage, grimpe jouables ; éditeur de créature ; organes étranges |
| **Monde** | Le site choisi change le son et la phrase d'accueil, pas les règles | `globe_proof` (utilisé par le jeu), `eco_sim` (dix sites, évolution, non relié au serveur), `landscape_proof` (rive, rivière au tracé fixe) | Vie des sites en jeu, plantes comestibles, petite faune, éléments interactifs, site irradié |
| **Météo** | Branchée au paysage (`godot/landscape/weather_hook.gd`) | `weather_proof` : règles en GDScript, sur un terrain d'essai | Portage en Rust, conséquences de jeu |
| **Son** | Ambiance et sons procéduraux de la phase cellule | `audio_proof` ; `voice_proof` (voix des créatures) | Musique originale, sons de l'ouverture (à vérifier à l'oreille) |
| **Interface** | HUD, pause, options, guide, voile de mort, cartes d'ébauches, polices | Panneau du Kyste (maquette sans logique) | Écran de collection, bilan de fin, choix des touches |
| **Progression** | Ébauches d'une partie (tirées parmi quatre organites) | Premier lot de la Strate : six dépôts, profil local, annonce (`godot/game/progress/`, `godot/ui/strate/`, [spec 007](specs/007-deblocages-premier-lot.md)) | Lignée et Strate : déblocages, profil, complétion |
| **Multijoueur** | Rien (mis de côté) | `server`, `protocol`, `transport` (mémoire et UDP, testés avec des robots) ; `steam.rs` vide | Relais Steam, salons |
| **Phases suivantes** | Rien | Rien | Tribu, civilisation, espace |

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
| Éditeur (Kyste) relié aux règles | [phase-cellule §5](propositions/phase-cellule.md), ligne 14 de [boucle-de-jeu](propositions/boucle-de-jeu.md) | `godot/kyste`, `godot/ui/cyst_panel.gd`, `protocol`, `server` | en cours | Une forme modelée en partie est validée par le serveur et change la nage |
| Règle manquante : fenêtre des bouches (aujourd'hui, seul le seuil haut existe) | décision 6 | `core_sim/src/rules.rs` (`can_eat`) | à faire | Un test prouve qu'une proie trop petite n'est pas avalée |
| Règles manquantes : caractères d'espèces, zones, creux sombre et soir | [boucle-de-jeu §8](propositions/boucle-de-jeu.md), lignes 9 et 12 | `core_sim` | à faire | Trois conduites distinctes ; une zone sombre change nourriture et dangers |
| Organites obtenus par le vécu, nouveaux organites (Écope, Vanne…) | décision 5, [monde §4](propositions/monde.md), [phase-cellule §4](propositions/phase-cellule.md) | `creature_core/src/cell`, `core_sim` | à faire | Une ébauche dépend d'un geste compté, et chaque organite a un effet testé |
| Effet du site sur les règles (trois premiers : Rues-Basses, Mare de Fonte, Fosse Rouge) | décision 14, [monde §8 et §12](propositions/monde.md), [spec 002](specs/002-ecosysteme-l2.md) | `eco_sim`, `core_sim`, `server`, `godot_bridge` | à faire | Même graine, deux sites : eau, nourriture, espèces et pilotage diffèrent, mesurés par un test |
| Fin de phase au quatrième palier : bilan, arbre de lignée, classement des rivales | décisions 4 et 23, [boucle-de-jeu §6](propositions/boucle-de-jeu.md) | `core_sim`, `protocol`, `godot/game` | à faire | Une partie peut se terminer et affiche le bilan |
| Image : les 12 corrections de l'audit | [audit d'image](audits/photorealisme-cellule.md) | `godot/shaders`, `godot/scripts`, `godot/ui` | à faire | Captures avant et après jugées ; le rectangle gris des options ne se reproduit plus |
| Ouverture : la vue de l'espace suit le site choisi | décision 29, [ouverture](propositions/ouverture.md) | `godot/opening`, `godot/game/game.gd` | à faire | Deux sites donnent deux arrivées différentes (la version courte est faite) |

### J2. Première créature jouable

Ordre de [corps-et-competences §8](propositions/corps-et-competences.md). Source du jalon : [le-jeu-complet](propositions/le-jeu-complet.md) et [spec 008](specs/008-creature-jouable.md) (la première nuit).

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Calcul du corps : masse, allures, saut, vol, nage, fouissage, grimpe | [spec 005](specs/005-corps-et-capacites.md) | `crates/creature_core` | fait (ni pont ni mouvement) | `cargo test -p creature_core` passe |
| Passer les capacités et le maillage à Godot | spec 005, [creature-mesh](perf/creature-mesh.md) | `godot_bridge`, `creature_mesh`, `protocol` | à faire | Une recette s'affiche en jeu avec son maillage calculé |
| Marche, course et saut pilotés par le corps calculé | [locomotion](references/locomotion.md), [biomecanique](references/biomecanique.md) | `godot/locomotion`, `server` | en cours (démonstration seule) | Trois corps de référence se déplacent visiblement différemment, vitesses issues de Rust |
| Dans le vrai paysage | [landscape-proof](perf/landscape-proof.md) | `godot/landscape` | à faire | La créature marche sur la rive à la place de la gélule du marcheur |
| Peau et yeux en jeu, avec niveaux de détail | [passes-de-rendu §5](references/passes-de-rendu.md) | `godot/creature`, `godot/landscape` | en cours (studio seul) | Même matière au studio et dans le paysage, 60 images/s mesurées |
| Voix d'après le corps | décision 37, [voix-creatures](references/voix-creatures.md) | `godot/audio/voice` | en cours (démonstration seule) | La créature jouée crie avec une voix tirée de sa recette |
| Planer puis voler, nager, puis creuser et grimper | décisions 31 et 34, [corps-et-competences §3 et §6](propositions/corps-et-competences.md) | `core_sim`, `server`, `godot` | à faire | Chaque déplacement est jouable et refusé à un corps qui n'en a pas les moyens, avec la raison |
| Éditeur de créature | spec 005, [progression §3.2](propositions/progression.md) | `godot` (nouveau), `creature_core` | à faire | Changer un membre change les chiffres et la démarche |
| Organes étranges de l'an 6200 (quatre d'abord : lanternes, voile de vent, estomac à plastique, flancs électriques) | décisions 32 et 35, [corps-et-competences §7](propositions/corps-et-competences.md) | `creature_core`, `creature_mesh`, `core_sim` | à faire | Les quatre se voient, pèsent, coûtent et changent le jeu |

### J3. Monde vivant

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Rivière avec courant | [monde-procedural §4 et §5](references/monde-procedural.md) | `godot/landscape`, `core_sim` | à faire (rivière fixe, sans courant) | Un corps qui nage dérive ; l'eau se brise sur les pierres |
| Météo branchée, règles portées en Rust | [spec 006](specs/006-meteo.md) | `core_sim`, `protocol`, `godot/weather` | en cours (démonstration GDScript) | Le temps du site arrive par `Snapshot` et a un effet (boire, froid, traces) |
| Événements rares | décision 39 | `godot/weather` | en cours (démonstration) | Ils se produisent en partie, tirés par le serveur |
| Plantes comestibles | [idées 03](idees/03-plantes-comestibles.md) | `godot/landscape`, `core_sim` | à faire | Manger une plante rend de l'énergie |
| Petite faune, vent, pollen, rosée, selon la taille | décision 27, [sélection §2 et §3](idees/00-selection.md) | `godot/landscape` | en cours (couches de taille en place, faune absente) | Chaque couche s'éteint hors de sa plage |
| Éléments interactifs, bois mort, litière | [monde-procedural §3 et §5](references/monde-procedural.md) | `godot/landscape`, `core_sim` | à faire | Pousser, casser, secouer, se cacher changent l'état côté serveur |
| Matériaux et lumière | [passes-de-rendu](references/passes-de-rendu.md), [veille](references/veille-textures-eclairage.md) | `godot/landscape`, `godot/shaders` | en cours (deux passes faites) | 60 images/s en 1080p mesurées, carte libre |
| Écosystème relié au jeu | [spec 002](specs/002-ecosysteme-l2.md), décision 24 | `eco_sim`, `server` | en cours (bibliothèque seule) | Surchasser fait baisser une population en partie ; chasseurs présents sur chaque site |

### J4. Passage cellule vers créature, boucle complète

| Tâche | Source | Code | État | Fini quand… |
|---|---|---|---|---|
| Grappe pluricellulaire et Étiage (à prototyper à part) | décision 4, [phase-cellule §6](propositions/phase-cellule.md) | `core_sim`, `godot` | à faire | La grappe se dirige comme un corps et franchit le chenal |
| Héritage de la cellule vers la recette de créature | [phase-cellule §11](propositions/phase-cellule.md), [monde §10](propositions/monde.md) | `creature_core`, `core_sim` | à faire | Deux lignées différentes donnent deux corps de départ différents |
| Transition jouée et sauvegarde de partie | [MASTER_PROMPT](../MASTER_PROMPT.md) | `server`, `godot` | à faire | On va du globe à la créature, on quitte, on reprend |

### Plus tard

| Sujet | Source | État |
|---|---|---|
| Multijoueur : les bots du solo remplacés par des joueurs | décision 30, [phase-cellule §9](propositions/phase-cellule.md), [net](perf/net.md) | mis de côté par Tom ; réseau déjà écrit, budget dépassé au dernier palier |
| Site irradié caché (l'Anneau Muet) | décision 17, [monde §6](propositions/monde.md) | à faire (préréglage présent dans `eco_sim`, absent du globe, ce qui est voulu) |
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

## Dette de vérification

De [a-auditer.md](a-auditer.md) et de [perf/](perf/).

- **Jamais joué à la main** : commandes clavier et manette, navigation manette de l'interface, dispositions du paysage. Réglages de vitesse, coûts et densités provisoires.
- **Mesures faussées ou périmées** : cellule (mesurée avant la refonte du rendu) ; paysage (autres fenêtres Godot ouvertes, version finale non mesurée) ; météo (à refaire au repos).
- **Jamais mesuré** : milieu sans soleil, peau des créatures, HUD aux niveaux allégé et minimal, carte plus faible, version exportée.
- **Hors budget** : débit réseau au dernier palier (26,6 Ko/s pour 16) ; maillage d'aperçu des corps extrêmes (au-delà de 30 ms) ; cuisson des motifs de peau (près de 5 min pour trois créatures).
- **Défauts connus** : plis et sauts de poids aux jonctions, membres granuleux, écailles facettées ; empreintes peu lisibles ; rectangle gris dans la capture des options.
- **Non relu** : specs 001 à 003 par le `reviewer` ; écosystème (plafond de 40 espèces, constantes à la main, références citées de mémoire).
- **Licences** à vérifier : bruit et hachage de la peau des créatures.
- **Périmé dans `a-auditer.md`** : les arbres ont désormais des niveaux de détail et la poutre d'acier a été retirée ([landscape-proof](perf/landscape-proof.md)).

## Demandes de Tom pas encore servies

| Demande | Ce qui manque | Jalon |
|---|---|---|
| Le lieu de naissance change l'eau, la nourriture et les dangers (14) | Les règles ignorent le site | J1 |
| Déblocages et écran de complétion (33) | Premier lot en jeu (`godot/game/progress/`, `godot/ui/strate/`, [spec 007](specs/007-deblocages-premier-lot.md)) ; étapes 2 à 5 et écran de complétion à faire | J1 |
| L'ouverture suit le site choisi (29) | Lieu d'arrivée fixe | J1 |
| Chasseurs et espèces minimales sur chaque site (24) | `eco_sim` non retouché depuis la décision | J1, J3 |
| Abysses : noir profond, éclair d'alarme adouci (25) et bioluminescence en zones sombres (19) | Réglage non appliqué à la démonstration (l'adoucissement reste une option) ; rien en partie | J1 |
| Corps à os et muscles, compétences, vol et nage (31, 34) | Calcul seul | J2 |
| Faune étrange de l'an 6200 (32) | Idées et propositions seules | J2 |
| Voix des créatures (37) | Démonstration seule | J2 |
| Météo par région avec conséquences (39) | Démonstration en GDScript | J3 |
| Détail selon la taille (27) | Fait dans le paysage pour le décor ; faune et pollen absents | J3 |
| Lieu caché (17) | Rien en jeu | plus tard |
| Outil 3D « bob » ([CLAUDE.md](../CLAUDE.md)) | Non installé : exécutable Linux seul, à réévaluer | hors jalon |
