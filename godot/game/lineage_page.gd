extends "res://ui/colony.gd"
## La page d'une lignée, avant de laisser sa place : son premier corps, le dernier, ses jours, son
## lieu (spec 039). Elle ne montre que ce que la partie contient et ne touche à aucun fichier.
## Ce qui manque ou ne se lit plus n'est pas montré ; la place se laisse quand même.

signal left_alone
signal turned_back

const LifeCards := preload("res://game/life_cards.gd")
const BodyPortrait := preload("res://game/body_portrait.gd")
const LivingCell := preload("res://editor/living_cell.gd")
const TierLens := preload("res://ui/tier_lens.gd")
const OpenWorld := preload("res://world/open_world.gd")
const Robe := preload("res://editor/trame_robe.gd")
const Sites := preload("res://globe/sites.gd")
const TramePassage := preload("res://game/trame_passage.gd")

const LEAVE := "Laisser vivre sans toi"
const BACK := "Retour"
const FIRST_BODY := "Ton premier corps"
const LAST_BODY := "Ton dernier corps"
const SAME_BODY := "Ton corps n'a pas changé"
const CELL := "Ta cellule"
const NO_BODY := "Ton corps ne peut plus être montré."
const SOON := "Ton corps se prépare."
const NO_CELL := "Ta cellule ne se lit plus."
const AFTER := "Une autre lignée va naître.\nTu ne pourras plus reprendre celle-ci."
const BUSY := "Cette partie est ouverte ailleurs. Ferme l'autre fenêtre du jeu avant de continuer."

const PORTRAIT := 460.0
const SLOT_HEIGHT := 388.0
const CAPTION_HEIGHT := 48.0
## Assez pour les trois lignes du bouton.
const BUTTON_HEIGHT := 112.0
## « Retour » seul, comme sur les autres écrans.
const BACK_HEIGHT := 60.0
const CELL_PX := 110.0
## La lumière derrière la cellule, comme sous un microscope : elle est faite pour être traversée.
const LAMP := Color(0.9, 0.97, 0.93, 0.8)
const WIDE_ONE := 720.0
const GAP := 22
## Verre assez dense pour l'encre sombre : contraste calculé de 5 au moins devant un fond noir.
const DENSITY := 0.66
## Le cadre glisse vers le cadre commun quand le second corps arrive, en secondes.
const GLIDE := 0.3

var _portraits: Array[BodyPortrait] = []
var _pictures: Array[Sprite2D] = []
## Ce que la carte dit tant que son corps n'est pas là.
var _notes: Array[Label] = []
## Combien de corps le cadre tient ; d'où il part, où il va et où il en est (angle, recul, sol).
var _framed := 0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _view := Vector3.ZERO
var _moved := 0.0


## Ce que la page peut dire de `life` (une vie du monde ouvert, une partie de rive ou de cellule),
## quoi qu'elle contienne : `bodies` ([mot, recette] du premier au dernier), `cell`, `lines`.
static func told(life: Dictionary) -> Dictionary:
	var age := str(life.get("age", ""))
	var out := {"bodies": [], "cell": PackedByteArray(), "lines": [], "missing": ""}
	if age in ["busy", "newer"]:
		return out
	if age == "cell":
		out["cell"] = _bytes(life.get("recipe"))
		var tier := _count(life.get("tier"), 0)
		if tier >= 0:
			out["lines"].append("Palier %s" % TierLens.numeral(tier))
	else:
		out["bodies"] = _bodies(_bytes(life.get("born")), _bytes(life.get("body")))
		if out["bodies"].is_empty():
			out["missing"] = NO_BODY
		var day := _count(life.get("day"), 1)
		if day > 0:
			var words := "Tes jours : %d" if age == OpenWorld.AGE else "Tes jours sur la rive : %d"
			out["lines"].append(words % day)
	for site: Dictionary in Sites.ALL:
		if str(site["id"]) == str(life.get("site", "")):
			out["lines"].append("Ton lieu : %s" % site["name"])
	return out


static func _bodies(first: PackedByteArray, last: PackedByteArray) -> Array:
	var has_first := BodyPortrait.can_show(first)
	if has_first and first == last:
		return [[SAME_BODY, first]]
	var found := []
	if has_first:
		found.append([FIRST_BODY, first])
	if BodyPortrait.can_show(last):
		found.append([LAST_BODY, last])
	return found


## Une recette gardée en texte ; vide si ce n'en est pas une. Le moteur écrirait une erreur.
static func _bytes(kept: Variant) -> PackedByteArray:
	if kept is not String or kept.is_empty() or kept.length() % 4 != 0:
		return PackedByteArray()
	var shape := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	return Marshalls.base64_to_raw(kept) if shape.search(kept) != null else PackedByteArray()


