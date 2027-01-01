# Documentation de PROPAGULE

Point d'entrée : [ETAT.md](ETAT.md) (le jeu aujourd'hui), [ESSAIS.md](ESSAIS.md) (retours des essais de Tom), [ROADMAP.md](ROADMAP.md) (état réel et jalons), [studio/README.md](studio/README.md) (qui fait quoi), puis [propositions/decisions.md](propositions/decisions.md) (ce qui est tranché). En cas de désaccord entre documents : les décisions, puis les ADR, puis la spec, puis les propositions.

États : **à jour** ; **en partie dépassé** ; **périmé** (remplacé, gardé pour mémoire) ; **proposition** (design non construit ou construit en partie) ; **référence** (étude, à relire avant usage) ; **relevé** (mesure datée). État relevé le 22/12/2026 après-midi.

## Racine du dépôt

| Document | À quoi il sert | État |
|---|---|---|
| [README](../README.md) | Présenter, lancer, vérifier le jeu | en partie dépassé (voir [ETAT.md](ETAT.md) pour le lancement) |
| [CLAUDE.md](../CLAUDE.md) | Invariants et façon de travailler, lu par tous les agents | à jour, sauf `bevy_ecs` et `tests/visual/`, absents du code |
| [MASTER_PROMPT.md](../MASTER_PROMPT.md) | Plan d'origine, jalons, dépôts à réutiliser | en partie dépassé (voir sa première ligne) |
| [THIRD_PARTY.md](../THIRD_PARTY.md) | Emprunts et licences | à jour |

Les consignes des agents sont dans `.claude/` : [essaim.md](../.claude/essaim.md) (règles communes), `agents/` (un rôle par fichier), `skills/` (procédures : spec, adr, verify, capture, référence, budget de performance…).

## Pilotage (`docs/`)

| Document | À quoi il sert | État |
|---|---|---|
| [ETAT.md](ETAT.md) | Le jeu aujourd'hui, comment le lancer, retours de l'essai de Tom, ce qui n'est pas vérifié | à jour au 27/12/2026, 2 h |
| [ROADMAP.md](ROADMAP.md) | Où on en est, jalons, dette, demandes en attente | à jour |
| [a-auditer.md](a-auditer.md) | Vérifications remises à plus tard | en partie dépassé (Tom a joué à la main à midi) ; recoupe la « dette » de la ROADMAP |
| [CHECKLIST.md](CHECKLIST.md) | Checklist des recherches et idées : fait, à moitié, à faire | tenue par les directions ; synthèse sans les derniers ajouts de Tom |

## `monde/` : les systèmes du monde

| Document | À quoi il sert | État |
|---|---|---|
| [README](monde/README.md) | Une page par système de la direction Monde : textures du terrain, reflets du ciel dans l'eau, réglages vidéo du paysage, chargement par étapes, neige, globe et ouverture | à jour au 22/12 ; pages des lots en cours à venir |

## `studio/` : organisation du travail

Cinq sessions de direction et un producteur. Chaque direction tient son tableau.

| Document | À quoi il sert | État |
|---|---|---|
| [README.md](studio/README.md) | Charte : périmètres d'écriture, règles communes, messages | à jour |
| [dir-jeu.md](studio/dir-jeu.md) | Tableau jeu et interface | fermé le 1/01/2027 |
| [dir-monde.md](studio/dir-monde.md) | Tableau monde | fermé le 1/01/2027 |
| [dir-creatures.md](studio/dir-creatures.md) | Tableau créatures | fermé le 1/01/2027 |
| [dir-son.md](studio/dir-son.md) | Tableau son | fermé le 1/01/2027 |
| [dir-technique.md](studio/dir-technique.md) | Tableau technique | fermé le 1/01/2027 |
| [chantier.md](studio/chantier.md) | Tableau unique du chantier en cours (décision 349) | vivant |
| [pont.md](studio/pont.md) | Demandes d'accès au pont Rust | fermé le 1/01/2027 |

