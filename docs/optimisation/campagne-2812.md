# Campagne d'optimisation du 28/12 : la phase créature

Ordre de Tom (décisions 285 et 286) : seulement de l'optimisation sur ce qui existe déjà, d'après son document `recherche-tom-2812.md` ; mesures permises, une à la fois. L'image ne perd jamais en qualité. Le déterminisme ne bouge pas.

## Qui travaille, et avec quoi

Le forfait est à sa limite jusqu'au 31/12 : les cinq directions ne repartent pas. La campagne tourne avec des ouvriers du terminal (`claude -p`, Opus 5.6), payés par les crédits de la console de Tom, lancés par le producteur, un par lot, chacun dans sa copie de travail pour les lots de code. Plafond de dépense par ouvrier ; total annoncé à Tom à chaque point.

## Ce que le projet a déjà (relevé du 28/12)

| Point du document | État dans le dépôt |
|---|---|
| godot-rust 0.5.5 ou plus | 0.5.6, figée ; fonction `api-4-7` alors que le moteur est en 4.8 |
| Profils de compilation | Aucun `[profile.release]` ; `opt-level = 3` en debug pour `creature_mesh` et `creature_core` seulement |
| Extraction « surface nets » | Déjà là (`fast-surface-nets` 0.2.1) |
| `meshopt`, `rayon` | Absents |
| `multimesh_set_buffer` | Jamais appelé ; `MultiMesh` dans 43 scripts, 2 fichiers Rust |
| `Skeleton3D` | 16 scripts, 1 fichier Rust |
| IK native de Godot | Pas utilisée : la pose vient de Rust |
| Lancers de rayon | 12 scripts, 2 fichiers Rust |
| Ombres de contact | Déjà activées |

## Lots, dans l'ordre

| # | Lot | Fichiers | Ce qu'on cherche | Preuve |
|---|---|---|---|---|
| 0 | Mesure de référence | `scripts/perf-bench.sh`, `docs/studio/perf.md` | Le coût d'aujourd'hui, par passe, dans une scène à troupeaux et dans le vrai jeu | Une ligne `PERF: CLEAN` |
| 1 | Profils de compilation | `Cargo.toml`, scripts de pose de la DLL | `lto = "thin"`, `codegen-units = 1` en release, dépendances en `opt-level = 3` en debug ; vérifier quelle DLL le jeu charge | Tests Rust, temps d'un calcul de maillage avant et après |
| 2 | Pont et foules | `crates/godot_bridge` (faune, troupeaux), scripts des troupeaux | Plus un appel par créature et par image : un tampon par troupeau ; `MultiMesh` par espèce, par niveau de détail et par cellule | Banc des troupeaux |
| 3 | Animation selon la distance | pose Rust, scripts de pose et de pattes | Pose complète de près, allégée à mi-distance, cuite en texture d'os au loin ; rayon seulement quand un pied se lève | Image identique de près, banc |
| 4 | Maillage | `crates/creature_mesh` | Une espèce = un maillage partagé sous l'empreinte du génome ; niveaux de détail ; poids lissés sur le torse ; position de repos par sommet ; calcul en fil de fond | Tests, temps de création d'une espèce |
| 5 | IA et écosystème | `crates/core_sim`, `crates/eco_sim` | Trois niveaux de détail de simulation, budget en millisecondes, grille spatiale, promotion par graine | Tests de déterminisme inchangés, temps du pas |
| 6 | Réglages de Godot 4.8 | `godot/project.godot`, matières | Occlusion à plusieurs rebonds, streaming des mipmaps, couverture alpha, requêtes sans allocation | Paire d'images avant et après, jugée |

Déroulé : analyse en lecture seule (une note par lot, dans `out/essaim/producteur/perf-2812/`), répartition, corrections par lots à fichiers disjoints, `clippy` avant tout commit Rust, une ronde par paquet, mesure à la fin de chaque paquet.

## Ce qui demande un oui de Tom avant d'être fait

- Passer la fonction du pont de `api-4-7` à `api-4-8`, ou monter une crate : versions figées (ADR 0001).
- Installer l'extension `gdmob` ou un plugin de textures d'animation : on en reprend l'idée, pas le code, tant que la licence n'est pas vérifiée (`/emprunt`) et que Tom n'a pas dit oui.
- Ajouter `rayon` ou `meshopt` : le document de Tom vaut accord de principe ; version figée, ligne dans `THIRD_PARTY.md`, et pour `rayon` un test qui prouve le même résultat avec un fil ou plusieurs.

## Ce qu'on ne reprend pas

- L'aperçu « blend-shell » de l'éditeur : rendu de dessin animé, contraire au photoréalisme tant qu'un essai ne prouve pas l'inverse.
- Les nœuds d'IK natifs à la place de la pose en Rust : les règles vivent en Rust ; on mesure d'abord la nôtre.
- Aucun code, nom ni contenu d'un autre jeu : seulement des techniques.