## Un nombre de jours ou un palier ; -1 si la partie ne le dit pas. Le JSON rend des flottants.
static func _count(kept: Variant, least: int) -> int:
	var number: bool = kept is float or kept is int
	return int(kept) if number and kept >= least and kept < 1000000 else -1


## `world` : l'eau du menu, qui dessine les cellules.
func _init(title: String, life: Dictionary, world: Node) -> void:
	var known := told(life)
	var bodies: Array = known["bodies"]
	super(maxf(WIDE_ONE, bodies.size() * PORTRAIT + (bodies.size() - 1) * GAP))
	add_title(title)
	if not bodies.is_empty():
		_add_bodies(bodies, _coat(life))
	elif life.get("age", "") == "cell":
		if not _add_cell(known["cell"], world):
			known["missing"] = NO_CELL
	var why := {"busy": BUSY, "newer": LifeCards.NEWER}
	_add_words(known, why.get(life.get("age", ""), ""))
	_add_buttons(life.get("age", "") != "newer")


func _ready() -> void:
	super()
	steady(DENSITY)
	for portrait in _portraits:
		get_tree().root.add_child(portrait)
	_pause()
	visibility_changed.connect(_pause)


func _exit_tree() -> void:
	for portrait in _portraits:
		if is_instance_valid(portrait):
			portrait.let_go()
	_portraits.clear()


func _process(delta: float) -> void:
	for i in range(_portraits.size() - 1, -1, -1):
		if _portraits[i].has_failed():
			_give_up(i)
	var there := _portraits.filter(func(p: BodyPortrait) -> bool: return p.is_ready())
	if there.is_empty():
		return
	if there.size() > _framed:
		# Le premier prend sa place d'un coup : on ne le voit pas encore.
		_moved = 1.0 if _framed == 0 or Membrane.reduced else 0.0
		_framed = there.size()
		_from = _view
		_to = _common(there)
		_show_from(there)
	elif _moved < 1.0:
		_moved = minf(_moved + delta / GLIDE, 1.0)
		_show_from(there)
	for i in _portraits.size():
		# Le second attend que le cadre lui ait fait sa place.
		if not _portraits[i].is_ready() or (_moved < 1.0 and _notes[i].visible):
			continue
		_notes[i].hide()
		var step := 1.0 if Membrane.reduced else delta / 0.2
		_pictures[i].modulate.a = minf(_pictures[i].modulate.a + step, 1.0)


## Un corps que ce jeu ne sait pas bâtir le dit dans sa carte ; l'autre se montre quand même.
func _give_up(i: int) -> void:
	_notes[i].text = NO_BODY
	_pictures[i].queue_free()
	_portraits[i].let_go()
	for list: Array in [_notes, _pictures, _portraits]:
		list.remove_at(i)


## Même angle, même échelle et même sol : un corps qui a grandi se voit. Le plus grand fixe le
## cadre, rendu en angle, recul et sol.
func _common(there: Array[BodyPortrait]) -> Vector3:
	BodyPortrait.agree(there)
	var far := 0.0
	for portrait in there:
		far = maxf(far, portrait.need())
	var ground := 0.0
	# Une ombre coupée fait monter les corps, puis reculer s'ils n'ont plus de place en haut.
	for step in 30:
		var room := Vector2(-INF, INF)
		ground = 0.0
		for portrait in there:
			ground = maxf(ground, portrait.height(far))
			var own := portrait.grounds(far)
			room = Vector2(maxf(room.x, own.x), minf(room.y, own.y))
		if room.x <= room.y:
			ground = minf(ground, room.y)
			break
		far *= 1.02
	return Vector3(there[0].facing, far, ground)


func _show_from(there: Array[BodyPortrait]) -> void:
	_view = _from.lerp(_to, smoothstep(0.0, 1.0, _moved))
	for portrait in there:
		portrait.face(_view.x)
		portrait.frame(_view.y, _view.z)


## Rien ne se dessine derrière un autre écran.
func _pause() -> void:
	for portrait in _portraits:
		portrait.shown = visible


## La robe de la partie, la même pour tous ses corps, comme en jeu.
static func _coat(life: Dictionary) -> Dictionary:
	return TramePassage.coat_of(_bytes(life.get("cell")), Robe.of(life))