## `technique/` : comment ça marche

Moteur, outils et pont, pour quelqu'un qui arrive sans contexte. Tenu par `dir-technique`.

| Document | À quoi il sert | État |
|---|---|---|
| [verifier-et-lancer.md](technique/verifier-et-lancer.md) | Scripts de vérification, variables, reconstruction du pont, arguments du jeu | à jour |
| [satellite.md](technique/satellite.md) | Caméra libre de l'orbite au sol pour le monde ouvert (`SATELLITE.cmd`, `scripts/satellite.sh`) ; correspondance entre la sphère et la carte | marche de 40 km au sol, jugé 7/10 |
| [pont.md](technique/pont.md) | Fonctions du pont Rust classe par classe, et ce que la DLL contient | à jour |
| [precalcul-et-chargement.md](technique/precalcul-et-chargement.md) | Cache disque, chargement par étapes, rideau, chauffe des shaders | à jour |
| [reglages-video.md](technique/reglages-video.md) | `VideoSettings`, préréglages, netteté, GI | à jour |
| [image-bloquee.md](technique/image-bloquee.md) | le gel de 4 à 6 s en course : ce qui est prouvé, le réglage posé | à jour |

## `optimisation/` : pistes relevées dans le code

Les listes viennent d'une lecture du code, sans mesure : les gains sont estimés. Les mesures sont dans `mesures.md`. Réparties entre les directions par [dir-technique](studio/dir-technique.md).

| Document | Sujet | État |
|---|---|---|
| [rendu.md](optimisation/rendu.md) | Gains de rendu rapides | en partie dépassé |
| [paysage.md](optimisation/paysage.md) | Paysage | référence |
| [creature-et-rive.md](optimisation/creature-et-rive.md) | Créatures et rive | en partie dépassé |
| [cellule-interface-son-chargement.md](optimisation/cellule-interface-son-chargement.md) | Cellule, interface, son, chargements | référence |
| [precalcul.md](optimisation/precalcul.md) | Précalcul et écran de chargement | en partie dépassé ; référence ; socle construit (`godot/bake/`) |
| [reutilisation.md](optimisation/reutilisation.md) | Réemplois, doublons, idées | référence |
| [mesures.md](optimisation/mesures.md) | Mesures de performance datées | relevé |
| [chargement-rive.md](optimisation/chargement-rive.md) | Diagnostic des gels au chargement de la rive | en partie dépassé |

## `gdd/` : vision et recherche

| Document | À quoi il sert | État |
|---|---|---|
| [vision.md](gdd/vision.md) | Le jeu en une page | en partie dépassé (brouillon, questions tranchées) |
| [ouverture-effet-wow.md](gdd/ouverture-effet-wow.md) | Recherche sur ce qui rend une ouverture marquante | référence |

## `son/` : le son

Comment marche le son, comment l'essayer et le brancher. Tout est calculé par le code ; vérifié par mesure seulement, jamais écouté. Des corrections de timbre étaient en cours le 22/12/2026.

| Document | À quoi il sert | État |
|---|---|---|
| [README.md](son/README.md) | Vue d'ensemble, carte des fichiers | à jour |
| [brancher-un-son.md](son/brancher-un-son.md) | Pour les autres directions : quel appel pour quel événement | à jour |
| [banques-et-caches.md](son/banques-et-caches.md) | Calcul, cache, premier lancement | à jour |
| [mixage-et-bus.md](son/mixage-et-bus.md) | Bus, niveaux, volumes, mesures | à jour |
| [musique.md](son/musique.md) | Scènes, bascules, signatures | à jour |
| [voix-des-creatures.md](son/voix-des-creatures.md) | Voix déduite du corps | à jour |
| [ambiance-de-la-rive.md](son/ambiance-de-la-rive.md) | API de la rive, faune, annonces | à jour |
| [cellule.md](son/cellule.md) | Son de la phase cellule et des menus | à jour |
| [trame.md](son/trame.md) | Son de l'éditeur de créature | à jour |
| [rendre-et-mesurer.md](son/rendre-et-mesurer.md) | Extraits et contrôles sans écoute | à jour |

