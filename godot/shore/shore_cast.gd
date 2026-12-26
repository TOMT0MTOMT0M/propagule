extends Node3D
## Les corps de l'Affût et de l'Aplomb (spec 012). La règle dit où ils sont et ce qu'ils font
## (`beasts` de l'état) ; ici on les montre, fondus à l'arrivée et au départ.

const BeastMotor := preload("res://shore/beast_motor.gd")
const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const OrphanDrive := preload("res://shore/orphan_drive.gd")

const AMBUSH := 1
const SKY := 2
const GENRES := {AMBUSH: &"ambush", SKY: &"sky"}
## Corps fixes en données (silhouettes propres aux chasseuses), voir `fixed_bodies.gd`.
const FixedBodies := preload("res://creature/scripts/fixed_bodies.gd")
## Fonction de `CreatureBody` qui donne la recette, plan de peau, échelle des motifs.
const BODIES := {AMBUSH: ["ambusher", 4, 0.6], SKY: ["plunger", 3, 1.3]}
## Phases de `core_sim::shore::beasts`.
const AWAY := 0
const LURK := 1
const WARN := 2
const STRIKE := 3
const FADE_SECONDS := 0.8
## Montée et descente les plus vives montrées (m/s) ; la règle pique à une vingtaine.
const CLIMB_SPEED := 30.0

var land: Node3D
## Le déplacement parmi les solides (`obstacle_walk.gd`).
var solids: Node3D

var _bodies := {}
var _ready_bodies := {}
var _shown := {AMBUSH: 0.0, SKY: 0.0}
var _phase := {AMBUSH: AWAY, SKY: AWAY}


## Les chasseurs tirés que le pont sait dessiner, hors la Coureuse.
static func wanted(deal: RefCounted) -> Array:
	return BODIES.keys().filter(
		func(kind: int) -> bool:
			return (
				deal.has_hunter(kind) and ClassDB.class_has_method("CreatureBody", BODIES[kind][0])
			)
	)


## La recette d'un chasseur : tirée par `FaunaSim` avec une pointe réglée sur celle du joueur,
## sinon le corps fixe du genre (`maker`, fonction de `CreatureBody`).
static func recipe(deal: RefCounted, kind: int, maker: String, top: float) -> PackedByteArray:
	var drawn := PackedByteArray()
	if deal.is_drawn() and ClassDB.class_has_method("FaunaSim", "hunter_body"):
		var bounds: Vector2 = ClassDB.class_call_static("ShoreSim", "speed_bounds", kind, top)
		var body_seed: int = deal.body_seed(kind, kind)
		var began := Time.get_ticks_msec()
		drawn = ClassDB.class_call_static(
			"FaunaSim", "hunter_body", kind, body_seed, bounds.x, bounds.y
		)
		print(
			(
				"SHORE: hunter %d body drawn in %d ms, sprint %.1f-%.1f m/s"
				% [kind, Time.get_ticks_msec() - began, bounds.x, bounds.y]
			)
		)
	return drawn if not drawn.is_empty() else FixedBodies.recipe(maker)


## Tire un corps et lance sa peau. `look` : (plan, échelle) -> robe. Un corps par étape.
func grow(kind: int, deal: RefCounted, look: Callable, top: float) -> void:
	var robe: Dictionary = look.call(BODIES[kind][1], BODIES[kind][2])
	robe["organs"] = "hunter"
	var body := Creature.new()
	body.species_seed = deal.body_seed(kind, kind)
	if ClassDB.class_has_method("FaunaSim", "hide"):
		var hide: Dictionary = ClassDB.class_call_static("FaunaSim", "hide", body.species_seed)
		robe = Looks.dyed(robe, hide)
	else:
		_dye(robe["skin"], body.species_seed)
	if body.grow(recipe(deal, kind, BODIES[kind][0], top), robe):
		_bodies[kind] = body


func kinds() -> Array:
	return _bodies.keys()


func is_grown() -> bool:
	return _bodies.values().all(func(body: Creature) -> bool: return body.is_grown())


## Pose un corps, caché. À appeler une fois sa peau prête ; un corps par étape de chargement.
func set_up(kind: int, at: Vector2) -> void:
	var body: Creature = _bodies[kind]
	body.motor = BeastMotor.new()
	add_child(body)
	body.setup(at, 0.0)
	_ready_bodies[kind] = body
	if body._voice != null and body._voice.body != null:
		body._voice.set_genre(GENRES[kind])
	_fade(body, 0.0)
	body.visible = false


## L'affichage sait-il montrer ce genre ? La règle ne fait frapper que ceux-là.
func is_drawn(kind: int) -> bool:
	return _ready_bodies.has(kind)


func body_of(kind: int) -> Creature:
	return _ready_bodies.get(kind)


## Genre du chasseur qui annonce ou frappe, 0 si aucun.
func striking() -> int:
	for kind: int in _ready_bodies:
		if _phase[kind] in [WARN, STRIKE]:
			return kind
	return 0


