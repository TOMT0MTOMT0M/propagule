# Neige de la rive

> **À compléter par le lot « moteur de traces ».** Cette page décrit l'état **commité** (`2ab8392`), lu le 22/12/2026 vers 14 h. Au même moment, un autre agent refondait les traces (`snow/snow_map.gd`, `snow/snow.gd`, `landscape/trail.gd`, nouveau `landscape/traces.gd`, non commité) : dans la copie de travail, `snow_map.gd` est déjà supprimé. Tout ce qui touche à la carte des traces va changer.

## Ce que fait le système

La neige a une épaisseur, jusqu'à 50 cm, avec des congères sous le vent des obstacles. Près de la créature, une surface fine la porte ; les pattes, le ventre, la queue et les ailes la creusent. Courir, se poser, décoller ou battre des ailes fait partir des mottes et de la poudre. La neige qui tombe recomble les traces, un redoux les efface plus vite. Elle se dépose sur un dos immobile et tombe des branches qu'on heurte. **C'est de l'affichage seul : aucune règle de jeu ici.**

## Fichiers (`godot/snow/`, état commité)

| Fichier | Rôle |
|---|---|
| `snow.gd` | chef d'orchestre : congères, corps, traces, gerbes, signaux |
| `snow_map.gd` | carte des traces (calcul sur la carte graphique) : 1024², fenêtre de 20 m qui suit la créature ; creux, bourrelet, tassement |
| `snow_surface.gdshader` | surface de neige : grille de 32 m de côté, environ 3 cm près du corps |
| `snow_field.gdshaderinc` | hauteur du manteau, commune au sol et à la surface |
| `spray.gd`, `spray.gdshader` | 1400 éclats au plus (mottes et poudre) |
| `coat.gdshader` | voile de neige sur le dos |

Branchement : `shore/shore_stage.gd` crée le nœud une fois les corps posés.

## Congères

Une carte 512² (`_bake_field`) : bancs allongés en travers du vent, creux comblés, traînées sous le vent des roches et des troncs, peu de neige sous les arbres et au gîte. Depuis `2ab8392`, elle n'est calculée qu'à la première neige, dans un fil à part. Une partie qui commence sous la neige la calcule au chargement.

## Signaux pour le son

| Signal | Quand | Force (0 à 1) |
|---|---|---|
| `dug(force)` | une patte s'enfonce de plus de 6 cm | selon la profondeur, affaiblie avec la distance au joueur |
| `thrown(force)` | une gerbe part (au plus une toutes les 0,25 s) | selon la vitesse et l'épaisseur |

La rive les relie à `snow_dig` et `snow_throw` de l'ambiance sonore.

## Lancer et capturer

La neige en relief n'existe que sur la rive du jeu :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot -- --start=creature --snow=0.3
```

| Argument (après `--`) | Effet |
|---|---|
| `--snow=<mètres>` | impose l'épaisseur au départ |
| `--sky=snow` | fait neiger |
| `--shots=<dossier>` | captures du jeu (mode non relu pour cette page) |

La scène d'essai `landscape_proof.tscn` a un temps « neige » (`--weather=neige`, touche 9), mais **sans** ce manteau en relief.

Captures anciennes : `out/essaim/vague-10/neige/planche-neige.png`.

## Régler (constantes de `snow.gd`)

| Constante | Valeur | Effet |
|---|---|---|
| `THIN` | 0,012 m | sous ce manteau, rien n'existe |
| `HALF`, `CORE` | 16 m, 3 m | demi-côté de la surface fine et de sa partie serrée |
| `FIELD_RES` | 512 | finesse des congères |
| `THROW_GAP` | 0,25 s | délai entre deux `thrown` |

- Enfoncement d'un corps : de 9 à 36 cm selon la masse (`_sink_of`).
- Carte des traces : `RES`, `SIZE`, `MAX_STAMPS` (96 empreintes par image) dans `snow_map.gd`.
- Uniforms : `carve`, `carve_size` (surface), `snow_mult`, `snow_patch` (hauteur), `amount` (voile du dos).
- Aucune clé de qualité : la neige ne se règle pas dans le menu Image.

## Limites connues

- Seuls le joueur et la chasseuse creusent (liste écrite à la main).
- Neige projetée en gros carrés blancs ; herbe enneigée d'un blanc uniforme, sans brins qui dépassent (jugement de la direction, lot M2).
- Poudre au battement d'ailes et neige des branches peu visibles.
- Le ralentissement dans la neige n'est pas dans la règle (à porter en Rust).
- **Coût non mesuré.** `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût. Les paires avant/après (`out/essaim/dir-monde/optim/pairs/`) ont été jugées identiques à l'œil.

## Emprunts

Aucun emprunt signalé dans les fichiers lus.
