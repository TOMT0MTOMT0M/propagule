extends HBoxContainer
## Onglet Carte : la planète de la partie à plat, avec les teintes du satellite. Un clic y pose le
## joueur ; « Aller au sol » et « Aller au biome » cherchent l'endroit le plus proche. Les données
## viennent de `PlanetMap` (pont Rust), le sol vrai de `soil.gd` une fois le morceau chargé.

const Tints := preload("res://satellite/tints.gd")
const Soil := preload("res://world/soil.gd")
const Sites := preload("res://globe/sites.gd")
const SHADER := preload("res://world/debug/debug_map.gdshader")

const CELLS := Vector2i(1344, 672)
const CELL := 48.0
const TURN := 64512.0
const DEPTH := 32256.0
const BIOMES: Array[String] = [
	"glace",
	"toundra",
	"taïga",
	"forêt tempérée",
	"forêt humide",
	"prairie",
	"maquis",
	"savane",
	"désert",
	"marais",
	"littoral",
	"volcan",
]
## Dans l'ordre de `soil.gd`.
const SOILS: Array[String] = [
	"sous l'eau",
	"sable sec",
	"sable mouillé",
	"boue",
	"galets",
	"gravier",
	"roche",
	"mousse",
	"litière",
	"terre nue",
	"herbe",
	"terre craquelée",
	"cendre",
	"neige",
	"glace (sol)",
	"laisse de mer",
]
## Ces sols ont un numéro mais le monde ne les dessine pas encore (`soil.gd`).
const NOT_DRAWN: Array[int] = [Soil.GRAVEL, Soil.CRACKED_EARTH, Soil.ASH, Soil.SNOW, Soil.ICE]
## Recherche d'un sol : rayon autour du joueur, puis autour de chaque lieu probable (m), et nombre
## de lieux essayés au plus.
const NEAR := 500.0
const TRIES := 5
const APART := 700.0
const MOST_ZOOM := 24.0

var _menu: CanvasLayer
var _map: Object
var _climate := PackedByteArray()
var _ground := PackedByteArray()
var _relief := PackedByteArray()
var _ready_map := false
var _sites: Array[Dictionary] = []

var _view := Control.new()
var _picture := ColorRect.new()
var _marks := Control.new()
var _matter := ShaderMaterial.new()
var _hover := Label.new()
var _from := Vector2.ZERO
var _zoom := 1.0
var _dragging := false
var _mouse := Vector2.ZERO


func _init(menu: CanvasLayer) -> void:
	_menu = menu


func _ready() -> void:
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	var frame := AspectRatioContainer.new()
	frame.ratio = 2.0
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(frame)
	_view.clip_contents = true
	frame.add_child(_view)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.material = _matter
	_picture.color = Color(0.1, 0.1, 0.1)
	_view.add_child(_picture)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_view.add_child(_marks)
	_view.gui_input.connect(_on_view_input)
	_hover.text = "Calcul de la carte..."
	left.add_child(_hover)
	_build_lists()
	_map = ClassDB.instantiate("PlanetMap")
	_map.call("configure", _menu.world._seed)


func _build_lists() -> void:
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 250
	add_child(side)
	_heading(side, "Aller au sol...")
	var soils := ItemList.new()
	soils.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(soils)
	for kind in SOILS.size():
		soils.add_item(SOILS[kind] + (" (pas dessiné)" if kind in NOT_DRAWN else ""))
		if kind in NOT_DRAWN:
			soils.set_item_disabled(kind, true)
			soils.set_item_selectable(kind, false)
	soils.item_clicked.connect(
		func(kind: int, _at: Vector2, button: int) -> void:
			if button == MOUSE_BUTTON_LEFT and not kind in NOT_DRAWN:
				go_to_soil(kind)
	)
	_heading(side, "Aller au biome...")
	var biomes := ItemList.new()
	biomes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(biomes)
	for name_biome in BIOMES:
		biomes.add_item(name_biome)
	biomes.item_clicked.connect(
		func(kind: int, _at: Vector2, button: int) -> void:
			if button == MOUSE_BUTTON_LEFT:
				go_to_biome(kind)
	)
	_heading(side, "Lieux de naissance")
	var sites := OptionButton.new()
	sites.name = "Sites"
	sites.add_item("choisir...")
	side.add_child(sites)
	sites.item_selected.connect(
		func(row: int) -> void:
			if row > 0:
				var site: Dictionary = _sites[row - 1]
				_menu.go(site["at"], site["name"])
				sites.select(0)
	)
	var help := Label.new()
	help.text = "Clic : y aller\nMolette : zoom\nClic droit glissé : déplacer"
	side.add_child(help)


