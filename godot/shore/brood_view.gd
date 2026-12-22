extends HBoxContainer
## La portée, à l'aube : trois cartes de verre, un petit vivant dans chacune. On passe de l'une à
## l'autre au stick ou aux flèches (1, 2, 3 directement), « agir » ou « bondir » garde le petit.
## La règle est dans `creature_mesh::brood` ; ici on nomme et on montre.

signal chosen(index: int)

const Bindings := preload("res://ui/bindings.gd")
const Fonts := preload("res://ui/fonts.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const Keycap := preload("res://ui/keycap.gd")
const Membrane := preload("res://ui/membrane.gd")
const THEME := preload("res://ui/membrane_theme.tres")
## Le nom de chaque nature, dans l'ordre de `CreatureBody.litter`.
const NATURES: Array[String] = [
	"Longues pattes",
	"Doigts palmés",
	"Jarrets tendus",
	"Large torse",
	"Grandes voiles",
	"Vessie pleine",
	"Queue en lame",
	"Fortes griffes",
	"Corps fin",
]
## Mesures : nom, unité, décimales, ce qu'un gain change en jeu.
const MEASURES: Array = [
	["Course", "m/s", 1, "Tu sèmes plus vite ce qui te poursuit."],
	["Souffle", "s", 0, "Tu cours plus longtemps d'une traite."],
	["Bond", "m", 2, "Tu passes au-dessus d'une morsure."],
	["Nage", "m/s", 2, "Tu traverses avant que le courant t'emporte."],
	["Plongée", "m/s", 2, "Sous l'eau, tu files."],
	["Vol battu", "s", 0, "Tu tiens l'air plus longtemps."],
	["Vol plané", "", 1, "Tu planes plus loin sans battre."],
	["Creuser", "m/s", 2, "Tes griffes ouvrent mieux la terre."],
	["Sobriété", "", 0, "Tu manges et bois moins souvent."],
]
const CARD := Vector2(430.0, 424.0)
const PORTRAIT := Vector2i(400, 176)
## Un calque par petit : chaque portrait ne voit que le sien.
const FIRST_LAYER := 12
## Un écart de tant remplit la barre.
const FULL_BAR := 0.4
const BAR := Vector2(362.0, 9.0)
## Jaune : l'objectif. Le gain est plein et vert d'eau, le prix creux et pâle, jamais rouge. Un
## cerne sombre les tient sur le verre clair comme sur le verre sombre.
const GOAL := Membrane.GOAL
const GAIN := Color(0.36, 0.84, 0.74)
const PRICE := Color(0.90, 0.92, 0.94)
const EDGE := Color(0.03, 0.12, 0.13, 0.9)
const TROUGH := Color(0.03, 0.08, 0.08, 0.38)

var picked := 1
## Le pilote garde un petit tout seul, après tant de secondes.
var alone := -1.0

var _litter: Array = []
var _young: Array = []
var _body := GlassBody.new()
var _slots: Array[Control] = []
var _eyes: Array[Camera3D] = []
var _title := PanelContainer.new()
var _keys := Control.new()
var _ring := Node2D.new()
var _age := 0.0
var _at := 1.0


## `young` : les corps, déjà posés dans le monde, un par petit de `litter`.
func _init(litter: Array, young: Array) -> void:
	_litter = litter
	_young = young
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 30)
	add_child(_body)
	_body.tune({"milk": 0.62})
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(ink)
	for i in _litter.size():
		var slot := Control.new()
		slot.custom_minimum_size = CARD
		add_child(slot)
		_body.follow(slot, 44.0, 7.0)
		_slots.append(slot)
		_portrait(slot, i)
		_fill(slot, _litter[i])
	_make_title()
	_make_keys()
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	for part: Control in [self, _title, _keys]:
		Membrane.ink(part, ink)
	modulate.a = 0.0


func _ready() -> void:
	reset_size()
	_at = picked
	_point_at(picked)