## `propositions/` : design

| Document | À quoi il sert | État |
|---|---|---|
| [decisions.md](propositions/decisions.md) | Décisions prises, fait foi | à jour |
| [gameplay-complet.md](propositions/gameplay-complet.md) | Rendre le jeu plus complet : dix choix pour Tom, trois vagues, ce qui change ou s'annule | proposition du 27/12, attend Tom |
| [phase-cellule.md](propositions/phase-cellule.md) | Design complet de la phase cellule | proposition, construite en partie ; touches et multijoueur à relire avec le code et la décision 30 |
| [boucle-de-jeu.md](propositions/boucle-de-jeu.md) | Récompenses, difficulté, ordre des règles à ajouter | proposition ; lignes 1, 2, 4 à 8 faites |
| [progression.md](propositions/progression.md) | Déblocages (Lignée et Strate), complétion | proposition ; premier lot de la Strate fait |
| [monde.md](propositions/monde.md) | La Terre de 6200, sites, vestiges, site caché | proposition ; globe et réglages de règles par site faits |
| [corps-et-competences.md](propositions/corps-et-competences.md) | Phase créature : corps, capacités, organes étranges | proposition ; marche, saut, nage et vol en jeu |
| [ouverture.md](propositions/ouverture.md) | Découpage de la séquence d'ouverture | à jour en gros ; le son et « à décider » à relire |
| [le-jeu-complet.md](propositions/le-jeu-complet.md) | Vision du jeu complet : but, dangers, sauvegarde, civilisation | proposition ; source du jalon créature |

## `specs/` : une spec par tâche

| Document | À quoi il sert | État |
|---|---|---|
| [001](specs/001-preuve-phase-cellule.md) | Preuve de la phase cellule, interface du pont | fait, 22/12/2026 |
| [002](specs/002-ecosysteme-l2.md) | Écosystème L2 et dix sites | construite, non reliée au jeu |
| [003](specs/003-hud-membrane.md) | Interface « Membrane » | fait, 22/12/2026 |
| [004](specs/004-recompenses-et-effort.md) | Effort, division, ébauches, événements | fait (règles, pont, affichage), 22/12/2026 |
| [005](specs/005-corps-et-capacites.md) | Corps format 2, capacités, branchement, vol et nage | en jeu pour marche, saut, nage et vol ; creuser et grimper à faire |
| [006](specs/006-meteo.md) | Météo et ciel | en GDScript, dans le paysage et sur la rive ; à porter en Rust |
| [007](specs/007-deblocages-premier-lot.md) | Déblocages : premier lot de la Strate | fait côté Godot |
| [008](specs/008-creature-jouable.md) | Créature jouable : la première nuit | construite en partie ; portée à l'aube en jeu ; choix provisoires à valider par Tom |
| [009](specs/009-regles-cellule-complements.md) | Compléments des règles de cellule | fait et allumé en jeu ; rythme provisoire, à régler en jouant |
| [010](specs/010-assemblage.md) | Assemblage : un seul jeu, lancement, première nuit, portée | fait ; les mentions « jamais joué à la main » datent d'avant l'essai de Tom |
| [011](specs/011-la-trame-editeur-de-creature.md) | La Trame : éditeur de créature à la sortie de l'eau | règles écrites ; écran en cours |
| [012](specs/012-la-donne-tirage-par-partie.md) | La Donne : chaque partie différente | règles écrites ; branché sur la rive, pas joué |
| [021](specs/021-mare-tiree.md) | La mare tirée : cellules sauvages et rivales de chaque partie | tirage codé et testé ; pas branché |

## `systemes/` : une page par système construit