func _heading(into: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	into.add_child(label)


func _process(_delta: float) -> void:
	if not _ready_map:
		if not _map.call("is_ready"):
			return
		_load_map()
	if is_visible_in_tree():
		_marks.queue_redraw()
		_hover.text = _told(_mouse)


func _load_map() -> void:
	_ready_map = true
	var altitude: PackedByteArray = _map.call("overview", 0)
	_climate = _map.call("overview", 1)
	_ground = _map.call("overview", 2)
	_relief = _map.call("overview", 4)
	var tints := Tints.make(_climate, _ground)
	_matter.shader = SHADER
	_matter.set_shader_parameter("soil_tint", tints.get("tint_soil"))
	_matter.set_shader_parameter("leaf_tint", tints.get("tint_leaf"))
	_matter.set_shader_parameter("growth_tint", tints.get("tint_growth"))
	_matter.set_shader_parameter("ground_map", _texture(_ground, Image.FORMAT_RGBA8))
	_matter.set_shader_parameter("height_map", _texture(altitude, Image.FORMAT_RF))
	var list: OptionButton = find_child("Sites", true, false)
	var names := {}
	for site: Dictionary in Sites.ALL:
		names[site["id"]] = site["name"]
	for place: Dictionary in _map.call("birthplaces"):
		var at: Vector2i = place["at"]
		var told := {"at": Vector2(at) / 1000.0, "name": names.get(place["id"], "Lieu caché")}
		_sites.append(told)
		list.add_item("%d. %s" % [_sites.size(), told["name"]])
	print("DEBUG: map ready, %d birthplaces" % _sites.size())


func _texture(data: PackedByteArray, format: Image.Format) -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(CELLS.x, CELLS.y, false, format, data)
	)


# --- Lectures ----------------------------------------------------------------------------------


func _cell(at: Vector2) -> int:
	var column := posmod(floori(at.x / CELL), CELLS.x)
	return clampi(floori(at.y / CELL), 0, CELLS.y - 1) * CELLS.x + column


func _middle(cell: int) -> Vector2:
	return (Vector2(cell % CELLS.x, cell / CELLS.x) + Vector2.ONE * 0.5) * CELL


## « mer », « lac », « rivière » ou « » à terre.
func _water(cell: int) -> String:
	return ["", "mer", "lac", "rivière"][_ground[cell * 4]]


func biome_at(at: Vector2) -> String:
	if not _ready_map:
		return "?"
	var cell := _cell(at)
	var water := _water(cell)
	return BIOMES[mini(_climate[cell * 4 + 3], 11)] + ("" if water.is_empty() else " (%s)" % water)


func latlon(at: Vector2) -> String:
	if not _ready_map:
		return ""
	var spot: Vector2 = _map.call("lonlat", roundi(at.x * 1000.0), roundi(at.y * 1000.0))
	return (
		"%.3f° %s  %.3f° %s"
		% [
			absf(spot.y),
			"N" if spot.y >= 0.0 else "S",
			absf(spot.x),
			"E" if spot.x >= 0.0 else "O",
		]
	)


## Place du joueur sur la carte (m), dans un tour.
func _me() -> Vector2:
	var place: Vector2i = _menu.world.place_mm()
	return Vector2(fposmod(place.x / 1000.0, TURN), place.y / 1000.0)


# --- La vue ------------------------------------------------------------------------------------


func _world_at(point: Vector2) -> Vector2:
	var part := _from + point / _view.size / _zoom
	return Vector2(fposmod(part.x, 1.0) * TURN, clampf(part.y, 0.0, 0.9999) * DEPTH)


func _on_screen(at: Vector2) -> Vector2:
	var part := at / Vector2(TURN, DEPTH) - _from
	part.x = fposmod(part.x, 1.0)
	return part * _zoom * _view.size


