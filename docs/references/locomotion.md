# Locomotion procédurale des créatures

Recherche du 22/12/2026. Preuve jouable : `godot/scenes/locomotion_proof.tscn`, code dans `godot/locomotion/`.

## Ce qui existe

| Projet | Licence | Ce qu'il apporte | Verdict |
|---|---|---|---|
| [Godot 4.6+, cinématique inverse](https://godotengine.org/article/inverse-kinematics-returns-to-godot-4-6/) : `TwoBoneIK3D`, `SplineIK3D`, `FABRIK3D`, `CCDIK3D`, `JacobianIK3D`, `SpringBoneSimulator3D`, `LookAtModifier3D` (classes vérifiées dans notre 4.7.2) | MIT (moteur) | Remplace `SkeletonIK3D`. Deux os et spline toujours déterministes | Repli possible ; ne choisit ni l'allure ni les appuis |
| [LoColemotion](https://github.com/Slagathore/LoColemotion) (octobre 2026 ; cœur Rust, Godot/Jolt, Rapier, MuJoCo) | AGPL-3.0 ou commerciale | Créature entièrement physique : marche, virage, chute, relevé | **Pas de reprise de code.** À suivre |
| [Active Ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll) | MIT | Coups, chute, relevé, pour humanoïdes | À étudier pour chocs et mort |
| [procedural-animation-godot](https://github.com/TheBogdichHD/procedural-animation-godot) | MIT (modèles 3D exclus : CC BY et CC BY-NC-ND) | Quadrupède, rayon par patte | Moins général que notre preuve |
| [Procedural-Animation](https://github.com/BobMervell/Procedural-Animation) | MIT | Pattes à trois segments, second ordre | Expérimental, sans mainteneur |
| [Araignée sous Godot 4.5](https://80.lv/articles/ik-driven-procedural-spider-locomotion-in-godot-4-5) | code non trouvé | Pas déclenché par distance, corps à la moyenne des pieds | Idée connue |
| [LimboAI](https://github.com/limbonaut/limboai) | MIT | Arbres de comportement | Décisions seulement, et elles vivent en Rust chez nous |
| [Hecker et al., SIGGRAPH 2008](https://doi.org/10.1145/1360612.1360626) | article | Animer des corps créés par le joueur, inconnus d'avance | Principe : tout déduire de la morphologie |

Aucun code repris : rien à ajouter dans `THIRD_PARTY.md`.

## Ce que dit la biologie, et ce qu'on en fait

- **Nombre de Froude** `v² / (g·h)` : à valeur égale, des animaux de tailles différentes bougent de façon semblable. Repères : marche vers course ≈ 0,5 chez le bipède ; trot vers 1 ; galop vers 2 à 3 ([synthèse](https://en.wikipedia.org/wiki/Froude_number)).
- **Facteur d'appui** (part du cycle au sol) : au-dessus de 0,5 on marche, en dessous on court ([Alexander, JEB](https://cob.silverchair.com/jeb/article-pdf/115/1/263/2432986/jexbio_115_1_263.pdf)).
- **Arthropodes** : un continuum et non des allures séparées. Avec la vitesse, le retard entre pattes d'un même flanc augmente et le facteur d'appui baisse ; flancs en opposition ; valable quel que soit le nombre de pattes ([revue](https://arxiv.org/pdf/2104.01203)).
- **Notre loi unique** (choix maison inspiré de ce qui précède) : retard de `1/(2n)` à `1/2` pour `n` paires. Elle donne marche et course (1), pas, trot, galop (2), vague puis tripode (3 et plus).
- La longueur de foulée `2,3·h·Fr^0,3`, attribuée à Alexander, est citée de mémoire et n'a **pas été vérifiée** à la source. Les courbes de facteur d'appui sont réglées à l'œil.

## Architecture recommandée

**Simulation Rust (autoritaire, transportée)** : position, vitesse, cap, vitesse de rotation, état de saut (sol, armement, vol), hauteur ; plus tard, compétence en cours et cible du regard. Ses limites (vitesse, détente, braquage) viennent de la morphologie. `motor.gd` tient sa place dans la preuve.

**Affichage Godot (local, jamais synchronisé)**, dans l'ordre à chaque image :
1. `gait.gd` : phase et facteur d'appui de chaque patte, selon la vitesse et le nombre de paires.
2. Pieds : point d'arrivée prédit, lancer de rayon, appui fixe dans le monde jusqu'au lever.
3. Corps : un ressort vertical par ceinture ; tangage et roulis lus sur les pieds ; inclinaison en virage.
4. Colonne : bassin et épaules tournent avec leurs pattes, le dos interpole et ondule, il se ferme et s'ouvre au galop.
5. Pattes : cinématique inverse à deux os, puis métapode et doigts.
6. Queue à ressorts, cou en FABRIK, tête stabilisée dont le regard tient puis saute.
7. `joint_drive.gd` : pose voulue vers pose affichée. **C'est ici que se branchera le modèle musculaire** : il recevra cible et charge de chaque os, et rendra la pose que les muscles atteignent vraiment. Il sort déjà un tonus par os, qui gonfle le muscle sous la peau.

**Pourquoi pas tout en physique** : un corps dessiné par le joueur tomberait souvent et coûterait cher à douze. La physique sert aux moments où l'on perd le contrôle (choc, chute, mort), puis on revient à la pose calculée.

**Suite** : brancher `creature_mesh` (mêmes conventions : Y le long de l'os, parent avant enfant) ; porter `rig.gd` en Rust dans `godot_bridge` si la mesure le demande ; au loin, une mise à jour sur deux puis sur quatre, sans lancer de rayon ; nage et vol réutilisent colonne, queue et `joint_drive`, avec une autre source d'appui.