func _process(delta: float) -> void:
	_age += delta
	modulate.a = smoothstep(0.0, 0.6, _age)
	var room := get_parent_area_size()
	position = Vector2((room.x - size.x) * 0.5, room.y - CARD.y - 96.0)
	_title.reset_size()
	_title.position = Vector2((size.x - _title.size.x) * 0.5, -_title.size.y - 22.0)
	_keys.position = Vector2((size.x - _keys.size.x) * 0.5, CARD.y + 20.0)
	_at = lerpf(_at, picked, 1.0 - exp(-14.0 * delta))
	_ring.queue_redraw()
	_watch()
	if _age < 0.6:
		return
	if alone > 0.0:
		if _age > alone:
			_keep()
		return
	var step := int(Input.is_action_just_pressed("swim_right"))
	step -= int(Input.is_action_just_pressed("swim_left"))
	var wanted := clampi(picked + step, 0, _slots.size() - 1)
	for i in _slots.size():
		if Input.is_action_just_pressed("choose_%d" % (i + 1)):
			wanted = i
	if wanted != picked:
		_point_at(wanted)
	for action: String in ["creature_act", "creature_jump"]:
		if Input.is_action_just_pressed(action):
			_keep()
			return


func _point_at(index: int) -> void:
	_body.set_focus(_slots[picked], false)
	picked = index
	_body.set_focus(_slots[picked], true)
	_young[picked].cry("call")


func _keep() -> void:
	set_process(false)
	_body.press(_slots[picked])
	chosen.emit(picked)


# --- Portraits ---


## Le petit lui-même, vu par sa propre caméra : il respire dans le verre.
func _portrait(slot: Control, index: int) -> void:
	var frame := SubViewport.new()
	frame.size = PORTRAIT * 2
	frame.transparent_bg = true
	frame.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	slot.add_child(frame)
	var eye := Camera3D.new()
	eye.cull_mask = 1 << (FIRST_LAYER + index)
	eye.fov = 26.0
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.92, 0.95, 1.0)
	air.ambient_light_energy = 2.2
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	eye.environment = air
	frame.add_child(eye)
	_eyes.append(eye)
	for part: VisualInstance3D in _young[index].find_children("*", "VisualInstance3D", true, false):
		part.layers |= 1 << (FIRST_LAYER + index)
	# Un `Sprite2D` : l'encre adaptative ne touche que les `Control`.
	var picture := Sprite2D.new()
	picture.texture = frame.get_texture()
	picture.scale = Vector2.ONE * 0.5
	picture.position = Vector2(CARD.x * 0.5, 16.0 + PORTRAIT.y * 0.5)
	slot.add_child(picture)


## De trois quarts, au plus près du corps entier.
func _watch() -> void:
	for i in _eyes.size():
		var body: Node3D = _young[i]
		var small: float = body.global_basis.get_scale().x
		var low := Vector3.INF
		var high := -Vector3.INF
		for bone: Transform3D in body.rig.shown:
			low = low.min(bone.origin)
			high = high.max(bone.origin)
		var home: Transform3D = body.get_parent().global_transform
		var middle := home * ((low + high) * 0.5)
		var reach := (high - low).length() * small * 0.5
		var turn: float = body.motor.heading + 0.75 + 0.12 * sin(_age * 0.7 + i)
		var way := Vector3(sin(turn), 0.22, cos(turn)).normalized()
		_eyes[i].global_position = middle + way * reach * 3.3
		_eyes[i].look_at(middle)


# --- Cartes ---


func _fill(slot: Control, young: Dictionary) -> void:
	var gain: Dictionary = young["gain"]
	var cost: Dictionary = young["cost"]
	_line(slot, NATURES[young["nature"]], &"CardTitle", Rect2(0.0, 196.0, CARD.x, 40.0), 1)
	_measure(slot, gain, 246.0, true)
	_measure(slot, cost, 312.0, false)
	var says: String = MEASURES[gain["measure"]][3]
	_line(slot, says, &"Detail", Rect2(14.0, 376.0, CARD.x - 28.0, 28.0), 1)


## Une mesure : son nom, l'écart en pour cent, la valeur brute en petit, une barre.
func _measure(slot: Control, change: Dictionary, top: float, better: bool) -> void:
	var left := (CARD.x - BAR.x) * 0.5
	var share := absf(change["share"])
	var measure: Array = MEASURES[change["measure"]]
	var share_words := "%s%d %%" % ["+" if better else "−", maxi(roundi(share * 100.0), 1)]
	_line(slot, measure[0], &"Value", Rect2(left + 26.0, top, BAR.x, 32.0), 0)
	var tall := 34 if better else 27
	var big := _line(slot, share_words, &"CardTitle", Rect2(left, top - 6.0, BAR.x, 38.0), 2)
	big.add_theme_font_size_override("font_size", tall)
	# La valeur brute, en second : petite et pâle, à côté du nom.
	var wide := Fonts.face(&"Value").get_string_size(measure[0], 0, -1, 24).x
	var raw := _line(
		slot, _raw(change), &"Small", Rect2(left + 38.0 + wide, top + 2.0, 200.0, 32.0), 0
	)
	raw.add_theme_font_size_override("font_size", 16)
	raw.modulate.a = 0.75
	var bar := Node2D.new()
	bar.position = Vector2(left, top)
	bar.draw.connect(_draw_bar.bind(bar, share, better))
	slot.add_child(bar)


