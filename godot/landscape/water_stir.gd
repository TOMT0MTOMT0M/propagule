extends Node3D
## L'eau que les corps remuent (spec 032) : chaque pied posé, chaque entrée et chaque brasse est un
## événement ; un calcul graphique additionne leurs trains d'ondes dans une carte de pentes de 16 m
## autour du joueur, que les nappes lisent par `shaders/water_stir.gdshaderinc`. Rendu seulement.
##
## Un corps s'inscrit une fois : `add_body(corps)`. Il porte `motor` (dont `mass`, en kg), `plan` et
## `rig`, comme `locomotion/creature.gd`. Rien n'est gardé d'une image à l'autre que la liste des
## événements : un recentrage déplace la liste, un voyage la vide.

## `kind` : `&"step"`, `&"enter"`, `&"leave"`, `&"stroke"`. `at` : à la surface. `force` : de 0 à 1 ;
## `enter` seul passe 1, jusqu'à 2, pour une grande chute (`over`, dans `water_stir_burst.gd`).
## `enter` et `leave` : une fois par passage. `stroke` : un rond sur `HEARD`, deux par seconde à la nage.
## La masse du corps se lit dans `body.motor.mass`.
signal touched(kind: StringName, at: Vector3, force: float, body: Node3D)
## Les nappes changent de variante : vraie dès qu'un corps est dans l'eau ou à moins de `NEAR` m au-dessus.
signal woke(on: bool)