func _add_bodies(bodies: Array, coat: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	add_child(row)
	var wide := (custom_minimum_size.x - (bodies.size() - 1) * GAP) / bodies.size()
	var room := Vector2i(roundi(wide), roundi(SLOT_HEIGHT - CAPTION_HEIGHT))
	for body: Array in bodies:
		var slot := _add_slot(row, body[0])
		var portrait := BodyPortrait.new(body[1], coat.duplicate(true), room)
		_portraits.append(portrait)
		# Un `Sprite2D` : l'encre adaptative ne touche que les `Control`.
		var picture := Sprite2D.new()
		picture.texture = portrait.get_texture()
		picture.scale = Vector2.ONE / BodyPortrait.SHARP
		picture.modulate.a = 0.0
		slot.add_child(picture)
		slot.resized.connect(_center.bind(picture, slot))
		_pictures.append(picture)
		var note := _line(SOON, &"Value")
		slot.add_child(note)
		note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		note.offset_bottom = -CAPTION_HEIGHT
		_notes.append(note)


func _add_cell(recipe: PackedByteArray, world: Node) -> bool:
	if world == null or world.source().call("cell_traits", recipe, CELL_PX).is_empty():
		return false
	# Elle remplit sa carte comme un corps.
	var shape := _reach_of(recipe, world.source())
	var room := Vector2(custom_minimum_size.x, SLOT_HEIGHT - CAPTION_HEIGHT) * BodyPortrait.FILL
	var slot := _add_slot(self, CELL)
	var stage := Node2D.new()
	slot.add_child(stage)
	slot.move_child(stage, 0)
	slot.resized.connect(_center.bind(stage, slot))
	stage.add_child(_lamp(room.y))
	var cell := LivingCell.new(world)
	cell.radius = minf(room.x / shape.size.x, room.y / shape.size.y)
	cell.position = -shape.get_center() * cell.radius
	stage.add_child(cell)
	cell.show_recipe(recipe)
	return true


## Ce qu'une cellule couvre pour un rayon de 1, l'avant en haut, cils compris (`cell.gdshader`).
static func _reach_of(recipe: PackedByteArray, source: Object) -> Rect2:
	var shape := Rect2()
	for point: Vector2 in source.call("cell_outline", recipe, 64):
		shape = shape.expand(point.rotated(-PI * 0.5))
	var beaters: Array = source.call("cell_organelles", recipe).filter(
		func(part: Dictionary) -> bool: return part["kind"] == 0
	)
	# Un seul battant est un long fouet, plusieurs sont des franges.
	var tip := Vector2(1.22, 0.3) if beaters.size() == 1 else Vector2(0.93, 0.6)
	for part: Dictionary in beaters:
		for side: float in [-1.0, 1.0]:
			var lash: Vector2 = (tip * Vector2(1.0, side)).rotated(part["angle"]) * part["size"]
			shape = shape.expand((part["pos"] + lash).rotated(-PI * 0.5))
	return shape


func _lamp(high: float) -> Sprite2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([LAMP, Color(LAMP, LAMP.a * 0.8), Color(LAMP, 0.0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 256
	disc.height = 256
	var lamp := Sprite2D.new()
	lamp.texture = disc
	# Plus large que la cellule, sans atteindre le bord de la carte.
	lamp.scale = Vector2(1.7, 1.15) * high / 256.0
	return lamp


func _center(what: Node2D, slot: Control) -> void:
	what.position = Vector2(slot.size.x, SLOT_HEIGHT - CAPTION_HEIGHT) * 0.5


func _add_slot(within: Container, words: String) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size.y = SLOT_HEIGHT
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_vesicle(slot, within, 90.0)
	var caption := _line(words, &"Value")
	slot.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -CAPTION_HEIGHT
	caption.offset_bottom = -10.0
	return slot


## Le panneau n'existe que s'il a quelque chose à dire.
func _add_words(known: Dictionary, last: String) -> void:
	if known["missing"].is_empty() and known["lines"].is_empty() and last.is_empty():
		return
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 34)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_vesicle(margin)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 6)
	margin.add_child(lines)
	if not known["missing"].is_empty():
		lines.add_child(_line(known["missing"], &"Value"))
	for words: String in known["lines"]:
		lines.add_child(_line(words, &"Value"))
	if not last.is_empty():
		var note := _line(last, &"Detail")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(note)


func _line(words: String, role: StringName) -> Label:
	var made := Label.new()
	made.text = words
	made.theme_type_variation = role
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Côte à côte ; le focus part sur « Retour » : laisser sa lignée demande un geste de plus, et son
## bouton dit ce qu'il coûte. Une partie d'une version plus récente ne se laisse pas.
func _add_buttons(can_leave: bool) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", GAP)
	add_child(row)
	var high := BUTTON_HEIGHT if can_leave else BACK_HEIGHT
	var back := add_button(VesicleButton.new(BACK, &"back", high), row)
	back.custom_minimum_size.x = 230.0
	back.pressed.connect(func() -> void: turned_back.emit())
	focus_first(back)
	if not can_leave:
		return
	var leave := add_button(VesicleButton.new(LEAVE, &"seed", BUTTON_HEIGHT), row)
	leave.add_detail(AFTER)
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave.pressed.connect(func() -> void: left_alone.emit())
