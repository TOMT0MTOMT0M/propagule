extends Node
## Ce que les corps laissent derrière eux : la carte unique des traces au sol (`traces.gd`), que
## chaque matière lit à sa façon, et les ondes à la surface de l'eau, calculées à part.
##
## Tout corps qui marche s'inscrit une fois : `land.trail.add_body(corps)`. Il doit porter `motor`,
## `plan` et `rig`, comme `locomotion/creature.gd`. Ses pas creusent, son passage couche l'herbe.

const Traces := preload("traces.gd")
const Place := preload("place.gd")
const Footprints := preload("footprints.gd")
## Durée après la réception pendant laquelle les pas gardent l'élan de la chute.
const LANDING_S := 0.7
const G := 9.81
## Freinage (en g) au-delà duquel les pattes dérapent au lieu de marcher.
const BRAKING := 0.3
const WAVE_RES := 512
const MAX_STAMPS := 16
## Côté de la carte des traces, en part de la fenêtre des ondes : 20 m pour la créature de la rive.
const TRACES_SHARE := 0.65
## Épaisseur de neige à partir de laquelle `snow.gd` écrit les pas à la place du sol nu.
const SNOWY := 0.025
## Pas d'onde (à 60 par seconde) après la dernière `ripple` : au-delà l'eau est plate et dort.
const WAVE_TICKS := 900

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rg16f) uniform restrict image2D wave_a;
layout(set = 0, binding = 1, rg16f) uniform restrict image2D wave_b;
layout(set = 0, binding = 2, std430) restrict readonly buffer Stamps { vec4 stamps[]; };
layout(push_constant, std430) uniform Params { vec2 center; vec2 before; float size; float dt; int mode; int count; } p;

vec2 place(ivec2 c, float res, vec2 center) {
	vec2 w = (vec2(c) + 0.5) / res * p.size;
	return w - p.size * round((w - center) / p.size);
}