const Trail := preload("trail.gd")
const Splash := preload("splash.gd")
const Burst := preload("water_stir_burst.gd")
const RES := 512
## Côté de la carte (m) : 3,1 cm par point, donc aucune onde de moins de 9,4 cm.
const SIZE := 16.0
const MOST := 64
## Les plus vieux s'effacent quand il reste moins de places que cela.
const FADING := 12
## Une onde vit `LIFE` s et s'efface sur les `DYING` dernières.
const LIFE := 9.0
const DYING := 3.0
const NEAR := 15.0
## Un pied compte à partir de cette profondeur (m).
const STEP_UNDER := 0.015
## Nage : un rond toutes les `STROKE` s au-dessus de `STROKE_FROM` m/s, sinon un faible toutes les `IDLE`.
const STROKE := 0.125
const STROKE_FROM := 0.2
const IDLE := 1.2
const HEARD := 4
## Gerbe : rien en dessous de cette vitesse (m/s) ; part de la vitesse horizontale face à la chute ;
## part de v²/2g que montent les gouttes. Voir `burst_of`. `splash.gd` est taillée pour `BURST_MASS` kg.
const BURST_FROM := 2.1
const FLAT_SHARE := 0.85
const BURST_SHARE := 0.68
const BURST_MASS := 15.0
## Part de la vitesse du corps que gardent les gouttes : elles partent avec lui, pas sur place.
const CARRIED := 0.55
## Un corps lourd ouvre une gerbe plus large, jamais plus haute : `WIDEST` fois au plus.
const WIDEST := 2.2
## Quand la nappe d'une chute atteint cette part, la gerbe de `splash.gd` se tait.
const VEILED := 0.9
## Hauteur d'un rond de nage, en parts de son rayon. Un corps long en cache le premier mètre.
const SWELL := 0.42
## L'eau que chaque brasse blanchit derrière le corps : entre ces vitesses (m/s), à cette part, et éteinte
## en tant de secondes. Vu de dos, le regard tombe trop droit pour que le reflet montre le sillage.
const FROTH_PACE := Vector2(1.0, 2.4)
const FROTH := 0.28
const FROTH_LIFE := 2.4
## Une grande chute ouvre un trou plus large : tant de fois au plus.
const DEEP_RING := 1.7
## Le rond d'une goutte qui retombe s'efface plus vite que les autres (s).
const DROP_LIFE := 2.6
## Un rond que la goutte n'a pas fait à l'heure, passé ce retard (s), n'est plus à faire.
const DROP_LATE := 0.25
## Ce qui reste de la matière des gouttes sous un ciel noir.
const DARK := 0.35
const G := 9.81
## Après une pose, un voyage ou un nouveau corps, rien ne part pendant ce temps (s).
const QUIET := 0.4

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict writeonly image2D map;
// Deux par événement : place depuis le centre, âge, rayon ; puis hauteur, écume et rayon de l'écume.
// La carte : pente (x, z), écume, puis bosse de la surface (1/m), positive sous une crête.
layout(set = 0, binding = 1, std430) restrict readonly buffer Stirs { vec4 stirs[]; };
layout(push_constant, std430) uniform Params { float size; int count; float a; float b; } p;
const float G = 9.81;
const float FILM = 1e-6; // viscosité de l'eau (m²/s) ; un film en surface, le cas courant

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	float pitch = p.size / float(imageSize(map).x);
	vec2 at = (vec2(c) + 0.5) * pitch - 0.5 * p.size;
	vec2 lean = vec2(0.0);
	float froth = 0.0;
	float bump = 0.0;
	for (int i = 0; i < p.count; i++) {
		vec4 e = stirs[2 * i];
		vec4 more = stirs[2 * i + 1];
		vec2 off = at - e.xy;
		float r = length(off) + 0.02;
		if (more.y > 0.0) {
			froth += more.y * exp(-(r * r) / (more.z * more.z));
		}
		float t = e.z;
		// Cauchy-Poisson, loin de la source : ici passe l'onde dont le train va à r / t.
		float phase = G * t * t / (4.0 * r);
		float k = phase / r;
		if (phase < 0.5 || k * pitch > 2.1) {
			continue;
		}
		float ka = k * e.w;
		float damp = 0.5 * t * k * sqrt(FILM * G * t / (4.0 * r));
		float tall = more.x * e.w * e.w * G * t * t / (5.657 * r * r * r) * exp(-0.25 * ka * ka - damp);
		tall *= smoothstep(0.5, 1.5, phase) * smoothstep(2.1, 1.3, k * pitch);
		float slope = tall * (k * sin(phase) + cos(phase) * (ka * ka - 3.0) / r);
		lean -= off / r * slope;
		bump += tall * k * k * cos(phase);
	}
	// Une vague ne se dresse pas au-delà de sa cambrure ; et rien ne s'arrête net au bord de la carte.
	lean /= sqrt(1.0 + dot(lean, lean) / 0.64);
	vec2 rim = abs(at) / (0.5 * p.size);
	float kept = smoothstep(0.99, 0.84, max(rim.x, rim.y));
	imageStore(map, c, vec4(lean, 1.0 - exp(-froth), clamp(bump, -12.0, 12.0)) * kept);
}
"""


class Stir:
	var at := Vector2.ZERO
	var age := 0.0
	var radius := 0.1
	var height := 0.0
	## Baisse quand la liste se remplit, jamais d'un coup.
	var kept := 1.0
	var life := LIFE
	## Part d'eau blanchie en ce point, et son rayon (m) au départ.
	var froth := 0.0
	var wide := 0.1

	func weight() -> float:
		return kept * smoothstep(life, life - minf(DYING, 0.5 * life), age)

	## Des bulles qui remontent : vite blanches, puis de moins en moins.
	func white() -> float:
		return froth * smoothstep(0.0, 0.12, age) * pow(maxf(1.0 - age / FROTH_LIFE, 0.0), 1.5)


## Ce qu'on retient d'un corps d'une image à l'autre.
class Held:
	var rig: Object
	var motor: Object
	var at := Vector2.ZERO
	## Hauteur de la surface au-dessus des pieds (m) ; négative en l'air, `-INF` sans eau.
	var sunk := -INF
	## Vitesse à plat et vitesse verticale, celles de l'image d'avant.
	var pace := Vector2.ZERO
	var wet := false
	var quiet := QUIET
	var stroke := 0.0
	var side := 1.0
	var beat := 0


## `func(at: Vector2) -> float` : la surface de l'eau en ce point (x, z), mer, lac ou vasque, la plus
## haute ; `-INF` sans eau, **et là où le sol la dépasse** : sinon toute côte basse passerait pour de l'eau.
var level := Callable()
var texture := Texture2DRD.new()
## Le centre de la carte, calé sur ses points : sinon l'onde tremble quand le joueur avance.
var center := Vector2.ZERO
var awake := false
## Clarté du ciel, de 0 à 1 : la gerbe luit un peu d'elle-même et ferait des points blancs la nuit.
var daylight := 1.0:
	set(value):
		if value == daylight:
			return
		daylight = clampf(value, 0.0, 1.0)
		_dim()
## Envois à la carte graphique depuis le début, pour la preuve.
var sent := 0
var splash: Node3D = Splash.new()
## La nappe, la colonne et l'écume des vraies chutes.
var burst := Burst.new()
## Faux avec `--water-wake=off` : ni eau blanchie, ni lumière au fond, le sillage d'avant.
var wake := not "--water-wake=off" in OS.get_cmdline_user_args()

var _bodies := {}
var _stirs: Array[Stir] = []
## Ronds à venir des gouttes encore en l'air : [dans combien de temps (s), où, rayon (m)].
var _falls: Array[Array] = []
var _waters: Array[ShaderMaterial] = []
var _drawn := false
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _buffer: RID
var _map: RID
var _set: RID


func _ready() -> void:
	add_child(splash)
	add_child(burst)
	_dim()
	RenderingServer.call_on_render_thread(_create)


## Une nappe qui inclut `water_stir.gdshaderinc`.
func bind(matter: ShaderMaterial) -> void:
	if _waters.has(matter):
		return
	matter.set_shader_parameter("stir_map", texture)
	_waters.append(matter)
	_tell()


## Fait compiler la gerbe derrière le rideau du chargement.
func warm(warmup: Node) -> int:
	return splash.warm(warmup) + burst.warm(warmup)


# --- Les corps ---


## Inscrit un corps ; sans effet s'il l'est déjà. Il se retire seul quand il est libéré.
func add_body(body: Node3D) -> void:
	if not _bodies.has(body):
		_bodies[body] = null


func remove_body(body: Node3D) -> void:
	_bodies.erase(body)


## Un coup de langue. Un rond de 3 à 5 cm est plus fin que la carte : elle en rend un d'une dizaine.
func sip(at: Vector3) -> void:
	_push(Vector2(at.x, at.z), 0.05, 0.007)


## Une image, après le mouvement des corps. `eye` : la place du joueur (x, z).
func follow(eye: Vector2, delta: float) -> void:
	var pitch := SIZE / RES
	center = (eye / pitch).round() * pitch
	for stir in _stirs:
		stir.age += delta
	var near := false
	for body: Variant in _bodies.keys():
		if not is_instance_valid(body):
			_bodies.erase(body)
		elif body.is_inside_tree():
			near = _observe(body, delta) or near
	_drip(delta)
	_fade(delta)
	_carry(delta)
	burst.follow(delta)
	near = near or not _stirs.is_empty() or not _falls.is_empty()
	if near != awake:
		awake = near
		woke.emit(awake)
	_draw()


## Change d'origine : la carte ne garde rien, il suffit de déplacer les événements.
func recentre(shift: Vector2) -> void:
	for stir in _stirs:
		stir.at -= shift
	for held: Held in _bodies.values():
		if held != null:
			held.at -= shift
	center -= shift
	_still()
	_tell()


## Voyage, mort et reprise : l'eau est lisse, et l'arrivée ne la remue pas.
func clear() -> void:
	_stirs.clear()
	for body: Variant in _bodies.keys():
		_bodies[body] = null
	_still()


## Suit un corps ; vrai s'il est dans l'eau ou juste au-dessus.
func _observe(body: Node3D, delta: float) -> bool:
	var able: Object = body.motor
	var at: Vector2 = able.position
	var top := _level(at)
	var sunk: float = top - able.height
	var held: Held = _bodies[body]
	# Une image ne porte pas un corps si loin : il a été posé là. `move_to` refait aussi `motor`.
	var reach := 1.0
	if held != null:
		reach += 3.0 * delta * maxf(held.pace.length(), Vector2(able.speed, able.rise).length())
	if held == null or held.motor != able or held.at.distance_to(at) > reach:
		held = Held.new()
		held.motor = able
		held.at = at
		held.wet = sunk > _enter_at(body)
		_bodies[body] = held
	if held.rig != body.rig:
		held.rig = body.rig
		Trail.listen(body, _on_footfall)
	held.quiet = maxf(held.quiet - delta, 0.0)
	_cross(body, held, Vector3(at.x, top, at.y), sunk, delta)
	if held.wet and able.swimming:
		_swim(body, held, top, sunk, delta)
	else:
		held.stroke = 0.0
	held.at = at
	held.sunk = sunk
	held.pace = Vector2(able.speed, able.rise)
	return sunk > -NEAR


## Profondeur des pieds à partir de laquelle un corps est entré. Il n'est ressorti qu'à zéro : entre
## les deux, un corps qui oscille au bord ne fait ni entrée ni sortie.
func _enter_at(body: Node3D) -> float:
	return clampf(0.15 * body.plan.hip_height, 0.03, 0.12)


## Le corps passe la surface. La vitesse est celle de l'image d'avant : au contact, elle est déjà perdue.
func _cross(body: Node3D, held: Held, at: Vector3, sunk: float, delta: float) -> void:
	var enter := _enter_at(body)
	if held.wet == (sunk > (0.0 if held.wet else enter)):
		return
	held.wet = not held.wet
	# Une nappe qui apparaît ou disparaît sous un corps immobile n'est pas une entrée.
	var before := held.sunk if held.sunk > -INF else 0.0
	var gone := absf((sunk if sunk > -INF else 0.0) - before)
	if held.quiet > 0.0 or gone > 1.5 * enter + 0.05 + 3.0 * delta * held.pace.length():
		return
	var pace := held.pace.length()
	var hip: float = body.plan.hip_height
	var radius := clampf(0.3 * hip, 0.08, 0.4)
	var force := clampf(pace / 5.0, 0.05, 1.0)
	var way := Vector2(at.x, at.z)
	if not held.wet:
		at.y = at.y if sunk > -INF else body.motor.height
		_push(way, radius, radius * (0.1 + 0.4 * force))
		# L'eau qu'il emporte retombe : la moitié de ce qu'une entrée ferait gicler.
		_burst(at, 0.6 * held.pace, body.motor)
		touched.emit(&"leave", at, force, body)
		return
	var over := 0.0
	if burst.enabled:
		over = Burst.over(Burst.energy(body.motor.mass, held.pace.x, held.pace.y))
	radius *= lerpf(1.0, DEEP_RING, over)
	_push(way, radius, radius * (0.12 + 0.6 * force))
	var before_it := burst.get_child_count()
	var drift: Vector3 = Vector3(sin(body.motor.heading), 0.0, cos(body.motor.heading)) * held.pace.x * CARRIED
	_falls.append_array(burst.launch(at, body.motor, held.pace, drift, center))
	var veil := 0.0
	if burst.get_child_count() > before_it:
		veil = Burst.sheet(body.motor.mass, held.pace.x, held.pace.y)
	_burst(at, held.pace, body.motor, veil)
	touched.emit(&"enter", at, force + over, body)


## Force à donner à `splash.gd` pour une vitesse à plat et une chute (m/s) ; 0 : pas de gerbe. Sa
## hauteur vaut, en moyenne sur ses gouttes les plus hautes, 0,155 + 0,30 f + 0,36 f² (tirage de
## `water_stir_proof.gd`) : on la règle sur une part de v²/2g, la chute comptant plus que la course.
## `size` : voir `size_of` ; un petit corps gicle dès une vitesse plus basse, mais moins haut.
static func burst_of(flat: float, rise: float, size := 1.0) -> float:
	if Vector2(flat, rise).length() < BURST_FROM * sqrt(size):
		return 0.0
	var tall := BURST_SHARE * (rise * rise + pow(FLAT_SHARE * flat, 2.0)) / (2.0 * G)
	var root := sqrt(maxf(0.09 + 1.44 * (tall - 0.155), 0.0))
	return clampf((root - 0.30) / 0.72, 0.05, 1.0)


## La taille d'un corps, en longueur, contre celui pour qui la gerbe est taillée. Un corps plus lourd
## garde la gerbe entière : plus haute, elle passerait v²/2g.
static func size_of(mass: float) -> float:
	return clampf(pow(maxf(mass, 0.0) / BURST_MASS, 1.0 / 3.0), 0.2, 1.0)


## La gerbe de `splash.gd`, ramenée à la taille du corps avant que sa première goutte parte : hauteur
## et largeur suivent la taille, donc vitesse et durée sa racine. Elle avance avec lui (`_carry`).
## `veil` : part de la nappe levée par la même chute, qui a ses propres gouttes. Celles-ci lui cèdent la
## place : des grains tous pareils, que le flou de mouvement changeait en losanges rayés.
func _burst(at: Vector3, pace: Vector2, able: Object, veil := 0.0) -> void:
	var size := size_of(able.mass)
	var force := burst_of(pace.x, pace.y, size)
	if force <= 0.0 or veil >= VEILED:
		return
	splash.burst(at, force, _tune.bind(size, pace.x, able, 1.0 - veil / VEILED))


## Un émetteur, avant qu'il parte.
func _tune(drops: CPUParticles3D, size: float, flat: float, able: Object, share: float) -> void:
	drops.local_coords = true
	drops.set_meta(&"drift", Vector3(sin(able.heading), 0.0, cos(able.heading)) * flat * CARRIED)
	var wide := clampf(pow(able.mass / BURST_MASS, 1.0 / 3.0), 1.0, WIDEST)
	if wide > 1.0:
		var half := drops.emission_sphere_radius
		drops.rotation.y = able.heading
		drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		drops.emission_box_extents = Vector3(half * wide, half, half * wide * 1.5)
		drops.amount = roundi(drops.amount * wide)
	drops.amount = maxi(roundi(drops.amount * share), 4)
	if size == 1.0:
		return
	drops.amount = maxi(roundi(drops.amount * pow(size, 1.5)), 4)
	drops.emission_sphere_radius *= size
	drops.initial_velocity_min *= sqrt(size)
	drops.initial_velocity_max *= sqrt(size)
	drops.lifetime *= sqrt(size)
	var fine := maxf(size, 0.35)
	drops.scale_amount_min *= fine
	drops.scale_amount_max *= fine


## Les gouttes volent d'un bloc avec l'élan du corps ; leur chute, elle, est celle de l'émetteur.
func _carry(delta: float) -> void:
	for child in splash.get_children():
		child.position += child.get_meta(&"drift", Vector3.ZERO) * delta


## Le sillage : des ronds rapprochés, posés là où le corps était à leur instant.
func _swim(body: Node3D, held: Held, top: float, sunk: float, delta: float) -> void:
	var able: Object = body.motor
	var hip: float = body.plan.hip_height
	var fast: bool = able.speed > STROKE_FROM
	var every := STROKE if fast else IDLE
	# Sous l'eau, la surface ne sent plus rien à une demi-hauteur de hanche de profondeur.
	var felt := exp(-maxf(sunk - able.draft, 0.0) / (0.4 * hip))
	# Un corps qui flottait a attendu plus longtemps que cela : il ne rattrape rien en se mettant à nager.
	held.stroke = minf(held.stroke, every) + delta
	while held.stroke >= every:
		held.stroke -= every
		if held.quiet > 0.0 or felt < 0.1:
			continue
		var ahead: Vector2 = Vector2(sin(able.heading), cos(able.heading))
		held.side = -held.side
		var at: Vector2 = able.position.lerp(held.at, clampf(held.stroke / delta, 0.0, 1.0))
		at += ahead * 0.5 * hip + Vector2(ahead.y, -ahead.x) * held.side * 0.04 * hip
		var radius := clampf(0.18 * hip, 0.06, 0.4)
		var force := felt * (clampf(able.speed / 2.0, 0.1, 1.0) if fast else 0.1)
		var push := clampf(able.speed / 0.9, 0.5, 1.4) if fast else 0.35
		var stir := _push(at, radius, SWELL * radius * push * felt, held.stroke)
		if wake and stir != null:
			stir.froth = FROTH * felt * smoothstep(FROTH_PACE.x, FROTH_PACE.y, able.speed) * clampf(hip / 0.5, 0.0, 1.0)
			stir.wide = clampf(0.30 * hip, 0.08, 0.4)
		held.beat += 1
		if held.beat % HEARD == 1:
			touched.emit(&"stroke", Vector3(at.x, top, at.y), force, body)


func _on_footfall(at: Vector3, _normal: Vector3, _yaw: float, radius: float, body: Node3D) -> void:
	var held: Held = _bodies.get(body)
	if held == null or held.quiet > 0.0 or body.motor.swimming:
		return
	var top := _level(Vector2(at.x, at.z))
	var under := top - at.y
	if under <= STEP_UNDER:
		return
	# C'est la patte qui perce la surface : plus le pied est profond, moins l'appui se voit.
	var pace := clampf(body.motor.speed / 3.0, 0.0, 1.0)
	var force: float = lerpf(0.2, 1.0, pace) * exp(-under / (1.2 * body.plan.hip_height))
	var wide := clampf(radius * 1.6, 0.05, 0.25)
	_push(Vector2(at.x, at.z), wide, wide * 0.7 * force)
	touched.emit(&"step", Vector3(at.x, top, at.z), force, body)


func _level(at: Vector2) -> float:
	return level.call(at) if level.is_valid() else -INF


# --- Les événements ---


## Les grosses gouttes d'une chute retombent, chacune à son heure.
func _drip(delta: float) -> void:
	if _falls.is_empty():
		return
	var left: Array[Array] = []
	for fall: Array in _falls:
		fall[0] -= delta
		if fall[0] > 0.0:
			left.append(fall)
		elif fall[0] > -DROP_LATE and _level(fall[1]) > -INF:
			_push(fall[1], fall[2], 0.3 * fall[2], -fall[0], DROP_LIFE)
	_falls = left


## Loin de la carte, un événement ne prendrait que la place d'un autre : nul.
func _push(at: Vector2, radius: float, height: float, age := 0.0, life := LIFE) -> Stir:
	var off := (at - center).abs()
	if maxf(off.x, off.y) > 0.5 * SIZE + 2.0:
		return null
	var stir := Stir.new()
	stir.at = at
	stir.age = age
	stir.radius = radius
	stir.height = height
	stir.life = life
	_stirs.append(stir)
	if _stirs.size() > MOST:
		_stirs.pop_front()
	return stir


## Les plus vieux cèdent la place avant qu'elle manque ; les ondes finies partent.
func _fade(delta: float) -> void:
	var count := _stirs.size()
	for i in count:
		var room := clampf(float(MOST - count + i) / FADING, 0.0, 1.0)
		if _stirs[i].kept > room:
			_stirs[i].kept = move_toward(_stirs[i].kept, room, 3.0 * delta)
	_stirs = _stirs.filter(func(stir: Stir) -> bool: return stir.age < stir.life)


## Les gouttes encore en l'air partent : elles resteraient à leur ancienne place.
func _still() -> void:
	for child in splash.get_children():
		child.queue_free()
	burst.clear()
	_falls.clear()


func _dim() -> void:
	burst.daylight = daylight
	for part: StringName in [&"_drop", &"_spray"]:
		var mesh: Variant = splash.get(part)
		if mesh is PrimitiveMesh:
			var matter: StandardMaterial3D = mesh.material
			matter.emission_energy_multiplier = daylight
			# Éclairées par la lune sur une eau noire, elles paraissaient allumées.
			matter.albedo_color.a = (0.6 if part == &"_drop" else 1.0) * lerpf(DARK, 1.0, daylight)


# --- La carte ---


## Sans événement, rien n'est envoyé ; la nappe cesse de lire la carte, qu'il n'y a pas à effacer.
func _draw() -> void:
	if _stirs.is_empty():
		if _drawn:
			_drawn = false
			_tell()
		return
	_drawn = true
	sent += 1
	_tell()
	RenderingServer.call_on_render_thread(_dispatch.bind(_table(), _stirs.size()))


func _table() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for stir in _stirs:
		var off := stir.at - center
		out.append_array([off.x, off.y, stir.age, stir.radius, stir.height * stir.weight(), stir.white() * stir.kept, stir.wide * (1.0 + 0.5 * sqrt(stir.age)), 0.0])
	return out


func _tell() -> void:
	var frame := Vector4(center.x, center.y, SIZE, 1.0 if _drawn else 0.0)
	for matter in _waters:
		matter.set_shader_parameter("stir_frame", frame)
		matter.set_shader_parameter("stir_focus", daylight if wake else 0.0)


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return # sans affichage
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("water stir: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var info := RDTextureFormat.new()
	info.width = RES
	info.height = RES
	info.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	info.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	_map = _rd.texture_create(info, RDTextureView.new())
	_rd.texture_clear(_map, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_buffer = _rd.storage_buffer_create(MOST * 32)
	var uniforms: Array[RDUniform] = []
	for index in 2:
		var entry := RDUniform.new()
		entry.binding = index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER if index else RenderingDevice.UNIFORM_TYPE_IMAGE
		entry.add_id(_buffer if index else _map)
		uniforms.append(entry)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	texture.texture_rd_rid = _map


func _dispatch(table: PackedFloat32Array, count: int) -> void:
	if not _set.is_valid():
		return
	_rd.buffer_update(_buffer, 0, table.size() * 4, table.to_byte_array())
	var push := PackedFloat32Array([SIZE, 0.0, 0.0, 0.0]).to_byte_array()
	push.encode_s32(4, count)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, RES / 8, RES / 8, 1)
	_rd.compute_list_end()


func _exit_tree() -> void:
	texture.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free_all)


func _free_all() -> void:
	if _rd == null:
		return
	for rid: RID in [_set, _buffer, _pipeline, _shader, _map]:
		if rid.is_valid():
			_rd.free_rid(rid)
