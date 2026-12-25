extends "res://scripts/cell_proof.gd"
## La partie : le rendu de la cellule, branché sur les commandes et les événements du pont
## (spec 004). Aucune règle ici : on envoie des intentions et on montre ce qui revient.

signal happened(event: Dictionary)

const Autopilot := preload("res://game/autopilot.gd")
const Lineages := preload("res://game/lineages.gd")
const Marks := preload("res://game/marks.gd")
const Settings := preload("res://ui/settings.gd")

## Types d'événement, comme `PropaguleBridge.EVENT_*`.
const BORN := 0
const ATE := 1
const TIER_UP := 2
const TOUCHED := 3
const DIED := 4
const GRAZED := 5
const DIVIDED := 6
const DRAFTS := 7
const DRAFTED := 8
const REFUSED := 9
const PREY := 4
## Palier à transmettre pour finir la phase, comme `rules::PHASE_GOAL_TIER`.
const GOAL := 6
## `reason` d'un refus : rien à transmettre pour l'instant.
const NOT_READY := 3
## Anneau de prise : petit, et pas à chaque bouchée d'une série.
const BITE_RING := 0.032
const BITE_RING_EVERY := 0.6
const BITE_GLOW := 0.5
const BITE_CHAIN := 3

## Forme et taille dessinées de chaque sorte : miette, fibre, goutte, perle.
const LOOKS: Array[int] = [KIND_ALGAE, KIND_DIATOM, KIND_DROPLET, KIND_CRYSTAL]
const SIZES: Array[float] = [0.85, 1.05, 1.15, 1.6]
const KINDS := 4
## Le corps suit la souris à pleine force au-delà de tant de rayons.
const POINTER_REACH := 1.6
## Portée de l'alerte sonore, en rayons du joueur.
const HEARING := 5.0
## Deux corps se touchent sous cette part de la somme de leurs rayons.
const CONTACT := 1.08

## Partie à ouvrir : `seed`, `site` (1 à 9), `recipe` et `tier` d'une lignée reprise, et `demo`
## pour l'eau du menu, menée par le pilote. Lu à la naissance du monde, que l'ouverture crée.
static var launch := {}

## Le palier voulu est transmis : la phase est finie.
var complete := false
## Le joueur porte un surcroît : il luit et attire.
var surplus := false

## Dernier état lu, le même pour tout ce qui s'affiche pendant l'image.
var me := {}
## 0 calme, 1 menace au contact : pour le son.
var danger := 0.0
## Une cellule frôle la nôtre (son de membrane).
var touching := false
## Contact avec une cellule que la bouche refuse : `id`, `refusal` (1 à 4) et `threat`.
var blocked := {}

var _pilot: Autopilot
var _marks := Marks.new()
var _kinds := {}
var _sisters := {}
var _pointer_held := false
var _last_ring := -10.0


func _open_source() -> void:
	if use_mock or not ClassDB.class_has_method("PropaguleBridge", "start_game"):
		super()
	else:
		_source = ClassDB.instantiate("PropaguleBridge")
		if _source is Node:
			add_child(_source)
		var start := launch.duplicate()
		start["seed"] = int(_options["seed"])
		# La mare fixe ne s'ouvre que sur demande, pour les preuves.
		if _options.get("pond", "") == "fixed":
			start["pond"] = "fixed"
		_source.call("start_game", start)
		if _options.has("tier") and not launch.has("demo"):
			_source.call("force_tier", int(_options["tier"]))
	_read_pond()
	me = _source.call("player")


## La mare de la partie, lue une fois : elle ne change pas jusqu'à la fin.
func _read_pond() -> void:
	var pond: Dictionary = _source.call("pond") if _source.has_method("pond") else {}
	_wild = {}
	for entry: Dictionary in pond.get("species", []):
		_wild[entry["species"]] = entry
	Lineages.adopt(pond.get("rivals", []))


