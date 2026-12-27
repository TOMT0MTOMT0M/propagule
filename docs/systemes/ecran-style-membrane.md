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
| `ui/ink_memory.gd` | encre claire ou sombre, avec une marge |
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

## L'encre et le fond

L'encre est sombre ou claire, jamais entre les deux : un gris moyen ne se lit sur aucun verre. Toute une colonie bascule d'un coup, encre et verre ensemble.

- **Le seuil** : la clarté du fond lue autour du centre de la colonie, `TURN` = 0,50, le même nombre dans `ink.gdshader`, `glass.gdshader` et `ink_memory.gd` (`MIDDLE`) : les changer ensemble. Sur 18 plans du film du jeu, le sol est entre 0,15 et 0,45 et le ciel au-dessus de 0,55 ; juste sous la surface de la mer, 0,31 à 0,34, en plein dans l'ancien fondu (0,30 à 0,36).
- **La mémoire** (`ui/ink_memory.gd`) : un shader n'en a pas, il clignoterait à chaque passage du seuil. Cinq fois par seconde, un carré de 64 px de l'image, à droite du souffle, est copié puis relu sans attendre la carte graphique. L'encre devient claire sous 0,44, sombre au-dessus de 0,56, après deux lectures de suite ; entre les deux, elle reste ce qu'elle est. Seul l'affichage du monde (`shore_hud.gd`) s'en sert, tout entier d'un coup. Ailleurs, et sans carte graphique, le shader décide seul. Pour l'ajouter à un écran : `memory.aim(point)` à chaque image, et `turned` relié à `GlassBody.hold` ou `Chips.hold`.
- **Le voile** : derrière l'encre claire, le verre ne laisse pas passer plus de 0,28 de clarté (`night_luma`), derrière la sombre pas moins de 0,61 (`reading_luma`). Il compte aussi le détail du fond, aux trois quarts (`DETAIL`) : un trou de ciel entre deux branches effaçait un mot.
- **Verre dense** (phrases, 0,6) : toujours l'encre sombre, sauf sur un fond presque noir (`HOLLOW`, 0,06), où tout bascule aussi d'un coup, sans mémoire.
- **Contraste calculé** sur les captures (`out/essaim/dir-jeu/messages2/encre/`, le shader rejoué hors de Godot) : 6,2 au moins sous la surface de la mer, contre 1,0 à 3,9 avant ; 5,3 au pire sur un fond très découpé ; 4,7 au moins des deux côtés de la marge.
- **Preuves** : sans fenêtre, `godot --headless --path godot --script res://ui/ink_memory_proof.gd`, `INK-MEMORY: PASS`. À l'image, `godot --path godot --windowed --resolution 1920x1080 res://ui/ink_proof.tscn -- --out=<dossier> [--glass=0|1|2] [--back=<image>]`, `INK: PASS` et `INK-SWAY: PASS`.
- **Limite** : un fond qui balaie plus que la marge, lentement, fait encore basculer l'encre, au plus toutes les 0,4 s.

## Verre sur fond sombre

Sans rien à réfracter (l'espace autour du globe), le verre ordinaire devient une plaque grise ou un cadre noir. Une variante a sa propre teinte froide, un bord éclairé, une épaisseur visible et l'encre claire.

- **Seule**, quand ce qui est juste derrière le centre du corps de verre est presque noir (luminance sous 0,06, lue autour d'un seul point ; en fondu de 0,03 à 0,09 quand l'encre est déjà claire) et que la densité est sous 0,9. Vaut pour tous les verres (`shaders/ui/glass.gdshader` et `ink.gdshader`).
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
- Rien sous 21 px, sur le verre comme sur le monde.
- Un geste en deux temps (`shore_hud.gd`, `LESSONS`) montre les touches du seul appareil en main, séparées par « puis ».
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
