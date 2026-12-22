# Chargement du paysage par étapes

Page lue le 22/12/2026 vers 14 h (commit `a60e3ae`).

## Ce que fait le système

Construire la rive prend plusieurs secondes. Le paysage peut le faire en dix étapes, confiées à un chargeur qui affiche une barre et un libellé. Entre les étapes, une image est dessinée : l'écran ne reste plus figé d'un bloc. Lancée seule, la scène se construit comme avant, d'un bloc.

Le rideau affiché pendant ce temps est décrit dans [systemes/rideau-de-chargement.md](../systemes/rideau-de-chargement.md).

## Fichiers (`godot/`)

| Fichier | Rôle |
|---|---|
| `landscape/landscape_proof.gd` | `STAGES`, `deferred_build`, `build_steps(loader)` |
| `landscape/ground.gd` | `build(..., pause)` rend la main trois fois |
| `shore/landscape_stage.gd` | paysage de la rive ; `is_built()` |
| `bake/loader.gd` | `BakeLoader`, `BakeStep` (direction technique) |
| `landscape/tools/load_steps_test.gd` et `.tscn` | essai |

## S'en servir

```gdscript
land.deferred_build = true   # AVANT add_child
add_child(land)
land.build_steps(loader)     # ajoute les dix étapes
await loader.run()
```

`is_built()` devient vrai à la dernière étape. Sans calcul sur la carte graphique (`--headless`), le paysage ne finit jamais de se construire et le log le dit.

Dans le jeu : au moment de la lecture, `shore/shore_stage.gd` appelait `build_steps` dans la **copie de travail seulement** (direction jeu, non commité). La version commitée construit encore d'un bloc et attend `is_built()`.

## Les dix étapes

Le poids est une estimation en dixièmes de seconde ; le chargeur le remplace par la durée relevée au passage précédent (`user://cache/timings*.json`).

| # | Identifiant | Libellé affiché | Poids | Contenu |
|---|---|---|---:|---|
| 1 | `shore.matter` | Les matières | 4 | arguments, lieu, textures |
| 2 | `shore.ground` | Le relief | 11 | terrain et érosion |
| 3 | `shore.rocks` | Les roches et les ruines | 19 | roches, ruines, lierre |
| 4 | `shore.clouds` | Le ciel | 1 | nuages |
| 5 | `shore.trees` | L'herbe et les arbres | 18 | couvert végétal |
| 6 | `shore.water` | La lumière et l'eau | 2 | doublure, lumière, eau |
| 7 | `shore.place` | Le lieu | 9 | signes du lieu |
| 8 | `shore.river` | La rivière | 3 | courant, rochers de rivière |
| 9 | `shore.undergrowth` | Le sous-bois | 4 | plantes, comestibles |
| 10 | `shore.weather` | Le temps qu'il fait | 4 | météo, qualité, pose de la créature |

## Essayer

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://landscape/tools/load_steps_test.tscn -- --stay
```

Il affiche une ligne `STEPS:` par étape (durée, image la plus longue), puis le total, les échecs et « construit ».

| Argument | Effet |
|---|---|
| `--stay` | ne quitte pas à la fin |
| `--shots=<dossier>` | captures du paysage après construction |
| `--like-before` | netteté 0,67, pour comparer aux captures d'avant |
| `--override` | pose des réglages en mémoire et vérifie qu'ils sont appliqués |

## Durées relevées

**Relevées sur une machine chargée : à lire comme des ordres de grandeur, pas comme une mesure.** Journaux : `out/essaim/dir-monde/chargement/tmp/`.

- Image la plus longue : 1,4 à 1,7 s, à l'étape des roches.
- Autres étapes : image la plus longue sous 0,85 s.
- Paysage prêt en 5 à 7 s environ.
- Diagnostic d'avant le découpage (jeu complet, autre méthode, non comparable ligne à ligne) : 11 s, dont des gels de 4,7 s, 2,7 s et 2,4 s ([optimisation/chargement-rive.md](../optimisation/chargement-rive.md)).

Images avant/après jugées identiques par la direction : `out/essaim/dir-monde/chargement/planche-avant-apres.png`.

## Ce qui reste à couper

- L'étape des roches est d'un seul tenant (`remains.build` n'a pas encore de paramètre `pause`).
- Niveaux de détail des roches à calculer en fils.
- Caches disque par lieu : terrain, écoulement de la rivière, hauteur de pluie, imposteurs.
- La compilation des shaders au premier dessin n'a pas été mesurée par le diagnostic.

## Non vérifié

Vérification : `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût. Cas froid (caches vides) non mesuré.