func _process(delta: float) -> void:
	# Ralenti du palier : seule l'animation ralentit, la partie garde son rythme.
	var pace := 1.0
	if _tier_time < SLOW_SECONDS and not _off.has("slowmo"):
		pace = lerpf(SLOWEST, 1.0, smoothstep(0.45, 1.0, _tier_time / SLOW_SECONDS))
	_clock += delta * pace
	_send_commands(delta)
	_source.call("tick", delta)
	me = _source.call("player")
	if _source.has_method("phase_complete"):
		complete = _source.call("phase_complete")
		surplus = _source.call("surplus")
	# Confort : ni secousse ni éclair de palier.
	if Settings.value("calm_shake"):
		_shake = 0.0
	_update_view(delta, me)
	if Settings.value("calm_flash"):
		_lens.material.set_shader_parameter("burst", 1.0)
	for event: Dictionary in _source.call("events"):
		_show_event(event)
		happened.emit(event)
	_marks.show_state(me, _shown, _um_per_px(), _clock)


func _input(event: InputEvent) -> void:
	if event.is_action_released("swim_to_pointer"):
		_pointer_held = false


## Un clic sur l'interface n'arrive pas ici : il ne fait donc pas nager.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("swim_to_pointer"):
		_pointer_held = true
	elif event.is_action_pressed("divide"):
		divide()
	else:
		for index in 3:
			if event.is_action_pressed("choose_%d" % (index + 1)):
				choose(index)


func divide() -> void:
	_source.call("send_divide")


func choose(index: int) -> void:
	if index < drafts().size():
		_source.call("send_choose", index)


func drafts() -> Array:
	return _source.call("drafts")


func source() -> Object:
	return _source


## Force un palier, pour les captures seulement.
func force_tier(tier: int) -> void:
	_source.call("force_tier", tier)


func set_reckless(on: bool) -> void:
	if _pilot != null:
		_pilot.reckless = on


func seen_cells() -> Dictionary:
	return _shown


func seen_cell(id: int) -> Dictionary:
	return _shown.get(id, {})


## Contour polaire d'une recette rangée à la ligne `row`, en parts du rayon.
func outline_of(row: int) -> PackedFloat32Array:
	return _atlas._radii[row]


## Ajoute un dessin posé dans l'eau, en micromètres.
func add_overlay(node: Node2D) -> void:
	_world.add_child(node)


## Demi-vue, en micromètres.
func view_half() -> Vector2:
	return get_viewport_rect().size * _um_per_px() * 0.5


func seed_text() -> String:
	return _options["seed"]


## Position et rayon de notre cellule à l'écran, en pixels de la fenêtre.
func player_on_screen() -> Rect2:
	var scale := _um_per_px()
	var at: Vector2 = _shown.get(me["id"], me)["pos"]
	var middle := get_viewport_rect().size * 0.5 + (at - _camera) / scale
	return Rect2(middle, Vector2.ONE * me["radius"] / scale)


## Aperçu d'une recette : même shader et même atlas que dans l'eau.
func make_preview(recipe: PackedByteArray, radius_px: float, middle: Vector2) -> Node2D:
	var node := MultiMeshInstance2D.new()
	_setup_cells(node)
	var still := Image.create_empty(DEFORM_COLUMNS, 1, false, Image.FORMAT_RGBAF)
	node.material.set_shader_parameter("deform_tex", ImageTexture.create_from_image(still))
	node.multimesh.instance_count = 1
	_put_cell(node.multimesh, 0, middle, -PI * 0.5, radius_px)
	node.multimesh.set_instance_color(0, Color(PLAYER_PIGMENT, me["radius"]))
	var row := _atlas.row(recipe, _source)
	node.multimesh.set_instance_custom_data(0, Color(row, 0.25, 0.0, 0.0))
	return node


func _read_options() -> void:
	super()
	if launch.has("seed"):
		_options["seed"] = str(launch["seed"])
	elif not _options.has("seed") or launch.has("demo"):
		_options["seed"] = str(randi() % 1_000_000)
	if _options.has("autoplay") or launch.has("demo"):
		_pilot = Autopilot.new()


