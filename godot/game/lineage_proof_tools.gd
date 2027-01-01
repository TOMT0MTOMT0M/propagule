extends SceneTree
## Ce que les preuves des lignées partagent : écrire des parties d'essai, lire l'écran, appuyer.

const SaveFile := preload("res://game/save_file.gd")
const OpenDoor := preload("res://game/open_door.gd")
const OpenWorld := preload("res://world/open_world.gd")
const Lineages := preload("res://editor/lineages.gd")
const LineagePick := preload("res://game/lineage_pick.gd")
const PATIENCE := 120.0
const DARTER := "user://partie-darter.sav"
const GLEANER := "user://partie-gleaner.sav"
const HOARDER := "user://partie-hoarder.sav"

var _bad := 0
var _count := 0
var _first := PackedByteArray()
var _last := PackedByteArray()
var _picked := []

# --- Les parties ---


func _pack(recipe: PackedByteArray) -> String:
	return SaveFile.pack(recipe)


func _cell(other := {}) -> Dictionary:
	var made := {"age": "cell", "seed": "5", "site": "brine", "tier": 4, "temper": 1}
	made["recipe"] = _pack(Lineages.recipe("darter"))
	return made.merged(other, true)


func _life(other := {}) -> Dictionary:
	var made := {"age": "world", "version": OpenWorld.SAVE_VERSION, "seed": "5", "site": "brine"}
	made.merge({"planet": OpenWorld.planet(), "cell": _pack(Lineages.recipe("darter"))})
	made.merge({"born": _pack(_first), "body": _pack(_last), "trame": {"robe": {"tint": 2}}})
	made.merge({"x_mm": 1, "y_mm": 2, "heading": 0.5, "life": "AAAA", "day": 12, "temper": 1})
	return made.merged(other, true)


func _lay_all() -> void:
	_clean()
	for slot: String in [DARTER, GLEANER, HOARDER]:
		_write(_life(), slot)


## La cellule, puis la vie à côté. `clear` : sans copie d'avant.
func _write(life: Dictionary, slot: String, clear := true) -> void:
	if clear:
		_forget(slot)
	SaveFile.new(slot).write(_cell())
	var good := OpenWorld.book(OpenDoor.beside(slot)).write(life)
	if not good:
		_check("the trial life is written", false)


## Un fichier juste, tel qu'un autre format ou une autre version du jeu l'écrirait.
func _lay_raw(path: String, format: int, data: Dictionary) -> void:
	var body := JSON.stringify(data)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("propagule %d %s\n%s" % [format, body.sha256_text(), body])
	file.close()


func _forget(slot: String) -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with(slot.get_file()):
			DirAccess.remove_absolute("user://" + name)


func _clean() -> void:
	_forget("user://partie")


func _halve(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, bytes.size() / 2))
	file.close()


## Toutes les parties, à l'octet.
func _all() -> Dictionary:
	var found := {}
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("partie"):
			found[name] = FileAccess.get_file_as_bytes("user://" + name)
	return found


# --- L'écran et les mains ---


func _screen() -> StringName:
	var ui: Variant = current_scene.get("_ui") if current_scene != null else null
	return ui.screen if ui != null else &""


func _pick() -> LineagePick:
	for child in current_scene._ui.root().get_children():
		if child is LineagePick and not child.is_queued_for_deletion() and not child._leaving:
			return child
	return null


func _paces() -> bool:
	return _pick() != null and _pick()._paces != null


func _cards() -> bool:
	return _pick()._cards.all(func(card: Control) -> bool: return card.visible)


func _is_gone(what: Variant) -> bool:
	return not is_instance_valid(what)


func _open_cards() -> void:
	await _focus("", "Nouvelle lignée")
	await _tap(KEY_ENTER)
	await _wait(0.3)
	_picked.clear()
	if _pick() == null:
		_check("the lineages are open", false)
		return
	_pick().picked.connect(
		func(id: String, resume: bool, temper: int) -> void: _picked.append([id, resume, temper])
	)
	await _settle()


## Du menu à la page d'une lignée.
func _open(id: String) -> void:
	await _open_cards()
	await _focus(id, "Recommencer")
	await _tap(KEY_ENTER)
	_check("the page of %s" % id, _pick() != null and _pick()._page != null)
	await _settle()


## Le focus sur un bouton, sans les flèches : la page et ses pas, eux, se jouent aux touches.
func _focus(id: String, words: String) -> void:
	var where: Node = root
	if not id.is_empty():
		var number := Lineages.ALL.find_custom(func(e: Dictionary) -> bool: return e["id"] == id)
		where = _pick()._cards[number]
	for button: Button in where.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == words:
			button.grab_focus()
			await process_frame
			return
	_check("a button named %s" % words, false)


