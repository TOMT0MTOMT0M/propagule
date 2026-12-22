extends Control
## Choix parmi quelques mots, côte à côte dans une gélule. Un seul point d'arrêt pour la
## manette et le clavier : gauche et droite changent la valeur ; la souris vise un mot.

signal chosen(index: int)

const Membrane := preload("res://ui/membrane.gd")
const HEIGHT := 44.0
const PADDING := 3.0
const CHIP_MARGIN := 15.0

var selected := 0

var _words: Array[String] = []
## Les mots à partir de ce rang s'affichent mais ne se choisissent pas.
var _reachable := 0


func _init(words: Array[String], reachable := -1) -> void:
	_words = words
	_reachable = words.size() if reachable < 0 else reachable
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size.y = HEIGHT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_entered.connect(grab_focus)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		var wide := PADDING * 2.0
		for chip in _widths():
			wide += chip
		custom_minimum_size.x = maxf(custom_minimum_size.x, ceilf(wide))
		queue_redraw()


## Montre un choix sans prévenir personne.
func show_choice(index: int) -> void:
	selected = index
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		_step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		_step(1)
		accept_event()
	elif (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	):
		var left := PADDING
		var widths := _spread()
		for i in _words.size():
			if event.position.x >= left and event.position.x < left + widths[i]:
				_pick(i)
			left += widths[i]
		accept_event()


func _step(way: int) -> void:
	_pick(clampi(mini(selected, _reachable) + way, 0, _reachable - 1))


func _pick(index: int) -> void:
	if index == selected or index >= _reachable:
		return
	show_choice(index)
	chosen.emit(index)


func _widths() -> Array[float]:
	var font := get_theme_font("font", "Label")
	var tall := get_theme_font_size("font_size", "Detail")
	var widths: Array[float] = []
	for words in _words:
		var wide := font.get_string_size(tr(words), HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
		widths.append(wide + CHIP_MARGIN * 2.0)
	return widths


## Les mots se partagent toute la largeur accordée.
func _spread() -> Array[float]:
	var widths := _widths()
	var used := PADDING * 2.0
	for wide in widths:
		used += wide
	var extra := maxf(size.x - used, 0.0) / widths.size()
	for i in widths.size():
		widths[i] += extra
	return widths


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var tall := get_theme_font_size("font_size", "Detail")
	draw_style_box(_box(Color(Membrane.INK, 0.09)), Rect2(Vector2.ZERO, size))
	var left := PADDING
	var widths := _spread()
	var baseline := (size.y + font.get_ascent(tall) - font.get_descent(tall)) * 0.5
	for i in _words.size():
		var color := Membrane.INK
		if i == selected:
			var chip := Rect2(left, PADDING, widths[i], size.y - PADDING * 2.0)
			draw_style_box(_box(Color(Membrane.INK, 0.9)), chip)
			color = Color(1.0, 0.99, 0.97)
		elif i >= _reachable:
			color.a = 0.5
		var at := Vector2(left, baseline)
		draw_string(font, at, tr(_words[i]), HORIZONTAL_ALIGNMENT_CENTER, widths[i], tall, color)
		left += widths[i]
	if has_focus():
		var ring := _box(Color.TRANSPARENT)
		ring.draw_center = false
		ring.set_border_width_all(3)
		ring.border_color = Membrane.INK
		draw_style_box(ring, Rect2(Vector2.ZERO, size).grow(4.0))


func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(HEIGHT))
	box.corner_detail = 12
	return box