void wave(ivec2 c, bool flip) {
	int res = imageSize(wave_a).x;
	vec2 w = place(c, float(res), p.center); vec2 old = abs(w - p.before);
	#define AT(o) (flip ? imageLoad(wave_b, (c + o + res) % res).rg : imageLoad(wave_a, (c + o + res) % res).rg)
	vec2 s = AT(ivec2(0)); float around = 0.0;
	around += AT(ivec2(1, 0)).r + AT(ivec2(-1, 0)).r + AT(ivec2(0, 1)).r + AT(ivec2(0, -1)).r;
	float corner = AT(ivec2(1, 1)).r + AT(ivec2(-1, 1)).r + AT(ivec2(1, -1)).r + AT(ivec2(-1, -1)).r;
	float lap = around * 0.2 + corner * 0.05 - s.r;
	float speed = s.g + lap * 0.62; float h = s.r + speed;
	speed *= 0.9935; h *= 0.9985;
	if (!flip) for (int i = 0; i < p.count; i++) {
		vec4 a = stamps[i]; float r = length(w - a.xy) / a.z; speed += a.w * exp(-r * r * 2.5) * (1.0 - r * r * 1.4);
	}
	vec2 rim = abs(w - p.center) / (p.size * 0.5);
	float keep = smoothstep(1.0, 0.86, max(rim.x, rim.y)) * step(max(old.x, old.y), p.size * 0.5);
	vec4 o = vec4(clamp(vec2(h, speed) * keep, -4.0, 4.0), 0.0, 0.0);
	if (flip) imageStore(wave_a, c, o); else imageStore(wave_b, c, o);
}
void main() {
	wave(ivec2(gl_GlobalInvocationID.xy), p.mode == 1);
}
"""

var traces := Traces.new()
var waves := Texture2DRD.new()
var center := Vector2.ZERO
## Côté de la fenêtre des ondes.
var size := 16.0
## Les empreintes fines n'existent que pour une créature assez petite pour les voir.
var active := true
## Épaisseur de neige en un point (`func(at: Vector2) -> float`), donnée par `snow.gd`.
var cover := Callable()

## Corps inscrits, et le squelette dont on écoute les pas.
var _bodies := {}
var footprints := Footprints.new()
## Un corps -> ce qu'on retient de lui : chute, réception, dernier cap de chaque pied, glissade.
var _walked := {}
var _ripples := PackedFloat32Array()
var _before := Vector2(1e6, 1e6)
var _clock := 0.0
var _calm := WAVE_TICKS
var _rd: RenderingDevice
var _pipeline: RID
var _shader: RID
var _set: RID
var _buffer: RID
var _textures: Array[RID] = []
var _soils: Array[ShaderMaterial] = []
var _waters: Array[ShaderMaterial] = []


func _ready() -> void:
	add_child(traces)
	RenderingServer.call_on_render_thread(_create)


## L'eau lit les ondes ; le sol, les plantes et la neige lisent la carte des traces.
func bind(material: ShaderMaterial) -> void:
	if material.shader.resource_path.get_file() == "water.gdshader":
		material.set_shader_parameter("waves", waves)
		_waters.append(material)
	else:
		material.set_shader_parameter("traces", traces.texture)
		material.set_shader_parameter("trail", traces.bend)
		_soils.append(material)


# --- Les corps ---


## Inscrit un corps ; sans effet s'il l'est déjà. Il se retire seul quand il est libéré.
func add_body(body: Node3D) -> void:
	if not _bodies.has(body):
		_bodies[body] = null


func remove_body(body: Node3D) -> void:
	_bodies.erase(body)


func bodies() -> Array:
	return _bodies.keys().filter(func(body: Variant) -> bool: return is_instance_valid(body))


## Écoute les pas d'un corps, une seule fois par squelette (`move_to` en change et recopie les liens).
static func listen(body: Node3D, step_: Callable) -> void:
	for link: Dictionary in body.rig.footfall.get_connections():
		var known: Callable = link["callable"]
		if known.get_object() == step_.get_object() and known.get_method() == step_.get_method():
			return
	body.rig.footfall.connect(step_.bind(body))


func _follow_bodies() -> void:
	for body: Variant in _bodies.keys():
		if not is_instance_valid(body):
			_bodies.erase(body)
			continue
		if not body.is_inside_tree():
			continue
		if _bodies[body] != body.rig:
			_bodies[body] = body.rig
			listen(body, _on_footfall)
		var able: RefCounted = body.motor
		_follow_marks(body)
		if able.speed > 0.2 and able.air != body.Motor.Air.FLIGHT and not able.swimming:
			traces.lay(able.position, able.heading, body.plan.hip_height * 0.75, 1.0)


# --- Pas, réceptions et glissades ---


func _memory_of(body: Node3D) -> Dictionary:
	var held: Dictionary = _walked.get(body.get_instance_id(), {})
	if held.is_empty():
		held = {"air": false, "fall": 0.0, "since": INF, "touch": 0, "yaw": {}, "feet": {}}
		_walked[body.get_instance_id()] = held
	return held


## Chute, réception et glissade d'un corps, une fois par image.
func _follow_marks(body: Node3D) -> void:
	var able: RefCounted = body.motor
	var held := _memory_of(body)
	var delta := get_process_delta_time()
	held.since += delta
	var air: bool = able.air == body.Motor.Air.FLIGHT
	if air:
		held.fall = maxf(held.fall if held.air else 0.0, -able.rise)
	elif held.air and not able.swimming:
		held.since = 0.0
		held.touch = 2 # les pieds sont posés à l'image suivante
	held.air = air
	if held.touch > 0 and not air:
		held.touch -= 1
		if held.touch == 0:
			_touch_down(body)
	var slid := Vector2.ZERO
	var walker: Object = body.get("body")
	var footing: Dictionary = walker.footing() if walker != null and walker.has_method("footing") else {}
	if not air and not able.swimming:
		if footing.get("sliding", false):
			slid = footing["slide"]
		elif able.speed > 0.5 and able.acceleration < -BRAKING * G:
			slid = able.forward() * able.speed
	if slid.length() < 0.25:
		held.feet.clear()
		return
	_slide(body, held, slid)


## Réception d'un saut : toutes les pattes frappent, le bourrelet déborde et la matière gicle.
func _touch_down(body: Node3D) -> void:
	var soles := footprints.feet_of(body)
	for i in soles.size():
		var spot: Vector3 = body.rig.feet[i].spot
		var flat := Vector2(spot.x, spot.z)
		var soil := soil_at(spot)
		if soil == &"eau" or _snow_at(flat) >= SNOWY:
			continue
		var hit: Dictionary = press_of(body, i, soil)
		if hit.is_empty() or hit["depth"] <= 0.0:
			continue
		traces.print_at(flat, yaw_of(body, i), hit["sole"], hit["depth"], hit["packed"] + 2.0 + 4.0 * float(soil == &"galets"))
		if soil != &"pierre":
			traces.splash(flat, float(hit["sole"]["half"]) * 0.6, hit["depth"] * 0.7)


## Les quatre pattes traînent : rainures (ou rayures) et matière poussée devant, selon le sol.
func _slide(body: Node3D, held: Dictionary, slid: Vector2) -> void:
	var able: RefCounted = body.motor
	var soles := footprints.feet_of(body)
	var ahead := atan2(slid.x, slid.y)
	for i in soles.size():
		var foot: RefCounted = body.rig.feet[i]
		var sole: Dictionary = soles[i]
		var at := Vector2(foot.spot.x, foot.spot.z)
		var last: Vector2 = held.feet.get(i, at)
		held.feet[i] = at
		# Un pied qui fait un pas n'est pas traîné : la ligne suit le corps à sa place.
		if not foot.planted or last.distance_to(at) < 0.002:
			var local: Vector3 = body.plan.legs[i].contact - body.plan.center
			var turned := Basis(Vector3.UP, able.heading) * Vector3(local.x, 0.0, local.z)
			at = able.position + Vector2(turned.x, turned.z)
			last = at - slid * get_process_delta_time()
		if last.distance_to(at) > 1.0:
			continue
		var soil := soil_at(Vector3(at.x, foot.spot.y, at.y))
		if soil == &"eau":
			continue
		var made: Dictionary = Footprints.SOILS[soil]
		var press := Footprints.load_of(able.mass, sole["area"], soles.size(), 0.0, 0.2)
		var mark := Footprints.sink(soil, press.x * 1.5, press.y * 1.5, sole["width"])
		if mark == Vector2.ZERO:
			continue
		var deep := mark.x * float(made["slide"])
		if soil == &"neige":
			deep = minf(mark.x, _snow_at(at) * 0.85)
		var width: float = sole["width"]
		if made["claws"]:
			# Trois griffes : des rayures, pas un sillon.
			var across := Vector2(slid.y, -slid.x).normalized() * width * 0.32
			for k in [-1.0, 0.0, 1.0]:
				traces.groove(last + across * k, at + across * k, maxf(width * 0.07, 0.007), maxf(deep, 0.001), mark.y)
		else:
			traces.groove(last, at, width * 0.42, deep, mark.y)
		if soil != &"pierre":
			traces.pile(at, ahead, width * 0.9, maxf(deep * 0.7, 0.006))


## La matière d'une empreinte : celle de `matter_at`, avec la cendre et la terre sèche à part.
func soil_at(position: Vector3) -> StringName:
	var found := matter_at(position)
	if found == &"herbe":
		var sky := _sky()
		if (sky == null or sky.wetness < 0.15) and float(Place.values.get("meadow", 1.0)) < 0.5:
			return &"terre_seche"
	return found


## Pression, force et creux d'un pas de ce corps sur `soil` ; `impact` < 0 : celui de l'allure.
func press_of(body: Node3D, leg: int, soil: StringName) -> Dictionary:
	var soles := footprints.feet_of(body)
	if soles.is_empty():
		return {}
	var able: RefCounted = body.motor
	var held := _memory_of(body)
	var sole: Dictionary = soles[leg]
	var scale: float = sqrt(body.plan.hip_height)
	var run := smoothstep(able.walk_speed, maxf(able.run_from, able.walk_speed * 1.2), able.speed)
	var support := soles.size() * lerpf(0.65, 0.4, run)
	# Vitesse du pied quand il touche : un pas pose, une course frappe, une chute écrase.
	var impact := lerpf(0.10 * sqrt(Footprints.G * body.plan.hip_height) * clampf(able.speed / able.walk_speed, 0.0, 1.0), 0.14 * able.speed, run)
	var contact := lerpf(0.20, 0.11, run) * scale
	if held.since < LANDING_S:
		support = soles.size() * 0.5
		impact = maxf(held.fall, impact)
		contact = 0.08 * scale
	var press := Footprints.load_of(able.mass, sole["area"], support, impact, contact)
	var mark := Footprints.sink(soil, press.x, press.y, sole["width"])
	return {"sole": sole, "pressure": press.x, "force": press.y, "depth": mark.x, "packed": mark.y}


## La patte posée en `at` (le signal ne dit pas laquelle).
func leg_at(body: Node3D, at: Vector3) -> int:
	var best := 0
	var gap := INF
	for i in mini(body.rig.feet.size(), body.plan.legs.size()):
		var far: float = body.rig.feet[i].spot.distance_squared_to(at)
		if far < gap:
			gap = far
			best = i
	return best


## Chaque pas laisse le pied de la créature, aussi profond que son poids et son élan le veulent
## sur ce sol. La neige a son propre abonné (`snow/snow.gd`).
func _on_footfall(at: Vector3, _normal: Vector3, yaw: float, _radius: float, body: Node3D) -> void:
	var flat := Vector2(at.x, at.z)
	if not active or not _bodies.has(body):
		return
	var leg := leg_at(body, at)
	_memory_of(body).yaw[leg] = yaw
	if _snow_at(flat) >= SNOWY:
		return
	var soil := soil_at(at)
	if soil == &"eau":
		return
	var step_: Dictionary = press_of(body, leg, soil)
	if not step_.is_empty() and step_["depth"] > 0.0:
		traces.print_at(flat, yaw, step_["sole"], step_["depth"], step_["packed"] + 4.0 * float(soil == &"galets"))


## Cap du dernier pas de cette patte ; à défaut, celui du corps.
func yaw_of(body: Node3D, leg: int) -> float:
	return _memory_of(body).yaw.get(leg, body.motor.heading)


func _snow_at(at: Vector2) -> float:
	return cover.call(at) if cover.is_valid() else 0.0


# --- Appels directs ---


## Pied posé par un corps sans squelette. Cap compté depuis -Z, longueur du pied. Les pas des corps
## inscrits sont déjà pris : la rive peut encore les annoncer ici sans les doubler.
func step(at: Vector2, heading: float, length: float) -> void:
	for body: Node3D in bodies():
		if body.motor.position.distance_to(at) < body.plan.hip_height * 2.5:
			return
	if active:
		traces.paw(at, heading + PI, length, clampf(length * 0.2, 0.01, 0.06))


## Passage d'un corps sans squelette : il couche les plantes. Cap compté depuis -Z.
func body(at: Vector2, heading: float, radius: float, weight: float) -> void:
	if active:
		traces.lay(at, heading + PI, radius, weight)


## Onde sur l'eau.
func ripple(at: Vector2, radius: float, power: float) -> void:
	_calm = 0
	if _ripples.size() < MAX_STAMPS * 4:
		_ripples.append_array(PackedFloat32Array([at.x, at.y, radius, power]))


func advance(at: Vector2, window: float, delta: float) -> void:
	var resized := not is_equal_approx(window, size)
	size = window
	center = at
	if resized:
		_before = Vector2(1e6, 1e6)
	_advance_traces(delta)
	for material in _waters:
		material.set_shader_parameter("trail_frame", Vector4(center.x, center.y, size, 1.0 if active else 0.0))
	if not active:
		_ripples.clear()
		_before = Vector2(1e6, 1e6)
		return
	_clock += delta
	var ticks := mini(int(_clock * 60.0), 2)
	_clock = fmod(_clock, 1.0 / 60.0)
	if ticks == 0 or _calm >= WAVE_TICKS:
		return
	# Les dernières rides sont effacées une fois, pour ne pas rester figées.
	var flatten := _calm + ticks >= WAVE_TICKS
	_calm = mini(_calm + ticks, WAVE_TICKS)
	RenderingServer.call_on_render_thread(_dispatch.bind(center, _before, size, delta, _ripples.duplicate(), ticks, flatten))
	_before = center
	_ripples.clear()


func _advance_traces(delta: float) -> void:
	if active:
		_follow_bodies()
		var sky := _sky()
		var fill := 0.0
		var wear := 1.0
		if sky != null:
			# La neige qui tombe recomble ; un redoux efface plus vite. Sous elle, le sol ne s'use plus.
			var lying: bool = sky.snow_depth > 0.012
			fill = (sky.snowfall * 0.0060 + (maxf(sky.temperature, 0.0) * 0.0006 if lying else 0.0)) * delta
			wear = 0.0 if lying else 1.0 + sky.rain * 8.0 + clampf((sky.wind_speed - 5.0) / 6.0, 0.0, 1.0) * 3.0
		traces.advance(center, size * TRACES_SHARE, delta, fill, wear)
	else:
		traces.clear()
	var frame := Vector4(center.x, center.y, size * TRACES_SHARE, 1.0 if traces.awake else 0.0)
	var toward := _sun()
	for material in _soils:
		material.set_shader_parameter("trail_frame", frame)
		material.set_shader_parameter("trace_sun", toward)


## Vers le soleil, pour le relief des empreintes ; sous l'horizon sans météo.
func _sun() -> Vector3:
	var hook: Variant = get_parent().get("weather")
	if hook != null and hook.sky != null:
		return hook.sky.director.sun_direction()
	# Sans directeur météo (le monde ouvert), le soleil est la lampe du paysage.
	var lamp: Variant = get_parent().get("_sun")
	return lamp.global_basis.z if lamp is DirectionalLight3D else Vector3.DOWN


## L'état du temps qu'il fait, tenu par le paysage qui nous porte ; nul sans météo.
func _sky() -> RefCounted:
	var hook: Variant = get_parent().get("weather")
	return hook.sky.director.state if hook != null and hook.sky != null else null


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("landscape waves: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	_textures = [_texture(), _texture()]
	_buffer = _rd.storage_buffer_create(MAX_STAMPS * 16)
	var uniforms: Array[RDUniform] = []
	for index in 3:
		var entry := RDUniform.new()
		entry.binding = index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if index < 2 else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		entry.add_id(_textures[index] if index < 2 else _buffer)
		uniforms.append(entry)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	waves.texture_rd_rid = _textures[0]


func _texture() -> RID:
	var info := RDTextureFormat.new()
	info.width = WAVE_RES
	info.height = WAVE_RES
	info.format = RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
	info.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	var out := _rd.texture_create(info, RDTextureView.new())
	_rd.texture_clear(out, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return out


func _dispatch(at: Vector2, before: Vector2, window: float, delta: float, stamps: PackedFloat32Array, ticks: int, flatten: bool) -> void:
	if not _set.is_valid():
		return
	if not stamps.is_empty():
		_rd.buffer_update(_buffer, 0, stamps.size() * 4, stamps.to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	for pass_index in ticks * 2:
		var push := PackedFloat32Array([at.x, at.y, before.x, before.y, window, delta]).to_byte_array()
		push.resize(32)
		push.encode_s32(24, pass_index % 2)
		push.encode_s32(28, stamps.size() / 4 if pass_index == 0 else 0)
		if pass_index > 0:
			_rd.compute_list_add_barrier(list)
		_rd.compute_list_set_push_constant(list, push, 32)
		_rd.compute_list_dispatch(list, WAVE_RES / 8, WAVE_RES / 8, 1)
	_rd.compute_list_end()
	if flatten:
		for rid in _textures:
			_rd.texture_clear(rid, Color(0, 0, 0, 0), 0, 1, 0, 1)


func _exit_tree() -> void:
	waves.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free_all)


func _free_all() -> void:
	if _rd == null:
		return
	for rid: RID in [_set, _buffer, _pipeline, _shader] + _textures:
		if rid.is_valid():
			_rd.free_rid(rid)


## La matière sous un point, pour les sons de pas : `neige`, `cendre`, ou celles de `matter_on`.
func matter_at(position: Vector3) -> StringName:
	var at := Vector2(position.x, position.z)
	if _snow_at(at) > SNOWY:
		return &"neige"
	var sky := _sky()
	var found := matter_on(get_parent().ground, at, sky.river_rise if sky != null else 0.0, sky.wetness if sky != null else 0.0)
	if found in [&"herbe", &"sable"] and float(Place.values.get("ash", 0.0)) > 0.5:
		return &"cendre"
	return found


## La matière qui domine en un point sans neige, d'après les mêmes poids que `terrain.gdshader` :
## `herbe`, `eau`, `boue`, `vase`, `pierre`, `galets`, `sable` ou `mousse` (les noms des sons de pas).
## La litière et la terre nue rendent `herbe`. `rise` : crue ; `wet` : sol mouillé, de 0 à 1.
static func matter_on(ground: Node3D, at: Vector2, rise := 0.0, wet := 0.0) -> StringName:
	var a: Vector4 = ground.sample(at.x, at.y)
	var b: Vector4 = ground.sample_extra(at.x, at.y)
	var over: float = a.x - ground.water_y(at.y) - rise
	if over < -0.015:
		return &"eau"
	var bare := smoothstep(0.20, 0.38, b.w + a.y * 0.25)
	var grass := smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7) * (1.0 - a.w) * lerpf(0.28, 1.0, bare)
	grass *= smoothstep(1.05, 0.55, Vector2(b.x, b.y).length()) * minf(Place.get_value("meadow"), 1.0)
	var pebbles := (1.0 - smoothstep(0.35, 1.0, over + b.w - 0.5)) * smoothstep(0.35, 0.55, b.w + 0.12) * 1.8
	var silt := &"sable"
	if over < 0.10:
		silt = &"vase"
	elif maxf(1.0 - smoothstep(0.08, 0.30, over), wet) > 0.5:
		silt = &"boue"
	var shares := {
		&"herbe": maxf(0.5, grass),
		&"mousse": smoothstep(0.35, 0.75, a.y) * smoothstep(0.1, 0.7, over) * (0.4 + b.w),
		&"pierre": a.w * 2.6,
		&"galets": pebbles,
		silt: 1.0 - smoothstep(0.1, 0.65, over),
	}
	var best := &"herbe"
	for matter: StringName in shares:
		if shares[matter] > shares[best]:
			best = matter
	return best