| Document | À quoi il sert | État |
|---|---|---|
| [options-commandes-image.md](systemes/options-commandes-image.md) | Panneaux Commandes et Image, réglages vidéo | à jour au 22/12/2026 |
| [camera-de-la-rive.md](systemes/camera-de-la-rive.md) | Caméra de l'âge de la créature | à jour au 22/12/2026 |
| [rideau-de-chargement.md](systemes/rideau-de-chargement.md) | Rideau entre les scènes | à jour au 22/12/2026 |
| [cellule-rythme-refus-souffle.md](systemes/cellule-rythme-refus-souffle.md) | Rythme de la cellule, refus de manger, essoufflement | à jour au 22/12/2026 |
| [ecran-style-membrane.md](systemes/ecran-style-membrane.md) | Comment faire un écran dans le style « Membrane » | à jour au 22/12/2026 |
| [menu-et-ecrans.md](systemes/menu-et-ecrans.md) | Menu, crédits, première ouverture, choix de l'allure, parcours des écrans | à jour au 22/12/2026 |
| [la-donne.md](systemes/la-donne.md) | Tirage par partie : règles, pont, rive | à jour au 22/12/2026 |
| [carte-du-monde.md](systemes/carte-du-monde.md) | Terre condensée de 64 × 32 km : relief, rivières, climat, douze biomes, dix lieux reliés à pied | règles testées ; pas branché |
| [ecoute-du-monde.md](systemes/ecoute-du-monde.md) | Ce qu'on entend en un point de la carte : biomes, mer, rivière, vent ; pont vers Godot | règles testées ; pas branché |
| [especes-du-monde.md](systemes/especes-du-monde.md) | Qui vit dans quelle province, de quel niveau, avec quel caractère ; réactions et confiance | règles testées ; pas branché |
| [troupeaux.md](systemes/troupeaux.md) | Où vivent les groupes de bêtes du monde ouvert ; brouter, guetter, s'écarter, fuir | règles testées ; pas branché |
| [collisions-des-corps.md](systemes/collisions-des-corps.md) | Monde ouvert : deux créatures ne se traversent pas ; forme d'un corps, partage selon la masse, contrôles | règle testée ; branché |
| [vivre-dans-le-monde.md](systemes/vivre-dans-le-monde.md) | Besoins du corps, horloge en rond, coups des bêtes, mort, gîte et sauvegarde du monde ouvert | règles testées ; pas branché |
| [chargement-de-la-rive.md](systemes/chargement-de-la-rive.md) | Étapes du chargement de la rive, mesures | à jour au 22/12/2026 |
| [la-trame.md](systemes/la-trame.md) | Composition de la créature : règles | à jour au 22/12/2026 |
| [rive-guide-touches-sons.md](systemes/rive-guide-touches-sons.md) | Guide, touches réassignables et sons de la rive | à jour au 22/12/2026 |
| [rive-sens-et-regime.md](systemes/rive-sens-et-regime.md) | Sens et régime du corps composé sur la rive ; vue de la Coureuse | à jour au 22/12/2026 |
| [creatures.md](systemes/creatures.md) | Créatures : page d'entrée | à jour au 22/12/2026 |
| [creatures-recette.md](systemes/creatures-recette.md) | Recette format 3, bouche, yeux, `compose`, lignes de trame | à jour au 22/12/2026 |
| [creatures-sens.md](systemes/creatures-sens.md) | Vue et bouche mesurées sur le corps | à jour au 22/12/2026 |
| [creatures-faune.md](systemes/creatures-faune.md) | Corps et robes tirés d'une graine | à jour ; pas branché dans Godot |
| [creatures-chair.md](systemes/creatures-chair.md) | Chair : masses des membres, section du tronc, corps de banc | à jour ; pas encore vu dans Godot |
| [creatures-peau.md](systemes/creatures-peau.md) | Peau, œil, mouillé, duvet, chairs | à jour (état commité) |
| [creatures-ailes.md](systemes/creatures-ailes.md) | Ailes en tissu et repli | chantier en cours |
| [creatures-pose-et-allures.md](systemes/creatures-pose-et-allures.md) | Marche, trot, galop, vol, repos | chantier en cours |
| [creatures-optimisations.md](systemes/creatures-optimisations.md) | Ce qui est coupé quand on ne le voit pas ; où part le temps d'un corps ; trace de référence de la pose | à jour ; gains non mesurés |
| [creatures-pose-rust.md](systemes/creatures-pose-rust.md) | La pose des corps portée en Rust (`creature_mesh::rig`), rejouée contre des traces | écrit et rejoué hors ligne ; pas encore branché au pont ni au jeu |
| [creatures-voix.md](systemes/creatures-voix.md) | Voix : branchement côté corps | à jour au 22/12/2026 |
| [creatures-construction.md](systemes/creatures-construction.md) | Animation de construction du corps (os, muscles, bouche et yeux, peau, souffle) | écrit ; pas branché dans la Trame |
| [portees.md](systemes/portees.md) | Trois petits à choisir : la règle, ses chiffres, ses limites | à jour au 27/12/2026 |
| [creatures-bancs-et-planches.md](systemes/creatures-bancs-et-planches.md) | Scènes d'essai, arguments, planches | à jour (état commité) |