func _raw(change: Dictionary) -> String:
	var measure: Array = MEASURES[change["measure"]]
	if String(measure[1]).is_empty():
		return ""
	var ends: Array[String] = []
	for key: String in ["before", "after"]:
		ends.append(("%.*f" % [measure[2], change[key]]).replace(".", ","))
	return "" if ends[0] == ends[1] else "%s → %s %s" % [ends[0], ends[1], measure[1]]


func _draw_bar(bar: Node2D, share: float, better: bool) -> void:
	var tint := GAIN if better else PRICE
	var up := -1.0 if better else 1.0
	var tip := Vector2(8.0, 16.0)
	var arrow := PackedVector2Array(
		[
			tip + Vector2(0.0, 7.0 * up),
			tip + Vector2(8.0, -5.0 * up),
			tip + Vector2(-8.0, -5.0 * up)
		]
	)
	bar.draw_colored_polygon(arrow, tint)
	arrow.append(arrow[0])
	bar.draw_polyline(arrow, EDGE, 1.5, true)
	var room := Rect2(Vector2(0.0, 36.0), BAR)
	bar.draw_style_box(_pill(TROUGH, 0), room)
	room.size.x = maxf(BAR.x * minf(share / FULL_BAR, 1.0), BAR.y)
	if better:
		bar.draw_style_box(_pill(EDGE, 0), room.grow(1.5))
	bar.draw_style_box(_pill(tint, 0 if better else 2), room)


func _pill(tint: Color, hollow: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.draw_center = hollow == 0
	box.border_color = tint
	box.set_border_width_all(hollow)
	box.set_corner_radius_all(int(BAR.y * 0.5))
	return box


func _line(slot: Control, words: String, role: StringName, room: Rect2, side: int) -> Label:
	var made := Label.new()
	made.text = words
	made.theme_type_variation = role
	made.horizontal_alignment = side as HorizontalAlignment
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.position = room.position
	made.size = room.size
	slot.add_child(made)
	return made


func _draw_ring() -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_corner_radius_all(46)
	box.set_border_width_all(5)
	box.border_color = GOAL
	box.anti_aliasing_size = 1.5
	var left := _at * (CARD.x + 30.0)
	_ring.draw_style_box(box, Rect2(Vector2(left, 0.0), CARD).grow(5.0))


func _make_title() -> void:
	_title.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var edge := MarginContainer.new()
	for side: String in ["left", "right"]:
		edge.add_theme_constant_override("margin_" + side, 32)
	for side: String in ["top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 10)
	var words := Label.new()
	words.text = "Ta portée est née. Qui prend la suite ?"
	words.theme_type_variation = &"CardTitle"
	edge.add_child(words)
	_title.add_child(edge)
	_float(_title)


## Les deux gestes, dans une pastille : choisir, garder.
func _make_keys() -> void:
	var keep: Array[Keycap] = [
		Keycap.new(&"key", Bindings.key_name("creature_act")),
		Keycap.new(&"pad", Bindings.pad_name("creature_act")),
	]
	var look: Array[Keycap] = [
		Keycap.new(&"key", "←"), Keycap.new(&"key", "→"), Keycap.new(&"pad", "L")
	]
	var groups: Array = [[look, "Comparer"], [keep, "Garder"]]
	var font := Fonts.face(&"Detail")
	const HIGH := 56.0
	var left := 26.0
	for group: Array in groups:
		for cap: Keycap in group[0]:
			cap.position = Vector2(left, (HIGH - Keycap.HIGH) * 0.5)
			left += cap.width + 8.0
			_keys.add_child(cap)
		var wide := font.get_string_size(group[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 8.0
		_line(_keys, group[1], &"Detail", Rect2(left + 4.0, 0.0, wide, HIGH), 0)
		left += wide + 34.0
	_keys.size = Vector2(left - 8.0, HIGH)
	_float(_keys)


## Posé à la main dans le même verre, hors de la rangée des cartes.
func _float(part: Control) -> void:
	var holder := Node2D.new()
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Le thème ne traverse pas un `Node2D`.
	part.theme = THEME
	add_child(holder)
	holder.add_child(part)
	_body.follow(part, 28.0, 4.0)
