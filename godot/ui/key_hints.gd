extends Control
## Aide des commandes en pastilles : une ligne par action, ses touches puis ses boutons.

const Keycap := preload("res://ui/keycap.gd")
const STEP := 42.0
const WORDS_WIDE := 120.0
## Où commencent les boutons de manette.
const PAD_AT := 250.0
const GAP := 6.0


## `rows` : [mots, touches du clavier, boutons de manette]. `ink` : couleur des mots quand
## l'aide est posée à même un fond sombre.
func _init(rows: Array, wide: float, ink := Color.TRANSPARENT) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(wide, rows.size() * STEP - (STEP - Keycap.HIGH))
	for i in rows.size():
		var words := Label.new()
		words.text = rows[i][0]
		words.theme_type_variation = &"Detail"
		if ink.a > 0.0:
			words.add_theme_color_override("font_color", ink)
		words.position = Vector2(0.0, i * STEP)
		words.size = Vector2(WORDS_WIDE, Keycap.HIGH)
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(words)
		var end := _caps(rows[i][1], &"key", Vector2(WORDS_WIDE, i * STEP))
		_caps(rows[i][2], &"pad", Vector2(maxf(PAD_AT, end + 20.0), i * STEP))


## Rend l'abscisse qui suit le dernier capuchon.
func _caps(names: Array, kind: StringName, at: Vector2) -> float:
	for said: String in names:
		var cap := Keycap.new(kind, said)
		cap.position = at
		add_child(cap)
		at.x += cap.width + GAP
	return at.x