## `adr/` : décisions techniques

| Document | À quoi il sert | État |
|---|---|---|
| [0001](adr/0001-versions-figees.md) | Versions figées (Godot, gdext) | Godot remplacé par 0004, le reste à jour |
| [0002](adr/0002-reprise-thrive.md) | Étude de reprise de Thrive | à lire avec 0003 : rien n'est repris |
| [0003](adr/0003-gpl-et-steamworks.md) | GPL et Steam | à jour, revue juridique à faire |
| [0004](adr/0004-passage-a-godot-4.8.md) | Passage à Godot 4.8 | à jour |
| [0005](adr/0005-monde-continu.md) | Monde continu : coordonnées, morceaux, hauteur unique | proposé |
| [0006](adr/0006-grottes-locales.md) | Grottes locales : volumes posés sur le champ de hauteur | proposé |
| [0008](adr/0008-le-pays-vit-dans-core-sim.md) | L'écosystème vit dans `core_sim`, gardé en instantané | accepté, provisoire |

## `references/` : études avant de construire

| Document | À quoi il sert | État |
|---|---|---|
| [biomecanique.md](references/biomecanique.md) | Faits et formules du corps | référence |
| [anatomie-mammiferes.md](references/anatomie-mammiferes.md) | Os, chair, tronc, têtes et pieds des mammifères, en règles codables | référence ; estimations marquées |
| [anatomie-aquatique.md](references/anatomie-aquatique.md) | Corps, nageoires et peaux des animaux d'eau | référence ; estimations marquées, photos à regarder |
| [ailes-et-masses.md](references/ailes-et-masses.md) | Quelle aile pour quel poids : envergure, surface et forme pour dix plans d'aile, plafonds de masse, battement | référence ; mesuré, calculé et estimé marqués à part |
| [arcades-et-joues.md](references/arcades-et-joues.md) | Arcade, pommette, bouche, mâchoire et ce qui pend, pour chacun des 20 types de tête ; ce que le réel dit de la règle 16 de la spec 045 | référence ; saillies d'arcade estimées sur photo |
| [cretes.md](references/cretes.md) | Crêtes, crinières et barbes : chez qui, de quelle taille, en quelle matière, et les seize types de tête qui n'ont rien de dressé | référence ; tailles surtout estimées sur photo |
| [oreilles.md](references/oreilles.md) | Oreilles : taille, attache et forme pour chaque type de tête, effet du climat, mouvement | référence ; mesuré, calculé et relevé sur photo marqués à part |
| [oreilles-complement.md](references/oreilles-complement.md) | Oreilles du tapir, du saïga et du tamanoir ; place chez élan, puma, loup, lièvre ; écart de face de sept animaux | référence ; détail et sources du tableau principal |
| [oreille-de-roussette.md](references/oreille-de-roussette.md) | Oreille de roussette, modèle de l'Éventail : taille, place, forme, poses, fautes à éviter | référence ; photos à 15 % près |
| [pieces-de-surface.md](references/pieces-de-surface.md) | Cornes, oreilles, poils, peaux, pieds : types et fabrication | référence ; estimations marquées, photos à regarder |
| [locomotion.md](references/locomotion.md) | Locomotion procédurale et architecture retenue | référence, preuve faite |
| [monde-procedural.md](references/monde-procedural.md) | Outils, interactions, cours d'eau, plan en lots | référence ; l'inventaire du paysage peut avoir changé |
| [passes-de-rendu.md](references/passes-de-rendu.md) | Techniques de rendu, choix, budget | référence ; une partie des ajouts est faite |
| [veille-textures-eclairage.md](references/veille-textures-eclairage.md) | Nouveautés textures et éclairage | référence |
| [paysage.md](references/paysage.md) | Photos et observations de rive | référence |
| [textures.md](references/textures.md) | Moins de répétition, plus de relief | référence, lot en cours |
| [effet-waouh.md](references/effet-waouh.md) | Impression de jeu fini : ciel de nuit, nuages, détails | référence, lot en cours |
| [yeux.md](references/yeux.md) | Yeux d'animaux réels, pour le shader de l'œil | référence, non relue en détail |
| [ailes-repliees.md](references/ailes-repliees.md) | Ailes repliées et atterrissage chez les animaux | référence, non relue en détail |
| [musique.md](references/musique.md) | Motif de quatre notes et son usage | en partie dépassé (voir [son/musique.md](son/musique.md)) |
| [polices.md](references/polices.md) | Polices retenues et écartées | à jour |
| [son-anti-generique.md](references/son-anti-generique.md) | Règles pour un son qui ne fait pas synthétique | référence |
| [voix-creatures.md](references/voix-creatures.md) | Voix procédurale : choix et prototype | référence ; prototype dépassé (voir [son/voix-des-creatures.md](son/voix-des-creatures.md)) |
| [vol-et-nage.md](references/vol-et-nage.md) | Sensations et prototype du vol et de la nage (`godot/flight/`) | périmé : prototype remplacé, notes de sensation encore utiles |

