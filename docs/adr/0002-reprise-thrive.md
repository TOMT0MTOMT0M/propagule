# 0002 — Reprise du code de Thrive

**Statut :** proposé (22/12/2026). À valider par Tom.

## Contexte

Le master prompt (section 4) demande de copier d'abord et désigne Thrive comme la plus grosse source. Cet ADR dit ce qu'on en reprend, après lecture du code.

- Dépôt : https://github.com/Revolutionary-Games/Thrive, commit `66e906ceca2b01233f981954eaccd90972b5fbfb` (18/12/2026), cloné dans `_refs/Thrive` (ignoré par git).
- Cible de Thrive : Godot 4.8.0 et C# (`Thrive.csproj`, `project.godot`). La nôtre : Godot 4.7.2 et Rust (ADR 0001).
- Méthode : lecture partielle, sans rien exécuter ni compiler. Les tailles sont des nombres de lignes de fichiers, commentaires compris. « Lu » veut dire que j'ai ouvert le code utile ; « survolé », que je n'ai vu que la structure, les signatures ou les dépendances. Les sous-modules (dont `RevolutionaryGamesCommon` et l'ECS Arch) n'ont pas été clonés.

### Licences, telles qu'écrites dans le dépôt

| Objet | Licence | Source |
|---|---|---|
| Code | GPL v3 « or (at your option) any later version », Copyright 2013-2026 Revolutionary Games | `LICENSE.txt`, `gpl.txt` |
| Assets (`assets/` : modèles, textures, sons, musique) | CC BY-SA 3.0 Unported, sauf exceptions | `assets/LICENSE.txt`, `assets/README.txt` |
| Polices | OFL (Jura, Lato, Noto), Apache 2.0 (Roboto Mono) ; `thrive.ttf` suit la licence des assets | `assets/README.txt` |
| Icônes de touches Xelu | CC0 | `assets/README.txt` |
| Icônes de réseaux sociaux | propres à chaque entreprise | `assets/README.txt` |
| xatlas embarqué (`src/extension/atlas/xatlas.*`) | MIT (avec du code BSD et MIT cité dans l'en-tête) | en-têtes des fichiers |
| `RevolutionaryGamesCommon` | MIT | métadonnées GitHub, code non lu |
| Version Steam de Thrive | licence particulière, pas la GPL | `doc/steam_license_readme.txt`, `Scripts/PackageTool.cs` (voir ADR 0003) |

**Exception de licence.** Il n'y en a qu'une, et elle concerne les mods :

> As a special exception, the copyright holders of Thrive give you permission to link the Thrive libraries with independent modules meant to be loaded dynamically into a running Thrive process to modify or extend the program (create game modifications, also known as mods) regardless of the license terms of these independent modules, and to copy and distribute these independent modules under terms of your choice, provided that you also meet, for each linked independent module, the terms and conditions of the license of that module. An independent module is a module which is not derived from or based on Thrive source code, except if only interface method signatures are copied for the purpose of creating new implementations of those interfaces.
>
> If you modify Thrive, you may extend this exception to your version of Thrive, but you are not obliged to do so. If you do not wish to do so, delete this exception statement from your version.

Elle ne cite pas Steamworks et ne nous aide pas pour Steam : ADR 0003.

**Assets : on n'en reprend aucun.** Trois raisons :
1. L'identité du jeu doit rester originale.
2. CC BY-SA 3.0 impose le partage à l'identique et interdit les mesures techniques qui restreignent les droits. Seule la version 4.0 a été déclarée compatible avec la GPL v3 par Creative Commons (connaissance générale, non revérifiée ici).
3. Le wiki de Thrive reconnaît que, par le passé, il n'était pas clair que les artistes aient accepté cette licence (https://wiki.revolutionarygamesstudio.com/wiki/CLA). La provenance des anciens assets n'est donc pas sûre.

Piège : des shaders réutilisables dépendent d'assets qui ne le sont pas. Le bruit 3D des nuages, `assets/textures/sky/cloud_base_128.res`, est à régénérer.

## Options

- **Forker Thrive** : on hériterait du C#, de Godot 4.8, d'une simulation mêlée au client et de l'identité du jeu. Contraire aux invariants. Écarté.
- **Ne rien reprendre** : aucune contrainte pour Steam, mais on réécrit des mois de travail déjà réglé. Écarté pour le développement ; reste le plan de repli si l'ADR 0003 bloque.
- **Reprendre système par système**, en portant les règles en Rust. Retenu.

## Décision

Effort de portage : **petit** = un module isolé, une spec ; **moyen** = plusieurs modules ou une adaptation de conception ; **gros** = plusieurs specs. Ce sont des estimations.

| Système | Fichiers et taille | Couplage constaté | Verdict | Raison |
|---|---|---|---|---|
| **Évolution : cœur** (arbre de niches, insertion, population) | `src/auto-evo/Miche.cs` (407), `steps/GenerateMiche.cs` (257), `steps/ModifyExistingSpecies.cs` (802), `simulation/MichePopulation.cs` (461), `steps/MigrateSpecies.cs` (157), `doc/auto_evo.md`. Dossier entier : 16 321. Lu, sauf la migration. | Presque pas de Godot (surtout des logs), pas d'ECS. Mais il refuse toute espèce autre que microbe ou multicellulaire simple. | **Porter en Rust** — moyen | L'algorithme est générique : un arbre de pressions, chaque feuille garde l'espèce la mieux notée, l'énergie de la niche est partagée au prorata des scores, population = énergie / coût individuel. |
| **Évolution : pressions, mutations, cache** | `selection_pressure/`, `mutation_strategy/`, `mutations/`, `simulation/SimulationCache.cs` (2 520). Une partie lue, le reste survolé. | Séparable de Godot, mais écrit pour des organites et des composés précis. | **S'inspirer seulement** | Nos pressions doivent lire notre génome et notre morphologie. On garde l'interface : `score`, `énergie`, `poids`, liste de mutations. |
| **Arbre phylogénétique** | `EvolutionaryTree.cs` (591), `records/`. Survolé. | Contrôle d'interface Godot. | **S'inspirer seulement** | L'interface doit être originale. |
| **Métabolisme** | `src/microbe_stage/systems/ProcessSystem.cs` (1 616), `CompoundBag.cs` (453), `BioProcess.cs` (117), `SelfSupplySolver.cs` (776). `RunProcess` lu, le reste survolé. | ECS limité à l'entrée du système ; les calculs sont des fonctions statiques. `SelfSupplySolver` ne dépend ni de Godot ni de l'ECS. | **Porter en Rust** — moyen | Le moteur « entrées → sorties, borné par le milieu et le stockage » sert à toutes les phases. Les recettes et les noms seront les nôtres. |
| **Nuages de composés** (diffusion, advection) | `CompoundCloudPlane.cs` (1 381), `CompoundCloudSystem.cs` (498). Diffusion lue, le reste survolé. | Fort : c'est un `MeshInstance3D`, calculé sur le processeur (AVX2) autour d'un seul joueur. | **S'inspirer seulement**, au jalon 5 | Schéma numérique simple, mais à 12 joueurs le serveur doit gérer plusieurs zones. |
| **Champ de la peau** (surface de convolution) | `src/macroscopic_stage/Scalis.cs` (303). Lu. | Seulement `Vector3` et `Color`. | **Porter en Rust** — petit | Un champ par os à rayon variable. La contribution de chaque os pourrait donner les poids de skinning (hypothèse ; Thrive ne le fait pas). À comparer aux capsules à union lisse. |
| **Extraction du maillage** | `src/macroscopic_stage/DualContourer.cs` (778). Lu en grande partie. | `ArrayMesh` en sortie, `TaskExecutor` pour le parallélisme : facile à couper. | **Porter en partie** — petit | Malgré son nom, pas de résolution QEF : un sommet par cellule, projeté deux fois sur la surface par le gradient, puis une subdivision. C'est proche des surface nets déjà prévus. On reprend la projection et les normales tirées du champ. |
| **Dépliage UV** | `src/extension/atlas/atlas_unwrap.cpp`, `xatlas.cpp` (10 044), `xatlas.h` | C++ godot-cpp pour l'emballage ; xatlas est autonome. | **Prendre xatlas (MIT) à la source**, pas chez Thrive — petit | Une bibliothèque MIT n'apporte aucune contrainte GPL. La crate `xatlas-rs-v2` (0.1.4) existe ; licence et qualité à vérifier. |
| **Texture de peau sur GPU** | `shaders/CreatureTexturizer.gdshader` (79), `TexturePaddingJumpFill.gdshader` (22), `TexturizationHelpers.cs` (42), `CreatureTexturePhotographable.cs` (71). Lu. | Shaders séparables. L'orchestration passe par `PhotoStudio.cs` (632), à ne pas reprendre. | **Reprendre tel quel** (2 shaders), réécrire l'orchestration — petit | Le maillage est aplati selon ses UV puis « photographié » : motif triplanaire, jusqu'à 500 projections, puis élargissement des bords d'îlots. À étendre au PBR : Thrive ne produit que l'albédo. |
| **Ciel et nuages volumétriques** | `shaders/sky/` (747), `src/macroscopic_stage/sky/` (2 024), `src/engine/ShaderBuilder.cs` (93), `src/general/utils/RenderingUtils.cs` (104). Shaders principaux lus, C# survolé. | Shaders séparables. L'effet est un `CompositorEffect` en C#, à réécrire. | **Reprendre tel quel** (shaders), réécrire l'hôte — moyen | Déjà sphérique : centre de planète, rayon, coquille de nuages, ombre de la planète, transmittance précalculée, rendu en résolution réduite. Manques notés par leurs auteurs : diffusion de Mie, table du ciel. |
| **Membrane microbienne** | `shaders/Membrane.gdshader` (110, lu), `MembraneWaterRipple.gdshader` (388, début lu), `MembraneShapeGenerator.cs` (711, survolé) | Shaders séparables ; générateur lié à `ArrayMesh`. | Shaders : **reprendre comme base**. Générateur : **s'inspirer seulement**. Jalon 5 | Ondulation et bord translucide utiles. L'aspect doit s'éloigner de celui de Thrive, et le contour doit venir de notre génome. |
| **Fond et composés à l'écran** | `MicrobeBackground.gdshader` (102), `CompoundCloudPlane.gdshader` (118). Lu. | Séparables. | Fond : **laisser**. Lissage B-spline du second : **reprendre**. Jalon 5 | Le fond est un empilement d'images 2D, loin du rendu réaliste visé. |
| **Eau (océan)** | aucun shader d'océan parmi les fichiers de `shaders/` | — | **Rien à reprendre** | Rester sur les dépôts FFT de l'annexe. |
| **Carte du monde** | `PatchMapGenerator.cs` (1 145), `PatchMap.cs` (563), `Patch.cs` (908), `BiomeConditions.cs` (557). Survolé, début du générateur lu. | Peu de Godot, pas d'ECS. | **Laisser** (générateur) ; **s'inspirer** (conditions par région) | C'est un graphe 2D de 4 à 11 régions, pas une planète. Le nôtre a 200 à 2 000 régions sur une sphère. |
| **Climat et cycles** | `src/general/world_effects/` et `patch_events/`, `DayNightCycle.cs` (203), `EnvironmentalTolerances.cs` (191). `CompoundDiffusionEffect.cs` (231) lu en partie. | Très faible. | **Porter en Rust** la diffusion entre régions — petit ; le reste **s'inspirer** | Bons modèles d'effets à l'échelle d'une génération (gaz, volcanisme, glaciation, impacts). À réécrire en virgule fixe. |
| **IA des microbes** | `systems/MicrobeAISystem.cs` (1 921). Survolé. | Fort : ECS Arch partout. | **S'inspirer seulement**, au jalon 5 | Trop lié à leurs composants. |
| **IA des créatures** | `src/macroscopic_stage/CreatureAI.cs` (13) | — | **Laisser** | La classe est vide. |
| **Annuler / rétablir** | `src/general/ActionHistory.cs` (128), `ReversibleAction.cs` (70), `CombinableActionData.cs` (72). Survolé. | Faible. | **S'inspirer seulement** | Court et classique : plus rapide à écrire pour notre recette. |
| **Sauvegarde** | `src/saving/`, `doc/saving_system.md`. Doc lue, code survolé. | Fort : archives d'objets C#, bibliothèque dans un sous-module. | **Laisser** | Notre format est une recette binaire versionnée et validée. Une idée à garder : un numéro de version par type. |
| **Cache disque** | `src/engine/caching/DiskCache.cs` (1 207). Survolé. | Moyen. | **S'inspirer seulement** | Même principe que notre cache par empreinte. |
| **Paramètres JSON** | `simulation_parameters/` ; par exemple `biomes.json` (194 Ko), `organelles.json` (41 Ko), `bio_processes.json` (29 processus), `compounds.json` (15 entrées). Aperçu lu. | Aucun, mais mêlés à des chemins d'assets, des clés de texte et des noms propres au jeu. | **S'inspirer seulement** | Ce sont les organites et les réglages de Thrive : son identité. La forme (processus = entrées, sorties, débit) se reprend. |
| **Noms, textes, wiki, musique, succès** | `species_names.json`, `wiki.json`, `music_tracks.json`, `locale/` | — | **Laisser** | Identité de Thrive. |
| **Physique native** | `src/native/physics/` (Jolt en C++). Survolé. | Fort. | **Laisser** | Godot fournit déjà Jolt. |
| **Phases tribu à espace** | `awakening_stage` (5 181), `society_stage` (1 756), `industrial_stage` (2 224), `space_stage` (2 536), `ascension_stage` (689). Tailles seulement. | Non examiné. | **Laisser** | Volume faible ; à relire aux jalons 6 et 7. |

### Les 5 reprises les plus rentables

Classées par gain rapporté à l'effort, et par proximité du jalon.

1. **Texture de peau sur GPU** : deux shaders courts, utiles dès le jalon 1.
2. **Cœur de l'évolution par niches** : le plus gros travail de conception évité, pour le jalon 2.
3. **Ciel et nuages sphériques** : jalon 3. À comparer à `clouds_little_planets` avant de choisir.
4. **Champ de convolution et projection des sommets** : petit portage, testable dans la première preuve du jalon 0.
5. **Moteur de métabolisme et diffusion entre régions** : jalons 1, 2 et 5.

xatlas n'est pas compté : il ne vient pas de Thrive.

### Ce que Thrive n'a pas

- **Multijoueur** : aucune occurrence de `multiplayer`, `MultiplayerPeer`, `ENetMulti` ni `[Rpc` dans le C# de `src/`. Tout est à écrire.
- **Locomotion de corps arbitraires** : aucune occurrence de `Skeleton` dans `src/macroscopic_stage`. Il n'y a que deux modes de déplacement (nage, marche). Squelette, poids, allures et appuis sont à écrire.
- **Rendu réaliste des créatures** : matériau standard avec couleur et albédo ; ni diffusion sous-cutanée, ni fourrure, ni relief, ni LOD dans le code lu.
- **Planète** : ni relief ni planète sphérique jouable trouvés ; la phase macroscopique charge une texture de sol. Océan, végétation et descente depuis l'orbite sont à écrire ou à prendre ailleurs.
- **Évolution des créatures complexes** : l'évolution automatique ne traite que les deux premiers types d'espèce. L'adaptation à nos corps est à notre charge.

## Conséquences

- **Un portage reste une œuvre dérivée.** Le Rust écrit d'après le C# de Thrive est sous GPL v3 et son droit d'auteur n'est pas seulement le nôtre. C'est ce qui rend l'ADR 0003 nécessaire.
- **Emprunts isolés.** Chaque emprunt vit dans son propre module, avec un en-tête : projet, copyright, licence, commit, fichiers sources, mention « modifié » et date. Les fichiers de Thrive que j'ai ouverts n'ont pas d'en-tête : c'est à nous de l'ajouter. Une ligne dans `THIRD_PARTY.md` à chaque fois. On doit pouvoir retirer tout ce qui vient de Thrive.
- **Déterminisme à refaire.** L'évolution de Thrive calcule en flottants, avec `Dictionary` et `HashSet`, et son code précise que la graine ne rend pas tout le résultat déterministe (`AutoEvoRun.cs`). Le portage passe en virgule fixe, avec des collections ordonnées et une règle d'égalité explicite.
- **Motifs identiques chez tous les joueurs.** `CreatureTexturePhotographable.cs` tire ses projections sans graine. Chez nous, la graine vient de la recette.
- **Godot 4.7.2.** `DrawableTexture2D`, `blit_rect` et `CompositorEffect` existent dans l'API 4.7.2 installée, et le type `texture_blit` est présent dans le binaire. La compilation des shaders n'a pas été testée. Un `CompositorEffect` écrit avec gdext s'exécute sur le fil de rendu : à prouver avant de s'engager.
- **Budgets.** La boucle de 500 projections par pixel en 2048² et les nuages (64 pas, 6 pas de lumière par défaut) sont à mesurer.
- Le verdict « s'inspirer seulement » veut dire : lire, fermer, écrire notre version d'après la spec. Un fichier qui suit de près l'original se déclare comme portage.

## Révision

Rouvrir si l'ADR 0003 conclut qu'on ne peut pas publier de code dérivé de Thrive sur Steam, si le passage à Godot 4.8 change l'équilibre, ou avant les jalons 5, 6 et 7 pour relire la version de Thrive du moment.
