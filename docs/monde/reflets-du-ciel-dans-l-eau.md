# Reflets du ciel dans l'eau

Page lue le 22/12/2026 vers 14 h (commit `18f534d` compris). Les shaders d'eau et de ciel n'avaient pas de changement en cours. `landscape_proof.gd` en avait (étalonnage), signalé ci-dessous.

## Ce que fait le système

L'eau reflète le ciel entier : nuages, lune, étoiles, voie lactée, aurore, étoiles filantes. Le ciel et l'eau partagent les mêmes fonctions, ils montrent donc la même chose. Elle cherche d'abord un reflet du paysage dans l'image ; là où rien n'est touché, elle calcule le ciel dans la direction réfléchie, et l'assombrit si le relief le cache. La lune et le soleil bas laissent un chemin d'éclats couchés sur l'eau. Sous ciel couvert ou sous la pluie, ce reflet direct s'éteint.

## Fichiers

| Fichier (`godot/landscape/`) | Rôle |
|---|---|
| `shaders/night_sky.gdshaderinc` | ciel de nuit et couverture nuageuse, commun au ciel et à l'eau (`night_sky`, `sky_cover`, `aurora_mirror`, étoiles élargies à la taille du pixel) |
| `shaders/atmosphere.gdshaderinc` | le ciel de jour calculé (air, brume, ozone), commun au ciel, à l'eau de la rive, aux lacs et à la mer du monde ouvert (`sky_light`, `sun_through`). `glsl_clouds.gd` le recopie tel quel pour cuire les nuages : il doit rester du GLSL pur. `sky_bake.gd` répète ses constantes : changer les deux. Limite : les diffusions multiples sont remplacées par un terme constant |
| `shaders/sky_baked.gdshaderinc` | le même ciel lu dans deux petites cartes au lieu d'une boucle (`sky_light_baked`). `sky_bake.gd` pose `sky_ray`, `sky_haze` et `sky_baked`, et refait les cartes quand la hauteur du soleil change ; `sky_baked` faux : retour à la boucle |
| `shaders/sky.gdshader` | le ciel |
| `shaders/water.gdshader` | l'eau : réfraction, caustiques, reflet (`sky_seen`, `hill_ahead`), chemin de lumière (`light()`) |
| `landscape_proof.gd` | recopie chaque image les paramètres du ciel vers l'eau (`SKY_SHARED`) |
| `tools/night_water_shot.gd` | captures d'essai |

## La nuit n'est pas réglée ici

La lumière, l'exposition, la couleur de l'air et la position de la lune de la nuit sont dans `godot/shore/day_light.gd`, et `godot/shore/night_sky.gd` pose `night`, `night_gain` et `moon_dir` sur le ciel. Ces fichiers sont tenus par la direction jeu (`dir-jeu`).

Le tableau de `dir-monde` notait que falaises et berges restaient noires la nuit (l'éclairage global écrasait la lumière ambiante). Le `day_light.gd` lu à 14 h coupe désormais cet éclairage global quand il fait sombre. L'effet à l'image n'a pas été vérifié pour cette page.

## Lancer et capturer

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot --script res://landscape/tools/night_water_shot.gd -- --site=low_streets --out=T:\propagule\out\nuit --views=mare,lune,aurore,jour,soleil,couvert,pluie,nuit-couverte
```

| Argument | Effet |
|---|---|
| `--site=<id>` | lieu (défaut `low_streets`) |
| `--out=<dossier>` | où écrire les PNG |
| `--views=` | liste parmi les huit ci-dessus (défaut `lune`) |
| `--boost=1` | nuit avec une lumière plus forte, essai proposé à `day_light.gd` |

Planche de la direction : `out/essaim/dir-monde/nuit/planche-nuit.png`.

## Régler (uniforms de `water.gdshader`)

| Uniform | Qui le pose | Effet |
|---|---|---|
| `sky_reflection` | clé `sky_reflection` du profil | 1 : ciel complet. 0 (profil « bas ») : seul dégradé d'atmosphère, sans lune ni étoiles |
| `glint_gain` (0,55) | défaut du shader | force du chemin de lune et du scintillement du soleil |
| `reflection_steps` | clé `rays` du profil | pas de recherche du paysage dans l'image (0 à 32) |
| `sky_gain`, `night_dim` | personne (valeurs par défaut) | luminosité du ciel reflété, assombrissement du corps de l'eau |

**Changement non commité** au moment de la lecture : `landscape_proof.gd` fait varier `glint_gain` avec l'heure (constante `GLINT` : 0,17 en plein jour, 0,34 soleil rasant, 0,55 la nuit).

## Limites connues

- Selon la direction, le reflet de la lune près de la caméra fait encore « métal liquide ».
- La vue sous l'eau n'a pas été capturée.
- Le reflet du paysage est pris dans l'image : ce qui est hors cadre n'y est pas ; seul le relief est retrouvé par la carte des hauteurs, pas les arbres.
- L'aurore reflétée est simplifiée (10 coupes au lieu de 34).
- Reflet de nuit un peu plus fort que la physique, exprès, pour rester lisible.
- **Coût non mesuré** ; jugé « lourd de nuit » par la direction.
- Vérification : `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût.
- L'étude dit n'avoir regardé en grand aucune photo de chemin de lune.

## Sources

Aucun code emprunté. Observations de photos (Wikimedia Commons, aucune image reprise) : [references/ciel-dans-leau.md](../references/ciel-dans-leau.md). Étude : [references/effet-waouh.md](../references/effet-waouh.md) (elle décrit l'état d'avant le lot).