## `audits/`

| Document | À quoi il sert | État |
|---|---|---|
| [photorealisme-cellule.md](audits/photorealisme-cellule.md) | Écart avec de vraies micrographies, 12 corrections | à jour ; corrections appliquées en partie |
| [photorealisme-monde.md](audits/photorealisme-monde.md) | Ce qui sépare le monde 3D d'une photo | en partie dépassé : captures antérieures aux ajouts de la journée |

## `perf/` : mesures et budgets

| Document | À quoi il sert | État |
|---|---|---|
| [cell-proof.md](perf/cell-proof.md) | Scène cellule | périmé (avant refonte du rendu) |
| [landscape-proof.md](perf/landscape-proof.md) | Paysage, profils, restes à faire | périmé (paysage changé depuis) |
| [weather-proof.md](perf/weather-proof.md) | Coût de la météo | périmé, à refaire au repos |
| [hud-membrane.md](perf/hud-membrane.md) | Coût de l'interface | périmé (Godot 4.7.2, écrans ajoutés depuis) |
| [abyss-proof.md](perf/abyss-proof.md) | Technique du milieu sans soleil | non mesuré |
| [creature-proof.md](perf/creature-proof.md) | Peau des créatures | non mesuré |
| [creature-mesh.md](perf/creature-mesh.md) | Temps de maillage | relevé |
| [eco-sim.md](perf/eco-sim.md) | Temps d'une génération | relevé |
| [net.md](perf/net.md) | Débit réseau | relevé ; sujet suspendu (décision 30) |

