# Réglages vidéo

État au 22/12/2026. Lu dans `godot/bake/video.gd` et ses usages. `VideoSettings` est la **seule** source des réglages d'image.

> Depuis la décision 85 de Tom (22/12/2026, 18 h 30) : photoréalisme d'abord, plancher à 30 images/s, soit 33,3 ms par image, en 1080p sur RTX 3060 Ti ; 60 images/s (16,7 ms) reste un objectif d'optimisation, plus un critère de refus.

## Principe

- Le fichier enregistre ce que le joueur a réglé : `user://settings.cfg`, section `video`.
- La fenêtre et le moteur (netteté, limite d'images, synchronisation, plein écran) sont appliqués par `VideoSettings.apply`.
- Les effets du paysage (ombres, GI, herbe, reflets…) sont rangés par `VideoSettings` mais appliqués par le paysage.
- Une clé que le joueur n'a pas réglée vaut ce que dit le préréglage.

## Clés

| Clé | Valeurs | Défaut |
|---|---|---|
| `preset` | `bas`, `moyen`, `eleve`, `ultra` | `eleve` |
| `scale` | netteté de la 3D, ramenée entre 0,5 et 1 | 1.0 |
| `max_fps` | 0 : sans limite | 0 |
| `vsync` | bool | true |
| `fullscreen` | bool | false |
| clés d'effet | voir plus bas | le préréglage |
| `down_range` | portée du duvet des créatures (m) ; lue, sans ligne de menu | 25 |

Netteté proposée au menu : Fluide 0,59, Équilibrée 0,77, Nette 1,0.

## Fonctions

Toutes static.

| Fonction | Effet |
|---|---|
| `value(key, fallback)` | valeur réglée, sinon le défaut, sinon `fallback` |
| `has(key)` | le joueur l'a réglée lui-même |
| `put(key, wanted, write = true)` | règle, enregistre, applique la fenêtre, émet `changed(key)` ; `write` faux : un essai, que le fichier ne garde pas |
| `forget(key)` | revient au préréglage, émet `changed(key)` (sans `apply`) |
| `choose_preset(preset)` | efface les réglages d'effets (fenêtre et netteté restent), émet `changed("")` |
| `preset_index()` | 0 à 3 |
| `apply(viewport = null)` | applique ; avec une vue, FSR 2 à la netteté choisie (à 100 %, sert d'anticrénelage) |
| `changed() -> Signal` | à connecter pour suivre les changements |

`apply` ne touche à la limite d'images, à la synchronisation et au plein écran **que si le joueur les a réglés**. Un `--max-fps` de lancement garde la main sinon.

## Brancher une scène

```gdscript
func _ready() -> void:
	VideoSettings.apply(get_viewport())
	VideoSettings.changed().connect(_on_video)

func _on_video(_key: String) -> void:
	var rays := int(VideoSettings.value("rays", 22))
```

Pour un effet réglable du paysage : ajouter une ligne à `OPTIONS` et la clé dans les quatre `PROFILES` (`landscape/landscape_proof.gd`), puis l'appliquer dans `set_quality`. Le menu « Image » la montre tout seul.

## Qui lit quoi aujourd'hui

| Fichier | Ce qu'il fait |
|---|---|
| `ui/image_menu.gd` | le menu « Image » : préréglage, netteté, limite d'images, affichage (avec confirmation de 10 s), synchronisation, cache, puis une page par groupe d'effets |
| `ui/video_presets.gd` | la liste des effets et leurs valeurs ; un effet remis à la valeur du préréglage est oublié |
| `ui/cell_ui.gd` | au lancement, applique la fenêtre si le joueur l'a réglée (pas avec `--demo` ni `--autoplay`) ; réapplique la netteté réglée si une scène la change |
| `landscape/landscape_proof.gd` | `set_quality` : préréglage puis réglages du joueur ; `--quality=0..3` force le préréglage au chargement ; `apply_video()` relit tout |
| `game/game.gd` | à chaque `changed`, appelle `apply_video()` du paysage de la rive |
| `shore/shore_stage.gd` | en quittant la rive, réapplique les réglages du joueur |
| `creature/scripts/living_skin.gd` | `down_range` |

Effets réglables (`OPTIONS`) : `shadow`, `reach`, `contact`, `ssao`, `sdfgi`, `ssil`, `fog`, `density`, `spread`, `blades`, `hex_tiling`, `rays`, `sky_reflection`, `dof`, `tint`, `vignette`, `grain`.

## Netteté à 100 % par défaut

Décision 80 de [decisions.md](../propositions/decisions.md), provisoire. Tom trouvait l'image pixelisée (ancien réglage : 67 % agrandi). La mesure montre que l'échelle pèse peu : 4,6 ms entre 67 % et 100 %. Le coût est dans la géométrie (17,5 millions de triangles par image). Aucune échelle ne tenait 60 images/s pendant la mesure, machine chargée. Voir [mesures.md](../optimisation/mesures.md).

La clé `scale` écrite dans `PROFILES` du paysage n'est plus appliquée par `set_quality`.

## Éclairage indirect (GI) en demi-résolution

- `godot/project.godot`, `[rendering]` : `global_illumination/gi/use_half_resolution=true`.
- Le paysage le règle selon le préréglage : demi-résolution de `bas` à `eleve`, pleine en `ultra`.
- En quittant le paysage, la valeur du projet revient.

Pour comparer à la main : `RenderingServer.gi_set_use_half_resolution(false)`. Son gain seul n'a pas été mesuré.

## Limites connues

- Le menu n'a pas été essayé à la main par Tom.
- Pas de préréglage « Automatique » au premier lancement.
- Hors du paysage (cellule, ouverture, globe), les réglages d'effets n'ont pas d'action : seuls la fenêtre et la netteté comptent.
