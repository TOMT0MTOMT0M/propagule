# Réglages vidéo du paysage

**Lu le 22/12/2026 à 14 h 04, sur la copie de travail** (`godot/landscape/landscape_proof.gd`, empreinte MD5 `75918064…`). Ce fichier était en cours de modification (étalonnage) : les clés `tint`, `vignette`, `grain`, les champs `names` et `suffix`, `grade.gd` et les changements de `ui/image_menu.gd` **n'étaient pas commités**. La base commitée est `a60e3ae`.

## Ce que fait le système

Le paysage a quatre préréglages (`PROFILES`) : bas, moyen, élevé, ultra. Le joueur peut en plus régler chaque effet un à un (`OPTIONS`) ; son réglage prime alors sur le préréglage. Les choix sont enregistrés par `VideoSettings` dans `user://settings.cfg`, section `video`. La netteté de la 3D, la limite d'images, la synchronisation verticale et le plein écran sont aussi là, mais hors des préréglages.

Le panneau lui-même est décrit dans [systemes/options-commandes-image.md](../systemes/options-commandes-image.md). L'aspect de l'image (ombres de contact, lointain, teinte) est dans [etalonnage-de-l-image.md](etalonnage-de-l-image.md).

## Fichiers

| Fichier (`godot/`) | Rôle | Direction |
|---|---|---|
| `landscape/landscape_proof.gd` | `PROFILES`, `OPTIONS`, `set_quality()`, `apply_video()` | Monde |
| `bake/video.gd` | `VideoSettings` : lecture, enregistrement, netteté, signal `changed` | Technique |
| `ui/video_presets.gd`, `ui/image_menu.gd` | menu Image, construit à partir de `OPTIONS` | Jeu |
| `game/game.gd` | à chaque changement, appelle `apply_video()` sur le paysage de la rive | Jeu |
| `landscape/grade.gd`, `shaders/grade.gdshader` | teinte, vignettage, grain (non commité) | Monde |

## Qui lit quoi

1. Le menu Image lit `OPTIONS` et `PROFILES` sans construire le paysage. Il montre la valeur du joueur, sinon celle du préréglage. Revenir à la valeur du préréglage efface le réglage séparé.
2. Choisir un préréglage efface tous les réglages séparés d'effets (pas la netteté ni l'écran).
3. `set_quality(index)` copie le préréglage, y pose les réglages du joueur, puis applique tout. Il appelle aussi `VideoSettings.apply()`.
4. `apply_video()` relance `set_quality` avec le préréglage enregistré.
5. `day_light.gd` (rive) lit `sdfgi` pour savoir s'il peut le rallumer au jour.

## Les clés réglables

« PC » : page du menu (Lumière, Paysage, Finitions), sept lignes par page, dans l'ordre de `OPTIONS`.

| Clé | Libellé | Effet | Bas | Moyen | Élevé | Ultra | Plage du menu |
|---|---|---|---|---|---|---|---|
| `shadow` | Finesse des ombres | taille de l'atlas d'ombres (px) | 2048 | 2048 | 4096 | 8192 | 2048, 4096, 8192 |
| `reach` | Portée des ombres | distance en m, ajustée à la taille de la créature | 110 | 150 | 190 | 240 | 80 à 300, pas 10 |
| `contact` | Ombres de contact | ombres courtes au pied des objets | non | oui | oui | oui | oui / non |
| `ssao` | Ombrage des creux | occlusion à l'écran | non | oui | oui | oui | oui / non |
| `sdfgi` | Lumière rebondie | éclairage global | non | non | oui | oui | oui / non |
| `ssil` | Lumière indirecte proche | rebond à l'écran | non | non | non | oui | oui / non |
| `fog` | Brume en volume | brouillard volumétrique | non | oui | oui | oui | oui / non |
| `density` | Densité de l'herbe | part des brins | 0,40 | 0,65 | 0,85 | 1,0 | 0,25 à 1,0 |
| `spread` | Portée de l'herbe | étendue de l'herbe | 0,65 | 0,8 | 1,0 | 1,25 | 0,5 à 1,35 |
| `blades` | Ombres de l'herbe | les brins projettent une ombre | non | non | oui | oui | oui / non |
| `hex_tiling` | Sol sans motifs répétés | pavage par hexagones du sol | non | oui | oui | oui | oui / non |
| `rays` | Reflets du paysage dans l'eau | pas de recherche dans l'image | 0 | 14 | 22 | 32 | Aucun, Légers, Fins, Très fins |
| `sky_reflection` | Ciel reflété dans l'eau | lune, étoiles, nuages dans l'eau | non | oui | oui | oui | oui / non |
| `dof` | Profondeur de champ | mise au point sur la créature, voir `effets-d-objectif.md` | non | non | oui | oui | oui / non |
| `motion_blur` | Flou de mouvement | le décor file, la créature reste nette, voir `effets-d-objectif.md` | non | non | oui | oui | oui / non |
| `glow` | Halo des lumières | halo du soleil et de ses reflets | oui | oui | oui | oui | oui / non |
| `flare` | Reflets du soleil dans l'objectif | taches pâles, soleil dans le champ seulement | non | non | oui | oui | oui / non |
| `tint` | Teinte selon l'heure | étalonnage (non commité) | non | oui | oui | oui | oui / non |
| `vignette` | Bords assombris | vignettage | non | oui | oui | oui | oui / non |
| `grain` | Grain de l'image | grain léger | non | oui | oui | oui | oui / non |
| `fringe` | Franges colorées au bord | rouge et bleu écartés de 2 px au coin | non | non | oui | oui | oui / non |