## `idees/` : réserve d'idées

Rien ici n'est décidé. [00-selection.md](idees/00-selection.md) trie les fichiers 01 à 30 ; les fichiers 31 à 38 ne sont pas triés. [_consigne.md](idees/_consigne.md) est la consigne donnée aux agents qui ont écrit la réserve (périmée).

| Document | Sujet | État |
|---|---|---|
| [00](idees/00-selection.md) | Sélection : à faire tout de suite, couches par taille, écartées | à jour pour 01 à 30 |
| [01](idees/01-nourriture-cellule.md) | Nourriture de la cellule | trié |
| [02](idees/02-flore-aquatique.md) | Flore aquatique microscopique | trié |
| [03](idees/03-plantes-comestibles.md) | Plantes comestibles | trié |
| [04](idees/04-champignons-mousses.md) | Champignons, lichens, mousses | trié |
| [05](idees/05-arbres-forets.md) | Arbres et forêts | trié |
| [06](idees/06-vestiges-quotidien.md) | Vestiges du quotidien | trié |
| [07](idees/07-vestiges-batis.md) | Vestiges bâtis | trié |
| [08](idees/08-vestiges-machines.md) | Vestiges de machines | trié |
| [09](idees/09-vestiges-microscope.md) | Vestiges au microscope | trié |
| [10](idees/10-petite-faune.md) | Petite faune | trié |
| [11](idees/11-microbes-ambiance.md) | Microbes d'ambiance | trié |
| [12](idees/12-realisme-eau.md) | Réalisme de l'eau | trié |
| [13](idees/13-realisme-lumiere-ciel.md) | Lumière et ciel | trié |
| [14](idees/14-realisme-sol-traces.md) | Sol et traces | trié |
| [15](idees/15-realisme-vegetation.md) | Végétation | trié |
| [16](idees/16-realisme-microscope.md) | Prise de vue au microscope | trié |
| [17](idees/17-realisme-creatures.md) | Réalisme des créatures | trié |
| [18](idees/18-realisme-cellules.md) | Réalisme des cellules | trié |
| [19](idees/19-meteo-cycles.md) | Météo et cycles | trié |
| [20](idees/20-details-sonores.md) | Détails sonores | trié |
| [21](idees/21-evenements-cellule.md) | Événements de la phase cellule | trié |
| [22](idees/22-evenements-creature.md) | Événements de la phase créature | trié |
| [23](idees/23-comportements-vivants.md) | Comportements au repos | trié |
| [24](idees/24-secrets-decouvertes.md) | Secrets et découvertes | trié |
| [25](idees/25-interface-vivante.md) | Micro-interactions de l'interface | trié |
| [26](idees/26-site-irradie.md) | Site irradié | trié |
| [27](idees/27-abysses-lumineux.md) | Abysses lumineux | trié |
| [28](idees/28-geologie-mineraux.md) | Géologie et minéraux | trié |
| [29](idees/29-cycle-matiere.md) | Cycle de la matière | trié |
| [30](idees/30-traces-joueurs.md) | Traces des joueurs | trié |
| [31](idees/31-descendants-survivants.md) | Faune descendante de l'an 6200 | non trié |
| [32](idees/32-mutations-jouables.md) | Mutations jouables | non trié |
| [33](idees/33-voler.md) | Voler | non trié |
| [34](idees/34-nager.md) | Nager et plonger | non trié |
| [35](idees/35-predateurs.md) | Prédateurs et dangers | non trié |
| [36](idees/36-vivant-et-vestiges.md) | Le vivant et les vestiges | non trié |
| [37](idees/37-competences.md) | Compétences des créatures | non trié |
| [38](idees/38-plans-de-corps.md) | Plans de corps inédits | non trié |

Aucun document Markdown dans `godot/` ni `crates/`. `_refs/` (clone de Thrive, hors dépôt) n'est pas indexé et ne se lit pas.
