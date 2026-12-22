# Options : panneaux « Commandes » et « Image »

État au 22/12/2026. Commits `c4fb662`, `26c2206`. Direction : jeu et interface.

## Ce que ça fait

Dans les options (pause, puis « Options »), deux boutons ouvrent ces panneaux.

**Commandes**, trois onglets (« Souris », « Manette », « En jeu ») et un bouton « Valeurs d'origine ».

| Clé | Libellé / rôle | Défaut, bornes | Lue par |
|---|---|---|---|
| `look_mouse_x`, `look_mouse_y` | vitesse du regard à la souris | 100 %, 20 à 300 % | `shore/shore_camera.gd` |
| `invert_y_mouse` | inverser haut et bas | non | `shore/shore_camera.gd` |
| `look_pad_x`, `look_pad_y` | vitesse du regard à la manette | 100 %, 20 à 300 % | `shore/shore_camera.gd` |
| `invert_x_pad`, `invert_y_pad` | inversions manette | non | `shore/shore_camera.gd` |
| `dead_move` | zone morte pour avancer | 20 %, 5 à 50 % | `shore/shore_stage.gd` |
| `dead_look` | zone morte pour regarder | 20 %, 5 à 50 % | `shore/shore_camera.gd` |
| `invert_y_flight` | en vol, pousser en avant fait piquer | non | `shore/shore_stage.gd` |
| `cell_cursor` | pointeur en cellule : plus haut, la pleine allure vient plus près du corps | 100 %, 20 à 300 % | `game/game_world.gd` |

**Image** : un onglet « Général » puis les effets du paysage, sept lignes par onglet.

- Général : préréglage (Bas, Moyen, Élevé, Ultra ; « Personnalisé » s'affiche dès qu'un effet s'écarte), netteté de la 3D (59, 77 ou 100 %), images par seconde (30, 60, 120, 144, sans limite), fenêtre ou plein écran (à confirmer en 10 s, sinon retour), synchronisation verticale, taille du cache disque et bouton « Vider » (deux appuis).
- Effets : ombres, ombres de contact, ombrage des creux, lumière rebondie et indirecte, brume, herbe, sol sans motifs répétés, reflets dans l'eau, flou de distance.

## Où est le code

- `godot/ui/controls_menu.gd`, `godot/ui/image_menu.gd` : les deux panneaux ; base commune `godot/ui/settings_page.gd`.
- `godot/ui/settings.gd` : réglages de confort et de commandes (`user://settings.cfg`, section `comfort`).
- `godot/bake/video.gd` (`VideoSettings`) : réglages d'image (section `video`), signal `changed`.
- `godot/ui/video_presets.gd` : lit la liste des effets dans le paysage.
- `godot/landscape/landscape_proof.gd` : `PROFILES` (quatre préréglages), `OPTIONS` (effets réglables), `apply_video()`.
- `godot/ui/cell_ui.gd` : ouvre les panneaux et réapplique la netteté.

## Ajouter un effet réglable

Ajouter la clé dans les quatre entrées de `PROFILES`, une ligne dans `OPTIONS` (`key`, `label`, `type`, bornes ou `choices`), puis la lire dans `set_quality`. Le menu se construit tout seul.

## Lancer l'essai

`godot --path godot --windowed --resolution 1920x1080 res://ui/options_proof.tscn -- --out=<dossier> --demo [--night]`. N'enregistre rien.

## Limites et non vérifié

- Jamais essayé à la main. Manette non essayée.
- Un préréglage choisi efface les réglages d'effet ; fenêtre et netteté restent.
- La limite d'images, la synchronisation et le plein écran ne s'appliquent que si le joueur les a réglés.
- Les effets agissent sur le paysage (rive). Leur effet sur les autres scènes : à vérifier.
- `dead_move` n'est lu que sur la rive ; zone morte du stick en cellule : à vérifier.
- Au moment d'écrire, des changements non commités touchent ces fichiers (noms et unités des choix dans `OPTIONS`, onglets en plus, volumes par groupe dans les options). Ils ne sont pas décrits ici.
- Coût en images par seconde de chaque effet : non mesuré.
