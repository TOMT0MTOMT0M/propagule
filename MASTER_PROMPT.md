# PROPAGULE — master prompt

État : dépassé en partie par [CLAUDE.md](CLAUDE.md) (solo d'abord, modèles, studio) et par [docs/ROADMAP.md](docs/ROADMAP.md) (jalons).

À donner tel quel à Claude (Opus 5.6) dans une session ouverte sur `T:\propagule`. Établi le 22 décembre 2026 à partir de cinq recherches web ; ce qui n'a pas été vérifié est signalé comme tel.

---

## 1. Ta mission

Tu orchestres le développement de **PROPAGULE**, un jeu d'évolution « de la cellule aux étoiles » sous Godot 4, avec une simulation en Rust. Tu délègues aux sous-agents de `.claude/agents/` (tous en Opus 5.6, sauf `test-runner`) et tu rends compte à Tom, qui décide du design et valide chaque jalon.

Le joueur façonne une espèce dans un éditeur de créatures, la fait survivre et évoluer dans un écosystème simulé, puis la mène à la tribu, à la civilisation et à l'espace. Le jeu se joue seul ou jusqu'à 12 joueurs, en coopération ou en espèces rivales sur la même planète.

Tom vise trois choses, dans cet ordre :
1. **Mieux que le genre.** Le jeu de référence de 2008 et Thrive sont des repères à dépasser, pas des modèles (section 3).
2. **Un rendu réaliste**, dans les limites honnêtes de Godot (section 6).
3. **Aller vite en réutilisant** : le jeu est open source sous GPL v3, donc presque tout le code libre existant est reprenable (section 4).

## 2. Ce qui ne se négocie pas

- **Jeu original.** PROPAGULE a son nom, ses créatures, ses pièces d'éditeur, son interface, ses textes, ses niveaux, sa musique et sa direction artistique. Rien de tout cela ne vient de Spore ni de Thrive. On reprend des idées de systèmes et du code libre, pas l'identité d'un jeu. Rien du tout ne vient d'un jeu propriétaire.
- **Les invariants de `CLAUDE.md`** : règles en Rust, Godot affiche, serveur autoritaire, solo = serveur local, déterminisme strict pour génération, génétique, évolution et économie, recettes en données pures.
- **Une tranche verticale d'abord.** Thrive, après plus de dix ans, a terminé 2 phases sur 9. Cinq phases complètes d'emblée est le moyen sûr d'échouer. On n'ouvre un jalon que si le précédent est fini et amusant seul.
- **Prouver avant de dire « fait ».** Godot sort en code 0 même avec un script ou un shader cassé. Seul le verdict de `/verify` compte.
- **Aucun serveur MCP ni plugin** sans l'accord de Tom. La montée d'une version figée aussi.

## 3. Faire mieux : les faiblesses connues du genre et notre réponse

| Faiblesse constatée | Réponse de PROPAGULE |
|---|---|
| La forme de la créature ne change presque rien ; seules les pièces comptent | Les stats découlent de la morphologie : masse, leviers, surface, centre de gravité, traînée, coût métabolique de chaque organe |
| Évolution de façade | Génome réel, mutations, hérédité ; les autres espèces évoluent aussi, par populations et par niches |
| Cinq jeux en un, tous superficiels | Un socle de contrôles commun à toutes les échelles ; des transitions jouées, sans écran de rupture |
| Les choix passés pèsent peu sur la suite | Sens, régime et morphologie influencent outils, architecture et diplomatie |
| Phase espace répétitive, alertes à traiter à la main | Délégation (gouverneurs, flottes autonomes) ; moins de planètes, chacune avec son écosystème et son histoire |
| Pas de phase aquatique | Nage, pression et vie marine prévues dès la conception de la locomotion |
| Écosystème décoratif | Réseau alimentaire vivant : surchasser provoque un effondrement visible |
| Pas de vrai multijoueur (ni dans le jeu de 2008, ni dans Thrive) | Jusqu'à 12 joueurs sur une planète, dès la tranche verticale |
| Thrive : rendu stylisé | Rendu réaliste : peau en couches, diffusion sous-cutanée, atmosphère, océan, végétation dense |

## 4. Copier d'abord, écrire ensuite

Avant de faire écrire un système, cherche-le dans l'annexe et reprends le code. Le temps gagné va dans ce qui n'existe nulle part : la locomotion de corps arbitraires, le rendu réaliste des créatures, le multijoueur.

- **Reprenable tel quel** : MIT, BSD, Apache-2.0, MPL-2.0, GPL v3. Conserve les en-têtes de licence, note chaque emprunt dans `THIRD_PARTY.md` (nom, URL, licence, commit, fichiers).
- **Mise à jour du 22/12/2026 (ADR 0002 et 0003) : aucun code de Thrive n'est repris ni porté pour l'instant.** Du code dérivé de Thrive bloquerait une sortie Steam sans l'accord de ses auteurs. Le paragraphe suivant décrit ce qui serait reprenable si cet accord était obtenu.
- **Thrive (GPL v3, C#, Godot 4.8)** est la plus grosse source : évolution automatique par niches, système de composés, génération de maillage (surface de convolution, dual contouring, dépliage UV en tâche de fond), passes de texture sur GPU. Comme nos règles vivent en Rust, son code C# se **porte** ; ses shaders et ses algorithmes se reprennent directement. Au jalon 0, l'`architecte` lit le dépôt et dresse la liste précise de ce qui est repris, porté ou laissé.
- **Assets** : CC0 (Poly Haven, ambientCG) de préférence. Les assets de Thrive et Megascans/Fab : licence à lire et à noter avant tout usage.
- **Interdit** : dépôt sans licence, licence « recherche » ou non commerciale (AI4Animation), tout contenu d'un jeu propriétaire.
- **GPL et Steam** : lier le SDK Steamworks (propriétaire) à du code GPL demande une exception de licence, comme le fait Thrive. À traiter par un ADR au jalon 0, avec le texte de l'exception. Non vérifié en détail.

## 5. Architecture

```
crates/creature_core   génome, recette, migrations, validation, stats   (Rust pur)
crates/creature_mesh   champ implicite, maillage, poids, UV, LOD        (Rust pur)
crates/core_sim        ECS (bevy_ecs seul), écosystème, évolution, génération
crates/protocol        Command / Snapshot / Event, versionnés
crates/server          boucle autoritaire, zones d'intérêt, sauvegardes
crates/transport       mémoire | Steam | UDP
crates/godot_bridge    pont gdext, seule crate liée à Godot
godot/                 rendu, interface, sons, éditeurs, contrôles
```

### Réseau : 12 joueurs
- Serveur autoritaire unique : un binaire Rust sans affichage, lancé par un joueur hôte (relais Steam) ou sur une machine dédiée (UDP). Le solo est ce serveur, en local, par canal mémoire.
- Le client envoie des `Command`, reçoit des `Snapshot` delta filtrés par zone d'intérêt et des `Event`. Prédiction du seul joueur local, interpolation du reste.
- Pas de rollback GGRS ni de lockstep : l'état d'un écosystème est trop gros.
- Tous les joueurs d'une session sont dans la même phase ; le passage se décide en commun.
- Fréquences de départ, à mesurer : simulation 30 Hz et envoi 15 à 20 Hz en phases microbe et créature ; 10 à 20 Hz en tribu ; 5 à 10 Hz en civilisation ; galaxie par événements.
- Le débit par client et la charge serveur à 12 joueurs se mesurent avec 12 clients robots dès le jalon 1.
- Le serveur valide portée, coût, cadence et ressources. Un hôte peut tricher : pas de classement mondial fondé sur ces parties.

### Simulation
- Niveaux de détail : L0 individus complets près des joueurs (30 Hz) ; L1 groupes dans la région voisine (1 à 2 Hz) ; L2 populations par espèce et par région (un pas toutes les 10 à 60 s) ; L3 galaxie par événements. Le passage L2↔L0 conserve les effectifs : test automatique.
- Planète découpée en 200 à 2 000 régions (température, humidité, lumière, nutriments). Une espèce = un génome + un effectif par région. Bilan d'énergie : apports moins coûts. Prédation à réponse saturante, refuges, migration.
- Évolution : à chaque génération, quelques mutants par espèce, bilan d'énergie estimé, les meilleurs gardés, spéciation au-delà d'un seuil de distance génétique. Le génome est la même donnée que la recette de l'éditeur.
- IA : gradients chimiques pour les microbes ; utility AI et petite machine à états pour les créatures ; utility AI par métier pour les tribus ; utility AI stratégique à basse fréquence pour les civilisations. Écrite en Rust, pas dans l'arbre de scènes.
- Déplacements sur la sphère : grille sphérique et A* hiérarchique entre régions, grille locale près des joueurs, champs de flux pour les groupes. Le navmesh de Godot ne tient pas sur une sphère.
- Génération : graines hiérarchiques `hash(graine_parent, index, version_générateur)`. Rien n'est stocké tant que rien n'est modifié. PRNG Rust figé et versionné, jamais celui de Godot. Commencer avec un système, puis 50 à 200 étoiles.
- Simulation en coordonnées 64 bits, affichage en simple précision avec origine flottante propre à chaque client. Pas de build double précision au départ.

### Créatures
Chaîne : génome → validation → squelette et champ implicite → surface nets → poids tirés du champ → UV et atlas → LOD → matériaux → contrôleur d'animation.
- Capsules coniques à union lisse ; pièces dures (yeux, dents, griffes, cornes) en maillages d'artiste raccordés à la peau.
- Poids : contribution de chaque os au champ, pas d'influence entre branches éloignées, 4 influences (8 dans l'éditeur).
- Deux modes : aperçu (sous 30 ms) pendant l'édition, cuit (sous 2 s, en tâche de fond, cache par empreinte). 30 à 60 k triangles en LOD0, 80 os au plus, atlas 2K pour le joueur et 1K pour les autres. Budgets à mesurer.
- Animation : cycle de marche procédural par groupes de pattes, pose des pieds par raycast, `TwoBoneIK3D` pour les pattes simples, CCD ou FABRIK pour les longues, `SplineIK3D` pour cou et queue, ressorts en finition. Modes distincts : marche, reptation, nage, vol. La locomotion par apprentissage reste hors périmètre.
- Recette : binaire versionné, entiers quantifiés, ordre canonique, zstd, empreinte de contenu, 2 à 8 Ko. Validée par la même crate côté serveur ; décodeur soumis au fuzzing. On exige génome et stats identiques partout, pas un maillage identique au bit près.
- Références à lire avant de concevoir l'éditeur : `threejs-procedural-animals` (MIT : corps en champs de distance, squelette automatique, skinning par quaternions duaux, fourrure en coques, allures par IK ; à porter) et les notes de runevision sur les créatures paramétriques (une centaine de paramètres lisibles pilotant les paramètres bas niveau ; le hasard pur produit beaucoup de ratés).
- Marche multipattes : un rayon par patte, cible prédite par la vitesse, pas en arc, pattes diagonales alternées, corps aligné sur les appuis. En réseau, on synchronise position, vitesse et graine ; les pattes se calculent localement.
- Contraintes anatomiques dans l'éditeur : une créature étrange doit rester crédible et capable de bouger.
- Bâtiments, véhicules, vaisseaux : pièces modulaires à points d'attache typés, fusionnées en un maillage et un atlas. Même format, même annulation, même peinture que les créatures.

### Partage des créations
Steam Workshop, recettes en données pures. Signalement et blocage en jeu, option « amis seulement » ou « aucun contenu en ligne », mode hors ligne complet. Pas de backend maison tant que le jeu reste sur Steam.

## 6. Rendu réaliste

**Ce qu'il faut savoir.** Godot n'a ni géométrie virtualisée (Nanite) ni équivalent de Lumen ; le remplaçant de SDFGI n'est pas fusionné ; pas de DLSS ni de FSR 3 dans le moteur officiel ; le ray tracing matériel n'offre rien de prêt à l'emploi. Un rendu très soigné est atteignable, la parité avec Unreal ne l'est pas. La direction artistique ne doit donc pas dépendre de l'éclairage global dynamique.

**Socle** : Forward+, Jolt, simple précision avec origine flottante.

**Réglages de départ**
- FSR 2.2 à 0,67, pas de MSAA. Tester tôt le ghosting sur créatures en mouvement et particules.
- Tonemapping AgX, exposition physique cohérente.
- SDFGI au sol, coupé en altitude ; SSIL et SSR en demi-résolution ; ambiance analytique depuis l'orbite.
- Quatre profils : Bas, Moyen, Élevé, Ultra.
- En 4.8 : streaming de textures avec budget VRAM explicite, ombres de contact, occlusion ambiante multi-rebond.

**Briques**
- Planète : quadtree cube-sphère en partant de la démo Cuberact (descente continue de l'orbite au sol, rayon terrestre, origine recentrée), comparé à `godot_voxel` (sphérique, modifiable) par prototype. La démo est mono-caméra : à 12 joueurs, chaque client garde son origine locale et le serveur des coordonnées planétaires. Terrain3D est un terrain plan : scènes planes seulement.
- Relief : filtre d'érosion sans simulation de runevision (MPL-2.0), calculable point par point, donc sur GPU et par chunk. C'est le plus gros gain visuel pour le moins de code. Partir de son code seulement : un portage d'une version antérieure est sous licence non commerciale. Il ne fait ni rivières ni lacs.
- Atmosphère et nuages : `clouds_little_planets` pour le prototype (sphérique, du sol à l'espace, 1,7 à 3,2 ms mesurés par son auteur sur RTX 2060) ; `godot_atmosphere_shader` en alternative.
- Océan : un des deux dépôts FFT comme base près du joueur, version simplifiée au loin ; l'adaptation à la sphère est à faire. Rivage : `godot-rsw` (eau peu profonde sur GPU) en zone locale. Ce qui fait la différence à l'image : écume persistante, sillages, embruns, calibrage sur photos.
- Peau et yeux des créatures : partir des shaders `HumanShaders` (MIT), sans le scan de tête qui les accompagne (droits restrictifs).
- Végétation : MultiMesh découpé par cellules (pas de culling par instance), vent en vertex shader, imposteurs maison ; `VoxelInstancer` si godot_voxel est retenu.
- Peau : PBR en couches, diffusion sous-cutanée, motifs par réaction-diffusion calculés une fois à la cuisson, bibliothèque de détails (écailles, rides, pores) mélangés par masques. Projection en pose de repos.
- Fourrure : coques maison à nombre de couches variable de près, cartes ou simple relief au loin. Aucune solution maintenue n'existe.
- Créatures lointaines : animation allégée, puis animation encodée en texture.
- Physique : gravité radiale maison, collisions seulement près des joueurs, orbites sur rails.
- API expérimentales (`CompositorEffect`, `DrawableTexture2D`) : isolées derrière une interface.

**Où va l'effort.** D'après les démos les plus convaincantes de 2025-2026, le réalisme sous Godot standard vient de l'érosion du relief, de l'atmosphère, des matériaux, de la densité de végétation (instanciation par `RenderingServer`, LOD, imposteurs) et de l'étalonnage AgX, pas d'une technique miracle.

**Ne pas bâtir dessus** : le fork path tracing de NVIDIA (GPU haut de gamme, à compiler soi-même : bon pour des images de référence), le gaussian splatting (lumière figée, incompatible avec un cycle jour/nuit), les « Nanite » communautaires (plus lents au total dans la seule mesure publiée), HDDAGI tant que la PR n'est pas fusionnée, DLSS en addon (binaires propriétaires, problème avec la GPL). Les radiance cascades sont à réévaluer plus tard pour grottes et intérieurs.

**Budget** (à valider par mesure). Machine de référence : le PC de Tom, RTX 3060 Ti (8 Go de VRAM). Objectif : photoréaliste et jouable, soit 60 images/s en 1080p sur cette carte, et 1440p avec FSR 2.2. Cela fait 16,6 ms par image : géométrie 3,5 ; ombres 2,5 ; GI et AO 3 ; atmosphère, nuages et brouillard 2,5 ; eau, transparence et particules 1,5 ; SSR, post-traitement et upscaling 2 ; marge 1,6. Scènes de référence fixes (sol dense, océan, orbite, foule), mesurées effet par effet, seuils bloquants.

## 7. Jalons

Chaque jalon se termine par une démonstration à Tom. Tu ne passes au suivant qu'avec son accord.

**Jalon 0 — Socle et preuves techniques**
1. `git init`, licence GPL v3 (texte officiel), `THIRD_PARTY.md`, workspace Cargo, projet Godot, CI.
2. ADR 0001, versions figées. Essayer **Godot 4.8.x** avec gdext, godot_voxel et gdUnit4 ; si l'un des trois ne suit pas, figer **4.7.2**. Trancher par l'essai, pas par la doc.
3. `scripts/verify.sh`, `smoke.sh`, `shot.sh`, `net-test.sh`, et la vérification que chacun échoue bien quand il doit échouer.
4. Lecture de Thrive par l'`architecte` : liste de ce qui est repris, porté ou laissé. ADR sur l'exception Steamworks.
5. Quatre preuves, chacune jetable :
   - le solo par canal mémoire et deux clients à 150 ms de latence simulée, puis 12 clients robots ;
   - une cellule générée depuis une recette (membrane et organites), affichée dans Godot ;
   - cette cellule nage dans un milieu en vue de dessus, mange et grandit, à deux joueurs ;
   - une créature (colonne et quatre pattes) générée depuis une recette, maillée et skinnée : preuve gardée pour le jalon 5.

**Décision de Tom (22/12/2026) : on commence par la phase cellule.** C'est l'ouverture du jeu, celle qui doit produire l'effet « wow » (voir `docs/gdd/ouverture-effet-wow.md`). C'est aussi le premier jalon le moins risqué : ni marche de corps arbitraires, ni planète entière.

**Jalon 1 — Tranche verticale : la phase cellule.** Un milieu aquatique microscopique en vue de dessus. Éditeur de cellule : forme de la membrane et organites, à noms et formes originaux, chacun avec un coût et un effet physique réel (propulsion, traînée, digestion, défense). Composés et métabolisme : manger, grandir, se diviser. Croissance par paliers avec recul d'échelle : ce qui était une menace devient une proie, et l'on devine en profondeur des êtres bien plus grands. 5 à 8 espèces qui vivent et meurent sans attendre le joueur. Sauvegarde. Multijoueur testé à 12 clients robots et joué à plusieurs, en alliés ou en lignées rivales. Rendu : l'image d'un microscope de documentaire, pas un dessin animé (profondeur de champ, particules en suspension, lumière diffusée dans l'eau, membranes translucides). C'est le jalon qui prouve l'identité du jeu : il doit être amusant.

**Jalon 2 — Écosystème vivant.** Milieu découpé en zones (lumière, température, nutriments), populations par espèce et par zone, évolution des autres espèces par niches, passage L0↔L2, arbre phylogénétique consultable.

**Jalon 3 — Rendu et finition de la phase cellule.** Budgets tenus sur les scènes de référence, sons, musique originale, prise en main à la manette.

**Jalon 4 — Partage.** Workshop, validation, signalement, peinture et motifs. Accès anticipé possible ici.

**Jalon 5 — Phase créature**, avec transition jouée depuis la cellule (pluricellulaire, puis sortie de l'eau). Elle demande trois preuves préalables : marche de corps de 2 à 8 pattes sur terrain irrégulier, planète avec descente continue de l'orbite au sol (godot_voxel comparé au cube-sphère), rendu de la peau. **Porte de décision :** si les corps extrêmes bougent mal, on restreint l'éditeur avant d'investir dans le rendu.

**Jalon 6 — Tribu, puis civilisation**, volontairement resserrées.

**Jalon 7 — Espace** : un système, puis une petite galaxie peuplée par les créations partagées.

## 8. Façon de travailler

- **La façon de travailler a changé le 1/01/2027 (décision 349) : c'est la charte `docs/studio/README.md` et `CLAUDE.md` qui font foi, pas les trois lignes ci-dessous.** Aucune PR.
- Une spec par tâche (`/spec`), un ADR par décision durable (`/adr`), une branche et une PR par tâche.
- Délégation : `sim-dev`, `procgen-dev`, `net-dev`, `render-dev`, `godot-dev`, `architecte`, `test-runner`, `reviewer`. Deux agents en parallèle par défaut, davantage seulement pour des tâches sans fichier commun.
- Une tâche est finie quand `/verify` rend PASS, que la preuve adaptée existe (capture, test réseau, mesure) et que le `reviewer` l'a relue contre sa spec.
- Rapporte à Tom en français, court, le résultat d'abord. Dis ce qui est mesuré et ce qui est supposé. Demande avant toute décision irréversible.
- Les chiffres de ce document (fréquences, budgets, tailles) sont des points de départ non mesurés : remplace-les par des mesures dès que possible et note-les dans `docs/perf/`.

## 9. Commence ici

Lis `CLAUDE.md`, puis exécute le jalon 0 dans l'ordre. Rédige d'abord `docs/gdd/vision.md` (une page : ce qu'est PROPAGULE, pour qui, ce qui le distingue) et fais-la valider par Tom avant d'écrire du code de jeu.

---

## Annexe — Repos à réutiliser

État relevé le 22/12/2026 sur README et métadonnées ; aucun code n'a été audité. Vérifie licence et version au moment de l'emprunt.

| Besoin | Repo | Licence | Note |
|---|---|---|---|
| Pont Rust | github.com/godot-rust/gdext | MPL-2.0 | 0.5.6 ; API 4.8 vue sur la branche principale seulement |
| ECS | crates.io/crates/bevy_ecs | MIT/Apache | 0.20.1, utilisé seul |
| Steam | github.com/Noxime/steamworks-rs | MIT/Apache | 0.13.1 |
| Évolution, composés, maillage d'organismes | github.com/Revolutionary-Games/Thrive | GPL v3 | C#, Godot 4.8 ; assets : licence à lire |
| Idées d'évolution | github.com/chrxh/alien · github.com/davidrmiller/biosim4 | BSD-3 · MIT | |
| Maillage | github.com/bonsairobo/fast-surface-nets-rs | MIT/Apache | petit, stable |
| Surfaces implicites | github.com/mkeeter/fidget | MPL-2.0 | |
| LOD | github.com/zeux/meshoptimizer | MIT | |
| UV | github.com/jpcy/xatlas | MIT | peu actif, solide |
| Booléens | github.com/elalish/manifold | Apache-2.0 | |
| Planète orbite-sol | github.com/cuberact/godot-cuberact-planet-chunked-lod | MIT | Godot 4.6, démo mono-caméra, 2 commits |
| Érosion du relief | shadertoy.com/view/wXcfWn (blog.runevision.com/2026/03/) | MPL-2.0 | sans hydrologie ; ne pas partir des portages tiers |
| Nuages sphériques | github.com/BinarySemaphore/clouds_little_planets | MIT | Godot 4.6+, CompositorEffect (expérimental) |
| Rivage | reboot16.itch.io/godot-rsw | MIT, assets CC0 | Godot 4.7+, zone locale seulement |
| Peau et yeux | github.com/matmadness/HumanShaders | MIT / CC BY 4.0 | non maintenu ; exclure le scan de tête |
| Créatures procédurales | github.com/majidmanzarpour/threejs-procedural-animals | MIT | three.js, à porter |
| Ragdoll | github.com/debugalot/drop-in-ragdoll | MIT | humanoïdes ; reprendre l'ajustement des collisions |
| GI locale (plus tard) | github.com/dequevedo/radiance-cascades-lab | MIT | un seul volume, pics au déplacement |
| Terrain planétaire | github.com/Zylann/godot_voxel | MIT | 1.7 sur Godot 4.7 ; 4.8 non confirmé |
| Référence planètes | github.com/Zylann/solar_system_demo | MIT (assets à vérifier) | origine flottante, sauvegarde par planète |
| Atmosphère | github.com/Zylann/godot_atmosphere_shader | MIT | nuages chers et expérimentaux |
| Nuages | github.com/Bonkahe/SunshineClouds2 · github.com/clayjohn/godot-volumetric-cloud-demo-v2 | MIT | usage planétaire non vérifié |
| Océan | github.com/2Retr0/GodotOceanWaves · github.com/tessarakkt/godot4-oceanfft | MIT | plan ; sphère à faire |
| Herbe | github.com/2Retr0/GodotGrass | MIT | référence technique |
| Terrain plan, ciel | github.com/TokisanGames/Terrain3D · github.com/TokisanGames/Sky3D | MIT | scènes planes seulement |
| Placement | github.com/HungryProton/scatter | MIT | zones faites main |
| Matériaux procéduraux | github.com/RodZill4/material-maker | MIT | |
| Fourrure | github.com/Arnklit/ShellFurGodot · github.com/QueenOfSquiggles/squiggles-fur | MIT | inactifs, à porter |
| Marche multipattes | github.com/MeroVinggen/Godot-Spider-Procedural-Animation | aucune licence | lecture seule, ne pas copier |
| Réplication | github.com/foxssake/netfox · github.com/cBournhonesque/lightyear | MIT · MIT/Apache | références de prédiction et d'interpolation |
| Connexion hors Steam | github.com/foxssake/noray | à vérifier | |
| Tests Godot | github.com/godot-gdunit-labs/gdUnit4 | MIT | 6.2.x : Godot 4.5 à 4.7.1 ; 4.8 en développement |
| Lint GDScript | github.com/Scony/godot-gdscript-toolkit | MIT | |
| CI | github.com/abarichello/godot-ci ou github.com/chickensoft-games/setup-godot | MIT | n'en garder qu'un |
| Boucle de vérification pour agents | github.com/hibi/godot-claude-kit | MIT | très jeune : lire les scripts, s'en inspirer |
| Skills Godot | github.com/EL4CTEO/godot-skills | MIT | à évaluer |

**Écartés** : MCP `Coding-Solo/godot-mcp` (avis de sécurité, peu maintenu), `ee0pdt/Godot-MCP` et `bradypp/godot-mcp` (à l'abandon), `godot-bevy` (s'arrête à Godot 4.6), AI4Animation (non commercial), Nakama (inutile tant que le jeu reste sur Steam), `godot-terra` et le portage Godot du filtre d'érosion (sans licence : lecture seule), l'addon Octahedral Impostor LOD (licence propriétaire : réécrire un équivalent), l'addon DLSS/Reflex (binaires propriétaires). Si un MCP devient nécessaire, le candidat est `satelliteoflove/godot-mcp`, avec l'accord de Tom et une version figée.