`PROFILES` contient encore `name` et `scale` (0,5 ; 0,59 ; 0,67 ; 1,0). **`scale` n'est plus lu** : la netteté vient de `VideoSettings`.

## Ce qui suit le préréglage sans être réglable

| Effet | Bas | Moyen | Élevé | Ultra |
|---|---|---|---|---|
| Découpes des ombres du soleil | 2 | 2 | 4 | 4 |
| Qualité de l'occlusion | basse | basse | moyenne | moyenne |
| Éclairage global en demi-résolution | oui | oui | oui | non |
| Rayons de l'éclairage global | 8 | 8 | 8 | 16 |

## Réglages hors préréglage (`VideoSettings`)

| Clé | Défaut | Choix du menu |
|---|---|---|
| `preset` | `eleve` | Bas, Moyen, Élevé, Ultra (« Personnalisé » s'affiche si un effet diffère) |
| `scale` | 1,0 | Fluide 0,59 ; Équilibrée 0,77 ; Nette 1,0 (FSR 2) |
| `max_fps` | 0 (sans limite) | 30, 60, 120, 144, sans limite |
| `vsync` | oui | oui / non |
| `fullscreen` | non | confirmé dans les 10 s, sinon annulé |

## Lancer et capturer

Scène d'essai, qui capture puis quitte :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/landscape_proof.tscn -- --quality=2 --shots=T:\propagule\out\image
```

| Argument (après `--`) | Effet |
|---|---|
| `--quality=0..3` | préréglage (sinon celui enregistré) |
| `--only=nom,nom` | seulement ces vues (noms dans `_begin_shots`) |
| `--site=<id>`, `--scale=0..1`, `--weather=sec\|pluie\|neige\|crue` | lieu, taille de créature, temps |
| `--off=dof,glow,flare,motion_blur,fringe,vignette,grain,tint` | coupe ces effets un à un |
| `--bench=1,2` | mesure les préréglages, une ligne `BENCH` chacun |

Dans la scène lancée sans `--shots` : touches 1 à 4 pour le préréglage, + et - pour la taille, 7 à 0 pour le temps.

**Attention** : les réglages séparés du joueur, lus dans `user://settings.cfg`, priment aussi pendant les captures. Pour comparer des images, partir d'un préréglage sans réglage séparé.

## Limites connues

- **Coût d'aucun réglage mesuré ici.** La netteté par défaut est passée à 1,0 (natif) ; une mesure de `dir-technique` (machine chargée) donne 24,7 ms par image en « élevé » à 100 %, au-dessus des 16,7 ms visés.
- Les nuages n'ont pas de réglage.
- Le tableau de la direction notait une retouche en cours de l'étalonnage (eau éblouissante en plein jour).
- Vérification de la base commitée : `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût. Les changements non commités ne sont pas couverts.
