# Neige de la rive

> À jour au 22/12/2026, lot « neige M2 ». La carte des traces est `landscape/traces.gd` (2048², fenêtre d'environ 20 m), voir [moteur-de-traces.md](moteur-de-traces.md).

## Ce que fait le système

La neige a une épaisseur, jusqu'à 50 cm, avec des congères sous le vent des obstacles. Près de la créature, une surface fine la porte ; les pattes, le ventre, la queue et les ailes la creusent. Courir, se poser, décoller ou battre des ailes fait partir des mottes et de la poudre. La neige qui tombe recomble les traces, un redoux les efface plus vite. Elle se dépose sur un dos immobile et tombe des branches qu'on heurte. **C'est de l'affichage seul : aucune règle de jeu ici.**

## Fichiers (`godot/snow/`, état commité)

| Fichier | Rôle |
|---|---|
| `snow.gd` | chef d'orchestre : congères, corps, traces, gerbes, signaux |
| `neves.gd`, `neve.gdshader` | névés des lieux à givre (`frost` dans `place.gd`) |
| `patch.gdshaderinc` | **inutilisé**, essai abandonné : à supprimer |
| `snow_surface.gdshader` | surface de neige : grille de 32 m de côté, environ 3 cm près du corps |
| `snow_field.gdshaderinc` | hauteur du manteau, commune au sol et à la surface |
| `spray.gd`, `spray.gdshader` | 1400 éclats au plus (mottes et poudre), envoyés en un seul tampon par image |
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

## Névés (lieux froids, sans neige tombée)

Plaques en relief bâties par pavés de 24 m autour du joueur (un par image, affichées jusqu'à 75 m), dans les creux et sur les versants tournés vers les z négatifs, jamais sur la grève ni sur une pente de plus de 0,3. Lentille de 8 à 15 cm, bord aminci qui se défait en grains, ourlet de terre mouillée. Les empreintes de la carte des traces les assombrissent (sans les creuser).

`neves.gd` met `site_frost` à 0 sur l'herbe, le feuillage et le sol (proche et lointain) au lancement : dans le jeu, le blanc vient des seuls névés. Dans les vues sans névés (`vue.sh`, planche), le sol peint la vieille neige en plaques, et elle fond sous les flaques (`terrain.gdshader`, `melted`). Les rochers et les troncs gardent leur givre.

**Tapis bas (23/12)** : dans `foliage.gdshader`, les plantes rases disparaissent sous la neige ou le givre du sol, et les petites feuilles semées ne portent plus que des grains de neige (75 % au plus). Fini les plaques blanches découpées. Vu sur `vue.sh` et la planche, qui n'ont pas les névés ; dans le jeu, `neves.gd` coupe le givre du feuillage, seule la neige tombée y joue.

| Constante de `neves.gd` | Effet |
|---|---|
| seuil `1.05 - frost * 0.92` | abondance des plaques |
| `CELL` (2,4 m) | densité des candidates |
| `REACH`, `SEEN` | distance bâtie et affichée |

Aucune clé de qualité. Pour les couper : retirer `add_child(Neves.new(_stage))` de `snow.gd`.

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

Captures du lot M2 (hors dépôt) : `out/essaim/dir-monde/neige2/`, script `tmp/shot.gd` (`--site=meltwater_pool --modes=frost,thin,deep,spray`, `--neve` pour viser un névé, `--old` pour l'état d'avant). Seules les paires de `paires/` font foi ; les autres images de `apres/` sont en partie des essais intermédiaires.

Captures anciennes : `out/essaim/vague-10/neige/planche-neige.png`.

## Régler (constantes de `snow.gd`)

| Constante | Valeur | Effet |
|---|---|---|
| `THIN` | 0,012 m | sous ce manteau, rien n'existe |
| `HALF`, `CORE` | 16 m, 3 m | demi-côté de la surface fine et de sa partie serrée |
| `FIELD_RES` | 512 | finesse des congères |
| `THROW_GAP` | 0,25 s | délai entre deux `thrown` |

- Enfoncement d'un corps : de 9 à 36 cm selon la masse (`_sink_of`).
- Carte des traces : voir [moteur-de-traces.md](moteur-de-traces.md).
- Uniforms : `carve`, `carve_size` (surface), `snow_mult`, `snow_patch` (hauteur), `amount` (voile du dos).
- Aucune clé de qualité : la neige ne se règle pas dans le menu Image.

## Limites connues

- Seuls le joueur et la chasseuse creusent (liste écrite à la main).
- Herbe enneigée d'un blanc uniforme pendant une chute : se règle dans `landscape/shaders/grass.gdshader`, pas ici.
- Névés : pas de relief creusé par les pas, contour parfois anguleux sur les pentes lointaines, ourlet d'une teinte unique.
- Poudre au battement d'ailes et neige des branches peu visibles.
- Le ralentissement dans la neige n'est pas dans la règle (à porter en Rust).
- **Envoi de la poudre** (28/12/2026) : `advance` remplit un tableau (16 nombres par éclat) et l'envoie une fois ; rien ne part quand aucun éclat ne vole. `multimesh.custom_aabb` est fixée : sans elle, le moteur recalcule la boîte des 1400 éclats à chaque envoi, et le tampon coûte plus cher que les appels un par un sous 100 éclats. Temps de `advance` sur un banc isolé, ancien puis nouveau, médiane de 101 : 20 éclats, 58 et 57 µs ; 100, 120 et 95 ; 400, 351 et 242 ; 1400, 1134 et 735. Tampons et pixels identiques à graine égale. Sans éclat en vol, le parcours des 1400 cases reste.
- **Coût du manteau entier non mesuré.** `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût. Les paires avant/après (`out/essaim/dir-monde/optim/pairs/`) ont été jugées identiques à l'œil.

## Emprunts

Aucun emprunt signalé dans les fichiers lus.