## Du titre à la première ligne, comme d'une ligne à l'autre, d'une ligne de base à la suivante.
func _even_lines(lines: Control) -> bool:
	var title: Label = lines.get_child(0)
	var small: Label = lines.get_child(1)
	var face := small.get_theme_font("font")
	var px := small.get_theme_font_size("font_size")
	var tall := title.get_theme_font("font").get_ascent(title.get_theme_font_size("font_size"))
	var first := small.position.y + face.get_ascent(px) - title.position.y - tall
	var next := face.get_height(px) + small.get_theme_constant("line_spacing")
	print("LINEAGE: button lines %.1f then %.1f px" % [first, next])
	return small.get_line_count() == 2 and absf(first - next) <= 1.0


## Le nom d'un bouton, qu'il ait une seconde ligne ou non.
func _named(button: Button) -> String:
	if not button.text.is_empty():
		return button.text
	return (button.find_children("*", "Label", true, false)[0] as Label).text


## Encore au menu, et rien ne s'y lance.
func _still_home() -> bool:
	return current_scene._world == null and not current_scene._changing


## Plus aucun écran de lignées ne finit de partir.
func _nobody_leaves() -> bool:
	return not current_scene._ui.root().get_children().any(
		func(c: Node) -> bool: return c is LineagePick
	)


## La cellule prend en haut la part de la carte que prend un corps.
func _cell_fills() -> bool:
	var page: Script = _pick()._page.get_script()
	var cell: Node = (
		_pick()._page.find_children("*", "MultiMeshInstance2D", true, false)[0].get_parent()
	)
	var ends := PackedFloat32Array()
	for point: Vector2 in cell._world.source().call("cell_outline", Lineages.recipe("darter"), 64):
		ends.append(point.x * cell.radius)
	ends.sort()
	var share: float = (ends[-1] - ends[0]) / (page.SLOT_HEIGHT - page.CAPTION_HEIGHT)
	print(
		"LINEAGE: the cell takes %d %% of its card, radius %.0f px" % [share * 100.0, cell.radius]
	)
	return share > 0.65 and share < 0.9


## Les cils les plus bas, le balancement compris, s'arrêtent avant le haut du mot.
func _lashes_are_clear() -> bool:
	var page: Script = _pick()._page.get_script()
	var cell: Node2D = (
		_pick()._page.find_children("*", "MultiMeshInstance2D", true, false)[0].get_parent()
	)
	var low := 0.0
	for part: Dictionary in cell._world.source().call("cell_organelles", Lineages.recipe("darter")):
		if part["kind"] == 0:
			# L'avant est en haut : vers le bas, c'est l'arrière. 0,97 : aucun cil ne va plus loin.
			var tip: Vector2 = part["pos"] + Vector2.from_angle(part["angle"]) * part["size"] * 0.97
			low = maxf(low, -tip.x)
	var middle: float = (page.SLOT_HEIGHT - page.CAPTION_HEIGHT) * 0.5
	var foot: float = middle + cell.position.y + low * cell.radius * 1.012 + 4.0
	print("LINEAGE: lashes down to %.0f px, the name from %.0f px" % [foot, middle * 2.0])
	return low > 0.0 and foot < middle * 2.0


func _reads(words: String) -> bool:
	for label: Label in _pick()._page.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.begins_with(words):
			return true
	return false


func _says(lines: Array) -> void:
	for words: String in lines:
		_check("it says: %s" % words, _reads(words))


func _tap(code: Key) -> void:
	for down: bool in [true, false]:
		_send(code, down)
		await process_frame
		await process_frame


## Un double appui : tout dans le même souffle.
func _twice(code: Key) -> void:
	for i in 2:
		await _tap(code)


func _send(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _pad(code: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
		await process_frame


## Échap jusqu'au menu.
func _escape_all() -> void:
	for i in 4:
		if _screen() == &"home":
			break
		await _tap(KEY_ESCAPE)
		await _wait(0.1)
	await _wait(0.3)
	await _until(_nobody_leaves)
	_check("the menu again", _screen() == &"home")


## Les boutons du nouvel écran répondent : le calme se compte en images, plus lentes sans carte.
func _settle() -> void:
	await _wait(0.1)
	await _until(func() -> bool: return _pick() == null or _pick()._calm >= LineagePick.CALM)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable) -> void:
	var since := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
			_check("in time", false)
			return
		await process_frame


func _check(what: String, good: bool) -> void:
	_count += 1
	if not good:
		_bad += 1
	if not good or OS.get_cmdline_user_args().has("--say"):
		print("LINEAGE: %s: %s" % [what, "yes" if good else "NO"])
