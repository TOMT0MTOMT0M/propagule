extends "res://locomotion/species_shot.gd"
## Planche des portées : l'héritière de chaque famille et ses trois petits, vraie peau, lumière du
## jour de la rive, de trois quarts arrière. Même caméra pour tous : les tailles se comparent.
## `godot --path godot --fixed-fps 60 res://locomotion/litter_shot.tscn -- --fauna=<dossier>
## --out=<dossier> [--hour=15] [--quality=2]` ; le dossier vient de l'exemple Rust `litter_board`.
## Rend `portees-<graine>.jpg` : une ligne par famille, la mère à gauche ; case noire, pas de petit.
## Chaque corps est posé seul, au même point : voir `_ready` de `species_shot.gd`.

const Brood := preload("res://shore/brood_view.gd")
const FAMILIES: Array[String] = ["Éventail", "Dalle", "Échasses", "Chapelet"]
const COLUMNS := 4
const TILE := Vector2i(960, 720)

var _tiles := {}
## Graine -> planche.
var _boards := {}
var _left := 0
var _words := Label.new()


func _grow_fauna(folder: String, data: Dictionary) -> Dictionary:
	var out := {}
	for tile: Dictionary in data["tiles"]:
		# Le même cadre que le banc des espèces.
		var reach := maxf(float(tile["length_mm"]), float(tile["height_mm"]) * 1.7) / 1000.0
		_need = maxf(_need, reach * 1.25)
		var family := int(tile["row"])
		var look := _look(3 + family, CreatureBody.heir_size(family))
		look["heritage"] = {"beater": 1.0, "retort": 1.0, "garner": 1.0, "ember": 1.0}
		var body := Creature.new()
		body.species_seed = 11
		var recipe := FileAccess.get_file_as_bytes("%s/%s" % [folder, tile["recipe"]])
		if not body.grow(recipe, look):
			continue
		var title := str(tile["recipe"]).get_basename()
		_tiles[title] = tile
		out[title] = body
		for seed_id: float in tile["boards"]:
			if not _boards.has(int(seed_id)):
				_boards[int(seed_id)] = Image.create_empty(
					TILE.x * COLUMNS, TILE.y * FAMILIES.size(), false, Image.FORMAT_RGB8
				)
	_left = out.size()
	_words.add_theme_font_size_override("font_size", 40)
	_words.add_theme_color_override("font_color", Color.WHITE)
	_words.add_theme_color_override("font_outline_color", Color.BLACK)
	_words.add_theme_constant_override("outline_size", 10)
	# Dans la bande 4/3 gardée au milieu de l'image.
	_words.position = Vector2(270.0, 30.0)
	var layer := CanvasLayer.new()
	layer.add_child(_words)
	add_child(layer)
	return out


func _portray(title: String, body: Creature, heading: float) -> void:
	add_child(body)
	body.setup(_spot, heading + PI)
	player = body
	body.set_rain(0.0)
	body.set_cold(0.0)
	# Le temps que les voiles se referment.
	for i in 120:
		_step(body)
		await get_tree().process_frame
	for part: VisualInstance3D in body.find_children("*", "VisualInstance3D", true, false):
		part.layers = STUDIO
	var tile: Dictionary = _tiles[title]
	_words.text = _caption(tile)
	await _wait(20)
	await RenderingServer.frame_post_draw
	_paste(tile, get_viewport().get_texture().get_image())
	print("LITTER: %s %s" % [title, _words.text.replace("\n", ", ")])
	player = null
	remove_child(body)
	body.queue_free()
	_left -= 1
	if _left == 0:
		_deliver()


func _caption(tile: Dictionary) -> String:
	var weight := ("%.1f kg" % (float(tile["mass_g"]) / 1000.0)).replace(".", ",")
	var nature := int(tile["nature"])
	if nature < 0:
		return "%s, la mère\n%s" % [FAMILIES[int(tile["row"])], weight]
	var told := "%s : %s" % [Brood.NATURES[nature], _share(tile, "measure", "gain_pm")]
	if float(tile["cost_pm"]) < -10.0:
		told += "\n%s" % _share(tile, "cost_measure", "cost_pm")
	return "%s\n%s, %d crans" % [told, weight, int(tile["notch"])]


func _share(tile: Dictionary, measure: String, share: String) -> String:
	var word: String = Brood.MEASURES[int(tile[measure])][0]
	return "%s %+d %%" % [word, roundi(float(tile[share]) / 10.0)]


func _paste(tile: Dictionary, view: Image) -> void:
	var band := Vector2i(view.get_height() * TILE.x / TILE.y, view.get_height())
	var picture := view.get_region(Rect2i(Vector2i((view.get_width() - band.x) / 2, 0), band))
	picture.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
	picture.convert(Image.FORMAT_RGB8)
	var at := Vector2i(int(tile["column"]), int(tile["row"])) * TILE
	for seed_id: float in tile["boards"]:
		(_boards[int(seed_id)] as Image).blit_rect(picture, Rect2i(Vector2i.ZERO, TILE), at)


func _deliver() -> void:
	for seed_id: int in _boards:
		var path := "%s/portees-%d.jpg" % [options["out"], seed_id]
		if (_boards[seed_id] as Image).save_jpg(path, 0.94) == OK:
			print("LITTER: PASS %s" % path)
		else:
			push_error("LITTER: cannot write %s" % path)