func drive(beasts: Array, player: Creature, delta: float) -> void:
	for kind: int in _ready_bodies:
		if beasts.size() < kind:
			continue
		var state: Dictionary = beasts[kind - 1]
		var body: Creature = _ready_bodies[kind]
		var phase: int = state["phase"]
		var appearing: bool = phase != AWAY and _shown[kind] <= 0.0
		if appearing:
			_put(body, state, player)
		_phase[kind] = phase
		# L'Aplomb monte d'abord à sa hauteur, caché : d'un saut, ses ressorts s'emballent.
		var there: bool = kind != SKY or _shown[kind] > 0.0 or _climbed(body, state)
		var shown := move_toward(
			float(_shown[kind]), float(phase != AWAY and there), delta / FADE_SECONDS
		)
		if shown != _shown[kind]:
			_shown[kind] = shown
			_fade(body, shown)
		body.visible = shown > 0.0
		if not body.visible and phase == AWAY:
			continue
		if phase != AWAY:
			_steer(kind, body, state, player, delta)
		OrphanDrive.ensure(body)
		body.advance(delta)


func _put(body: Creature, state: Dictionary, player: Creature) -> void:
	var at: Vector2 = state["at"]
	var heading := _facing(player.motor.position - at, 0.0)
	body.move_to(at, heading)
	body.motor = BeastMotor.new()
	body.motor.float_with(body.plan, body.rig.flesh)
	body.motor.setup(body.body, at, heading)
	body.motor.height = _surface(at)
	body.motor.floor_height = land.ground.height(at.x, at.y)


func _steer(kind: int, body: Creature, state: Dictionary, player: Creature, delta: float) -> void:
	var motor := body.motor
	var phase: int = state["phase"]
	var at := motor.position.lerp(state["at"], 1.0 - exp(-18.0 * delta))
	if kind == AMBUSH and solids != null:
		# La règle ne connaît pas le décor : le corps montré contourne ce qu'elle traverse.
		at = solids.slip(body, motor.position, at, delta)
	var way := at - motor.position
	var speed := way.length() / maxf(delta, 0.001)
	var toward: Vector2 = player.motor.position - at
	if phase == STRIKE:
		toward = state["aim"] - state["from"]
	motor.position = at
	motor.speed = minf(speed, 20.0)
	body.rig.look_target = player.eye_point() if phase in [LURK, WARN] else Vector3.INF
	if kind == AMBUSH:
		# Pendant l'annonce, il se ramasse : le squelette lit l'armement d'un saut.
		var warned := phase == WARN
		motor.air = BeastMotor.Air.COIL if warned else BeastMotor.Air.GROUND
		motor.coil = move_toward(motor.coil, 0.7 if warned else 0.0, delta * 0.6)
		if speed > 0.4:
			toward = way
		motor.heading = lerp_angle(
			motor.heading, _facing(toward, motor.heading), 1.0 - exp(-6.0 * delta)
		)
		return
	var height: float = _surface(at) + float(state["height"])
	var climbed := move_toward(motor.height, height, CLIMB_SPEED * delta)
	motor.rise = clampf((climbed - motor.height) / maxf(delta, 0.001), -30.0, 30.0)
	motor.height = climbed
	motor.floor_height = land.ground.height(at.x, at.y)
	motor.air = BeastMotor.Air.FLIGHT
	motor.flying = true
	motor.heading = lerp_angle(
		motor.heading,
		_facing(way if speed > 1.0 else toward, motor.heading),
		1.0 - exp(-5.0 * delta)
	)
	motor.airspeed = maxf(motor.speed, 9.0)
	motor.flap = 0.8 if phase > STRIKE else (0.0 if phase == STRIKE else 0.25)
	motor.tuck = move_toward(motor.tuck, 0.85 if phase == STRIKE else 0.0, delta * 3.0)
	motor.pitch = clampf(atan2(motor.rise, maxf(motor.speed, 4.0)), -1.2, 0.6)
	motor.beat = fposmod(motor.beat + delta * (1.6 if motor.flap > 0.1 else 0.0), 1000.0)
	motor.load = 1.0


func _climbed(body: Creature, state: Dictionary) -> bool:
	return absf(_surface(state["at"]) + float(state["height"]) - body.motor.height) < 2.0


func _surface(at: Vector2) -> float:
	return maxf(land.ground.height(at.x, at.y), land.water_level(at.y))


func _facing(way: Vector2, fallback: float) -> float:
	return atan2(way.x, way.y) if way.length_squared() > 0.01 else fallback


func _fade(body: Creature, shown: float) -> void:
	for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		part.transparency = 1.0 - shown


## La robe change avec la graine du corps ; la marque rouge-orangé dit toujours « chasseur ».
func _dye(skin: Dictionary, body_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = body_seed
	for key: String in ["color_base", "color_belly"]:
		if skin.has(key):
			var tone: Color = skin[key]
			tone.h = fposmod(tone.h + rng.randf_range(-0.04, 0.04), 1.0)
			tone.v *= rng.randf_range(0.75, 1.25)
			skin[key] = tone
	skin["color_mark"] = Color(0.62, rng.randf_range(0.10, 0.22), 0.03)