func _build_layers() -> void:
	super()
	_marks.z_index = 1
	_world.add_child(_marks)
	# Les fonds ne doivent pas avaler les clics.
	for sheet: ColorRect in [_backdrop, _lens]:
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _send_commands(delta: float) -> void:
	if me.is_empty():
		return
	if _pilot != null:
		_source.call("send_move", _pilot.steer(_source, me, delta))
		return
	_source.call("send_move", _wanted_direction())
	_source.call("send_burst", Input.is_action_pressed("burst"))


func _wanted_direction() -> Vector2:
	var wish := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	# Dans la goutte de l'ouverture, la souris n'a pas encore de repère.
	if wish != Vector2.ZERO or not _pointer_held or not get_viewport() is Window:
		return wish
	var gap := get_viewport().get_mouse_position() - get_viewport_rect().size * 0.5
	var full: float = me["radius"] / _um_per_px() * POINTER_REACH
	# « Pointeur, en cellule » : plus haut, la pleine allure vient plus près du corps.
	full /= maxf(Settings.value("cell_cursor"), 0.1)
	return (gap / full).limit_length(1.0)


func _track_cells(cells: Array, delta: float) -> void:
	super(cells, delta)
	danger = 0.0
	touching = false
	blocked = {}
	var closest := INF
	var half := get_viewport_rect().size * _um_per_px() * 0.5
	for cell: Dictionary in cells:
		var state: Dictionary = _shown[cell["id"]]
		state["owner"] = cell["owner"]
		state["kin"] = cell.get("kin", 0)
		state["threat"] = cell["threat"] and not _sisters.has(cell["id"])
		var off: Vector2 = (cell["pos"] - _camera).abs()
		state["in_view"] = off.x < half.x and off.y < half.y
		if surplus and cell["id"] == me.get("id", 0):
			state["glow"] = maxf(state["glow"], 0.42 + 0.12 * sin(_clock * 2.4))
		if state["threat"] and not me.is_empty() and me["id"] != 0:
			var room: float = cell["pos"].distance_to(me["pos"]) - cell["radius"] - me["radius"]
			danger = maxf(danger, 1.0 - room / (me["radius"] * HEARING))
		if not me.is_empty() and me["id"] != 0 and cell["id"] != me["id"]:
			var apart: float = cell["pos"].distance_to(me["pos"])
			var reach: float = (cell["radius"] + me["radius"]) * CONTACT
			if apart < reach:
				touching = touching or not state["threat"]
				var code: int = cell.get("refusal", 0)
				if code != 0 and apart / reach < closest:
					closest = apart / reach
					blocked = {"id": cell["id"], "refusal": code, "threat": state["threat"]}
	danger = clampf(danger, 0.0, 1.0)


func _pigment_of(state: Dictionary) -> Color:
	if state["owner"] != 0:
		return Lineages.pigment(state["owner"])
	if _sisters.has(state["id"]):
		return PLAYER_PIGMENT.lerp(Color(0.3, 0.3, 0.4), 0.7)
	if state.get("kin", 0) >= Lineages.FIRST:
		return Lineages.faded(state["kin"])
	if _matter_of(state) == 0:
		return Lineages.STRAY
	return super(state)


## Le palier monte : fête. Il retombe après une mort : seulement le recul de la vue.
func _celebrate(_player_id: int) -> void:
	pass


## La sorte est rangée dans le quart de `luck` : le reste du rendu n'a rien à savoir de plus.
func _track_meals(points: PackedVector2Array, player_id: int, delta: float) -> void:
	var kinds: PackedByteArray = _source.call("food_kinds")
	var half := get_viewport_rect().size * _um_per_px() * 0.5 + Vector2.ONE * FOOD_RADIUS_UM * 3.0
	var fresh := {}
	for i in points.size():
		var at := points[i]
		if absf(at.x - _camera.x) < half.x and absf(at.y - _camera.y) < half.y:
			var key := Vector2i((at * 8.0).round())
			# Un autre grain à la même place : son tirage est à refaire.
			if _kinds.get(key, kinds[i]) != kinds[i]:
				_food_traits.erase(key)
			fresh[key] = kinds[i]
	# Ce qui vient d'être avalé n'est plus que dans l'ancienne liste.
	_kinds.merge(fresh, true)
	if _shown.has(player_id):
		# Un cran par bouchée de la série du serveur, pas d'après nos propres délais.
		var state: Dictionary = _shown[player_id]
		state["chain"] = clampi(me["streak"] - 1, 0, BITE_CHAIN)
		state["last_meal"] = _clock
		if me["appetite"]:
			state["glow"] = maxf(state["glow"], 0.30)
	super(points, player_id, delta)
	_kinds = fresh
	if _shown.has(player_id) and _tier_time >= TIER_SECONDS:
		_shown[player_id]["glow"] = minf(_shown[player_id]["glow"], BITE_GLOW)


