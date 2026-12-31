# Options : panneaux « Commandes » et « Image »

État au 22/12/2026. Commits `c4fb662`, `26c2206`. Direction : jeu et interface. La caméra du monde ouvert (`world/open_camera.gd`) hérite de `shore/shore_camera.gd` : les réglages du regard y valent aussi.

## Ce que ça fait

Dans les options (pause, puis « Options »), deux boutons ouvrent ces panneaux.

**Commandes**, trois onglets (« Souris », « Manette », « En jeu ») et un bouton « Valeurs d'origine ».

| Clé | Libellé / rôle | Défaut, bornes | Lue par |
|---|---|---|---|
| `look_mouse_x`, `look_mouse_y` | vitesse du regard à la souris | 100 %, 20 à 300 % | `shore/shore_camera.gd` |
| `invert_y_mouse` | inverser haut et bas | non | `shore/shore_camera.gd` |
| `look_pad_x`, `look_pad_y` | vitesse du regard à la manette | 100 %, 20 à 300 % | `shore/shore_camera.gd` |
| `invert_x_pad`, `invert_y_pad` | inversions manette | non | `shore/shore_camera.gd` |
| `dead_move` | zone morte pour avancer | 20 %, 5 à 50 % | `shore/shore_stage.gd`, `world/open_world.gd` |
| `dead_look` | zone morte pour regarder | 20 %, 5 à 50 % | `shore/shore_camera.gd` |
| `invert_y_flight` | en vol, pousser en avant fait piquer | non | `shore/shore_stage.gd`, `world/open_moves.gd` |
| `cell_cursor` | pointeur en cellule : plus haut, la pleine allure vient plus près du corps | 100 %, 20 à 300 % | `game/game_world.gd` |

**Image** : un onglet « Général » puis les effets du paysage, sept lignes par onglet.

- Général : préréglage (Bas, Moyen, Élevé, Ultra ; « Personnalisé » s'affiche dès qu'un effet s'écarte), netteté de la 3D (59, 77 ou 100 %), images par seconde (30, 60, 120, 144, sans limite), fenêtre ou plein écran (à confirmer en 10 s, sinon retour ; enregistré seulement à « Garder » : fermer le jeu pendant la question garde l'ancien affichage), synchronisation verticale, taille du cache disque et bouton « Vider » (deux appuis).
- Les onglets d'effets sont découpés par sept dans l'ordre de `OPTIONS` (« Lumière », « Paysage », « Finitions », puis « Suite 2 », etc.).
- Effets : ombres, ombres de contact, ombrage des creux, lumière rebondie et indirecte, brume, herbe, sol sans motifs répétés, reflets dans l'eau, flou de distance.

## Où est le code

- `godot/ui/controls_menu.gd`, `godot/ui/image_menu.gd` : les deux panneaux ; base commune `godot/ui/settings_page.gd`.
- `godot/ui/settings.gd` : réglages de confort et de commandes (`user://settings.cfg`, section `comfort`).
- `godot/bake/video.gd` (`VideoSettings`) : réglages d'image (section `video`), signal `changed`.
- `godot/ui/video_presets.gd` : lit la liste des effets dans le paysage.
- `godot/landscape/landscape_proof.gd` : `PROFILES` (quatre préréglages), `OPTIONS` (effets réglables), `apply_video()`.
- `godot/ui/cell_ui.gd` : ouvre les panneaux et réapplique la netteté.

## Ajouter un effet réglable

Ajouter la clé dans les quatre entrées de `PROFILES`, une ligne dans `OPTIONS`, puis la lire dans `set_quality`. Le menu se construit tout seul d'après la ligne :

| Ligne de `OPTIONS` | Commande |
|---|---|
| `type: "bool"` | interrupteur |
| avec `choices` | segments ; libellés pris dans `names` s'il existe, sinon la valeur et `suffix` |
| sinon (`min`, `max`, `step`) | curseur, valeur suivie de `suffix` |

`suffix` est facultatif. `"%"` veut dire que la valeur est une part (0,85 s'affiche « 85 % ») ; toute autre unité est écrite telle quelle (« 190 m »).

## Volumes

Dans le panneau « Options » lui-même (`godot/ui/options_menu.gd`) : « Volume général » (bus 0, clé `volume`), puis « Musique », « Monde », « Voix », « Interface » (clés `music`, `world`, `voices`, `ui`), de 0 à 100 %. Tout est dans la section `sound` de `user://settings.cfg` ; les quatre groupes passent par `Settings.volume()` / `put_volume()` et `SoundBuses.set_volume()` (`godot/audio/sound_buses.gd`, qui dit quels bus suivent). Ils sont appliqués quand le menu est construit. Ces quatre curseurs ont leur propre corps de verre (16 formes au plus par corps).

## Lancer l'essai

`godot --path godot --windowed --resolution 1920x1080 res://ui/options_proof.tscn -- --out=<dossier> --demo [--night]`. N'enregistre rien.

Sans fenêtre, `res://ui/bindings_proof.gd` ([rive-guide-touches-sons.md](rive-guide-touches-sons.md), « Lancer ») vérifie ce que le fichier garde du plein écran à chaque réponse.

## Limites et non vérifié

- Jamais essayé à la main. Manette non essayée.
- Un préréglage choisi efface les réglages d'effet ; fenêtre et netteté restent.
- La limite d'images, la synchronisation et le plein écran ne s'appliquent que si le joueur les a réglés.
- Les effets agissent sur le paysage : la rive, et le monde ouvert qui en hérite (`world/open_land.gd`). Leur effet sur les autres scènes : à vérifier.
- `dead_move` est lu sur la rive et dans le monde ouvert ; zone morte du stick en cellule : à vérifier.
- Volumes : l'effet des curseurs de volume n'a pas été vérifié à l'oreille.
- Coût en images par seconde de chaque effet : non mesuré.