func _on_view_input(event: InputEvent) -> void:
	if not _ready_map:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _dragging:
			_from -= event.relative / _view.size / _zoom
			_show_view()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
		elif not event.pressed:
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var at := _world_at(event.position)
			_menu.go(at, "%s, %s" % [biome_at(at), latlon(at)])
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_on(event.position, 1.4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_on(event.position, 1.0 / 1.4)


func _zoom_on(point: Vector2, by: float) -> void:
	var under := _from + point / _view.size / _zoom
	_zoom = clampf(_zoom * by, 1.0, MOST_ZOOM)
	_from = under - point / _view.size / _zoom
	_show_view()


## Zoom centré sur le joueur.
func focus(zoom: float) -> void:
	_zoom = clampf(zoom, 1.0, MOST_ZOOM)
	_from = _me() / Vector2(TURN, DEPTH) - Vector2.ONE * 0.5 / _zoom
	_show_view()


func _show_view() -> void:
	_from.x = fposmod(_from.x, 1.0) if _zoom > 1.0 else 0.0
	_from.y = clampf(_from.y, 0.0, 1.0 - 1.0 / _zoom)
	_matter.set_shader_parameter("view_from", _from)
	_matter.set_shader_parameter("view_size", Vector2.ONE / _zoom)
	_marks.queue_redraw()


func _draw_marks() -> void:
	if not _ready_map or not _menu.world.is_open:
		return
	var font := _marks.get_theme_default_font()
	for k in _sites.size():
		var spot := _on_screen(_sites[k]["at"])
		_marks.draw_circle(spot, 6.0, Color(1.0, 0.85, 0.2))
		_marks.draw_circle(spot, 6.0, Color.BLACK, false, 1.5)
		var text := "%d. %s" % [k + 1, _sites[k]["name"]]
		_marks.draw_string_outline(
			font, spot + Vector2(9, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK
		)
		_marks.draw_string(font, spot + Vector2(9, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var me := _on_screen(_me())
	var heading: float = _menu.world.player.motor.heading
	var ahead := Vector2(sin(heading), cos(heading))
	var side := ahead.orthogonal()
	var arrow := PackedVector2Array(
		[me + ahead * 14.0, me - ahead * 8.0 + side * 8.0, me - ahead * 8.0 - side * 8.0]
	)
	_marks.draw_colored_polygon(arrow, Color(1.0, 0.2, 0.15))
	_marks.draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color.WHITE, 1.5)
	_marks.draw_string_outline(
		font, me + Vector2(12, -10), "moi", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color.BLACK
	)
	_marks.draw_string(font, me + Vector2(12, -10), "moi", HORIZONTAL_ALIGNMENT_LEFT, -1, 15)


func _told(point: Vector2) -> String:
	var at := _world_at(point)
	var mm := Vector2i((at * 1000.0).round())
	var high: float = _map.call("height_mm", mm.x, mm.y) / 1000.0
	var soil := "connu une fois sur place"
	var me := _me()
	var gap := at - me
	gap.x = wrapf(gap.x, -TURN * 0.5, TURN * 0.5)
	if gap.length() < 400.0 and _menu.world.is_open:
		soil = SOILS[_menu.world.land.ground.soil.kind_at(_menu.world.player.motor.position + gap)]
	return (
		"x %.0f  y %.0f   %s   biome : %s   sol : %s   altitude : %.1f m"
		% [
			at.x,
			at.y,
			latlon(at),
			biome_at(at),
			soil,
			high,
		]
	)


# --- Chercher ----------------------------------------------------------------------------------


## L'endroit à terre le plus proche de ce biome, de préférence loin de ses lisières.
func go_to_biome(kind: int) -> void:
	if not _ready_map:
		return
	var found := _cells(func(cell: int) -> bool: return _is_biome(cell, kind), 1, true)
	if found.is_empty():
		_menu.say("Aucun endroit à terre de ce biome sur cette planète (%s)." % BIOMES[kind])
		return
	await _menu.go(_middle(found[0]), "biome " + BIOMES[kind])


func _is_biome(cell: int, kind: int) -> bool:
	return _ground[cell * 4] == 0 and _climate[cell * 4 + 3] == kind


## D'abord dans le sol déjà chargé, puis aux lieux probables de la carte, `TRIES` au plus.
func go_to_soil(kind: int) -> void:
	if not _ready_map or _menu.busy or not _menu.world.is_open:
		_menu.say("Attendre la fin du chargement.")
		return
	if kind == Soil.NONE:
		var wet := _cells(
			func(cell: int) -> bool: return _ground[cell * 4] == 2 or _ground[cell * 4] == 1,
			1,
			false
		)
		if wet.is_empty():
			_menu.say("Aucune eau sur cette planète.")
			return
		await _menu.go(_middle(wet[0]), "eau")
		return
	_menu.say("Recherche de « %s » dans le sol chargé..." % SOILS[kind])
	if await _walk_to(kind):
		return
	var places := _cells(func(cell: int) -> bool: return _likely(cell, kind), TRIES, false)
	for k in places.size():
		if not await _menu.go(
			_middle(places[k]),
			"lieu probable %d de %d pour « %s »" % [k + 1, places.size(), SOILS[kind]]
		):
			return
		if await _walk_to(kind):
			return
	_menu.say(
		(
			"Rien trouvé : « %s », après %d lieux probables (rayon %d m)."
			% [SOILS[kind], places.size(), NEAR]
		)
	)


## Le point le plus proche de ce sol dans le rayon chargé ; y va s'il existe.
func _walk_to(kind: int) -> bool:
	var world: Node3D = _menu.world
	var from: Vector2 = world.player.motor.position
	var anchor: Vector2i = world.land.ground.anchor
	var radius := 0.0
	var since := Time.get_ticks_msec()
	while radius <= NEAR:
		var turns := maxi(1, int(TAU * radius / 8.0))
		for k in turns:
			var at := from + Vector2.from_angle(TAU * k / turns) * radius
			if world.land.ground.soil.kind_at(at) == kind:
				var spot: Vector2 = at + Vector2(anchor) * Soil.STEP
				await _menu.go(spot, "sol « %s » à %d m" % [SOILS[kind], radius])
				return true
		radius += 6.0
		if Time.get_ticks_msec() - since > 12:
			await get_tree().process_frame
			since = Time.get_ticks_msec()
	return false


## Où chercher un sol d'après la carte : une indication, le sol vrai se lit sur place.
func _likely(cell: int, kind: int) -> bool:
	if _ground[cell * 4] != 0:
		return false
	var biome := _climate[cell * 4 + 3]
	match kind:
		Soil.DRY_SAND, Soil.WET_SAND, Soil.PEBBLES, Soil.WRACK:
			return _beside(cell, 1)
		Soil.MUD:
			return biome == 9 or _beside(cell, 2)
		Soil.ROCK:
			return _relief[cell * 4 + 2] > 100
		Soil.MOSS:
			return biome in [1, 4]
		Soil.LITTER:
			return biome in [2, 3, 4]
		Soil.BARE_EARTH:
			return biome in [6, 7]
		Soil.GRASS:
			return biome == 5
	return false


func _beside(cell: int, water: int) -> bool:
	for step: int in [-1, 1, -CELLS.x, CELLS.x]:
		var other := cell + step
		if other >= 0 and other < CELLS.x * CELLS.y and _ground[other * 4] == water:
			return true
	return false


## Les `most` cases les plus proches du joueur qui conviennent, écartées les unes des autres.
## `deep` : d'abord les cases dont les huit voisines conviennent aussi.
func _cells(fits: Callable, most: int, deep: bool) -> Array[int]:
	var me := _me()
	var here := Vector2i((me / CELL).floor())
	var found: Array[int] = []
	var edge: Array[int] = []
	var ranked: Array[Vector2i] = []
	for cell in CELLS.x * CELLS.y:
		if fits.call(cell):
			var dx := wrapi(cell % CELLS.x - here.x, -CELLS.x / 2, CELLS.x / 2)
			var dy := cell / CELLS.x - here.y
			ranked.append(Vector2i(dx * dx + dy * dy, cell))
	ranked.sort()
	for one in ranked:
		var cell := one.y
		if deep and not _surrounded(cell, fits):
			if edge.is_empty():
				edge.append(cell)
			continue
		if found.all(
			func(other: int) -> bool: return _middle(other).distance_to(_middle(cell)) > APART
		):
			found.append(cell)
			if found.size() >= most:
				break
	return found if not found.is_empty() else edge


func _surrounded(cell: int, fits: Callable) -> bool:
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			var row := cell / CELLS.x + dy
			if (
				row < 0
				or row >= CELLS.y
				or not fits.call(row * CELLS.x + posmod(cell % CELLS.x + dx, CELLS.x))
			):
				return false
	return true