func _spark(kind: int, cell: int, place: Vector2, push: Vector2, life: float, size: float) -> void:
	if kind == KIND_RING:
		if _clock - _last_ring < BITE_RING_EVERY:
			return
		_last_ring = _clock
		size = BITE_RING
	super(kind, cell, place, push, life, size)


func _food_seed(key: Vector2i) -> float:
	return (float(_kinds.get(key, 0)) + super(key) * 0.98) / KINDS


func _food_kind(luck: float) -> int:
	return LOOKS[clampi(floori(luck * KINDS), 0, KINDS - 1)]


func _food_size(luck: float) -> float:
	return super(luck) * SIZES[clampi(floori(luck * KINDS), 0, KINDS - 1)]


func _show_event(event: Dictionary) -> void:
	var id: int = me["id"]
	var mine: Dictionary = _shown.get(id, {})
	match event["type"]:
		BORN:
			_ring(id, 0.08)
		ATE:
			if event["kind"] == PREY and not mine.is_empty():
				_swallow(mine, event["pos"])
		TIER_UP:
			super._celebrate(id)
		TOUCHED:
			var hunter := seen_cell(event["id"])
			if not hunter.is_empty() and not mine.is_empty():
				strike(id, (hunter["pos"] - mine["pos"]).angle(), 0.55, true)
		GRAZED:
			_ring(id, 0.06)
			_gleam(mine, 14)
		DIVIDED:
			_sisters[event["id"]] = true
			if not mine.is_empty():
				mine["pulse_speed"] = -1.4
				mine["glow"] = 1.0
				_gleam(mine, 30)
		DRAFTED:
			_ring(id, 0.09)
			if not mine.is_empty():
				mine["pulse_speed"] = 1.0
				mine["glow"] = 0.8
		DIED:
			_burst_apart(event["pos"])


func _ring(id: int, size: float) -> void:
	if _shown.has(id):
		super._spark(KIND_RING, id, Vector2.ZERO, Vector2.ZERO, 0.7, size)


func _swallow(mine: Dictionary, at: Vector2) -> void:
	mine["pulse_speed"] += 1.1
	mine["glow"] = 1.0
	for i in 22:
		var way := Vector2.from_angle(_rng.randf() * TAU)
		var push: Vector2 = way * mine["radius"] * _rng.randf_range(0.2, 1.2)
		_spark(KIND_SPILL, -1, at, push, _rng.randf_range(0.8, 1.6), 0.008)


func _gleam(mine: Dictionary, count: int) -> void:
	if mine.is_empty():
		return
	for i in count:
		var way := Vector2.from_angle(TAU * (i + _rng.randf()) / count)
		var from: Vector2 = mine["pos"] + way * mine["radius"]
		var push: Vector2 = way * mine["radius"] * _rng.randf_range(0.5, 1.6)
		_spark(KIND_MOTE, -1, from, push, _rng.randf_range(0.7, 1.4), 0.006)


## Mort : le corps se défait en matière que d'autres mangeront.
func _burst_apart(at: Vector2) -> void:
	_shake = 1.0
	for i in 70:
		var way := Vector2.from_angle(_rng.randf() * TAU)
		var radius: float = me["radius"]
		var from := at + way * radius * _rng.randf()
		var push := way * radius * _rng.randf_range(0.3, 1.8)
		_spark(KIND_SPILL, -1, from, push, _rng.randf_range(1.2, 2.4), 0.011)
