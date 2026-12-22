# Comment faire un écran dans le style « Membrane »

État au 22/12/2026. Commits `25b8ea4`, `461653e`, `0871d03`. Contexte : [spec 003](../specs/003-hud-membrane.md). Direction : jeu et interface.

Verre épais et arrondi qui réfracte la scène, encre qui s'adapte au fond.

## Les briques

| Fichier (`godot/`) | Rôle |
|---|---|
| `ui/membrane.gd` | couleurs, qualité du verre, matériaux, `seconds()` pour les animations |
| `ui/membrane_theme.tres` | polices et tailles : la seule source |
| `ui/colony.gd` | base d'un menu : colonne de vésicules, titre, boutons, focus, ouverture |
| `ui/settings_page.gd` | base d'un panneau de réglages (cartes, lignes, curseurs, interrupteurs) |
| `ui/glass_body.gd` | le verre ; suit des `Control`, 16 formes au plus par corps |
| `ui/caption.gd` | légende centrée de quelques lignes (mort, Étiage, passage, globe) |
| `game/chips.gd` | pastilles (alerte, invite, jauge liquide) |
| `ui/vesicle_button.gd`, `_label`, `_choice`, `_slider`, `_switch`, `_gauge`, `_slot` | commandes |
| `ui/keycap.gd` | touche ou bouton dessiné |
| `ui/key_hints.gd` | aide en pastilles : action, touches, boutons |
| `ui/fonts.gd` | police d'un rôle pour ce qui se dessine à la main (`Fonts.face(&"Value")`) |

## Un menu

```gdscript
extends "res://ui/colony.gd"

signal closed

func _init() -> void:
	super(700.0)
	add_title("Mon écran")
	var back := add_button(VesicleButton.new("Retour", &"back", 58.0))
	back.pressed.connect(func() -> void: closed.emit())
	focus_first(back)

func _ready() -> void:
	super()
	steady()  # verre dense, encre sombre
```

Puis `open()` et `close()`. Pour l'intégrer au jeu, voir `open()` et `_menus` dans `ui/cell_ui.gd`.

## Une légende

`var note := Caption.new()`, `note.add_line(label)`, placer `note.position` (milieu du bord haut). `set_density()` règle l'épaisseur du verre.

## Verre sur fond sombre

Sans rien à réfracter (l'espace autour du globe), le verre ordinaire devient une plaque grise ou un cadre noir. Une variante a sa propre teinte froide, un bord éclairé, une épaisseur visible et l'encre claire.

- **Seule**, quand ce qui est juste derrière le centre du corps de verre est presque noir (luminance sous 0,03 à 0,09, lue autour d'un seul point) et que la densité est sous 0,9. Vaut pour tous les verres (`shaders/ui/glass.gdshader` et `ink.gdshader`).
- **Forcée** : `caption.set_dark(true)`, quel que soit le fond. Utilisée par le voile de mort (`game/death_veil.gd`).
- Sur le globe, le titre bascule seul ; la légende du bas reste un cadre noir (la planète touche son centre). Il faut `title.set_dark(true)` et `foot.set_dark(true)` dans `globe/globe_proof.gd` : pas encore fait.
- En qualité « Minimal » (pas de copie d'écran), seule la variante forcée existe.

Essai : `godot --path godot --windowed --resolution 1920x1080 res://ui/glass_dark_proof.tscn -- --out=<png> [--quality=0|1|2]`.

## Polices et tailles

Choisir une variation de thème (`theme_type_variation`), jamais un fichier de police : `ScreenTitle` (66), `CardTitle` (33), `Lead` (26), texte courant et `Value` (24), `Detail` (22), `Small` (21). Titres en Bricolage Grotesque, textes en Atkinson Hyperlegible Next. `project.godot` pose la police de texte par défaut ; le thème pose le reste. Comparer une autre paire : `-- --fonts=youngserif` ou `unbounded`.

## Couleurs de sens (les seules)

- `Membrane.DANGER` (rouge-orangé) : danger.
- `Membrane.GOAL` (jaune) : objectif.
- `Membrane.AMBER` : ce qui baisse ou ce qui est rempli.
- `PALE` et `SHADE` : texte posé à même le monde. `INK` : texte sur le verre.

## Règles

- Clavier et manette : toujours un `focus_first`.
- Durées d'animation par `Membrane.seconds()` (nulles si « réduire les animations »).
- Contraste élevé : verre à `Membrane.SOLID`.
- Statistiques en pourcentages. Tutoiement, phrases courtes.

## Essais

`godot --path godot res://scenes/hud_proof.tscn` (démonstration). Planche du lot : `out/essaim/dir-jeu-theme/planche/`.

## Limites et non vérifié

- Parcours automatique seulement, pas joué à la main. Le `juge` n'a pas été lancé.
- Coût du verre ajouté sur la rive : non mesuré. [hud-membrane.md](../perf/hud-membrane.md) est périmé.
- Textes du globe et de l'ouverture : tous les écrans ne sont peut-être pas passés au thème (à vérifier).
- Verre sur fond sombre : non commité à l'écriture ; coût non mesuré ; `juge` non lancé.
