extends Node
## Le son de la planète vue de haut (spec 033) : l'écran « Où naître ? » et le satellite.
##   watch(view, spot)   à chaque image, une fois la planète montrée ; `view` : un `PlanetView`,
##                       `spot` : le lieu désigné (m, monde), ou `NOWHERE`
##   follow(high, place, named)   la même chose à la main, pour les preuves
## Aucune règle : il lit la hauteur et le lieu. Dès qu'on ne l'appelle plus, il se tait en `OUT_S`.
##
## Rien ne tourne en fond : ce sont des bouffées tirées une à une. Chacune prend un passage au
## hasard dans une boucle de la banque, avec sa durée, sa forme et sa hauteur, puis laisse un creux.

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const Biomes := preload("res://audio/ambience/open_biomes.gd")

const NOWHERE := Vector2.INF
const WORLD := &"World"
const BUS := &"WorldPlanet"
## Plus de hauteur du tout, puis au plus près (m) : le vent prend du corps entre les deux.
const FAR := 30000.0
const NEAR := 6000.0
## En dessous, le lieu regardé commence à s'entendre, même si rien n'est désigné (m).
const PLACE_FROM := 14000.0
const IN_S := 2.0
## Le voile du monde ouvert tombe en 0,35 s, puis l'écran s'en va.
const OUT_S := 0.35
## Images sans appel avant de se taire.
const PATIENCE := 3
## Ce qui sonnait quitte l'oreille en ce temps quand le lieu change.
const RELEASE_S := 2.2
## Un lieu doit tenir ce temps sous l'œil pour être pris : un survol ne déclenche rien.
const SETTLE_S := 0.4
const READ_S := 0.25
## Filtre du lointain (Hz). Jamais plus sourd : on se croirait sous l'eau.
const CUT := Vector2(2800.0, 3600.0)
## Le grave qui gronde seul fait, lui aussi, une oreille sous l'eau (Hz).
const LOW_CUT := 110.0

## Bouffées de vent, de loin puis de près : durée (s), creux qui suit (s), niveau (dB, efficace).
const AIR_LENGTH := [Vector2(4.0, 9.0), Vector2(5.0, 12.0)]
const AIR_GAP := [Vector2(7.0, 17.0), Vector2(1.5, 5.0)]
const AIR_DB := [-45.0, -39.0]
## Écart de force d'une bouffée à l'autre (dB).
const AIR_UNEVEN := Vector2(-6.0, 1.5)
## Le vent s'efface d'autant sous la trace d'un lieu (dB).
const AIR_YIELD := -3.0
const PLACE_LENGTH := Vector2(4.5, 9.0)
const PLACE_GAP := Vector2(0.6, 3.0)
## Part d'une vague qui s'entend : son retrait se perd, la suivante peut venir par-dessus.
const WAVE_BODY := 0.8
const PLACE_DB := -37.0
const PLACE_UNEVEN := Vector2(-4.0, 1.0)
## Gain au plus : un passage presque vide n'est pas remonté jusqu'au bruit.
const MOST_GAIN := 1.0

const HIGH_AIR := "altitude"
const LOW_AIR := "wind"
## Matière d'un lieu : sons de la banque, correction de niveau (dB) ; puis, pour celles qui n'ont
## presque rien au-dessus de 400 Hz, le souffle de `HIGH_AIR` qui les double : niveau (dB), hauteur.
const MATTERS := {
	"mer": [["ouvert-vague_0", "ouvert-vague_2", "ouvert-vague_4", "ouvert-vague_7"], 0.0],
	"lac": [["ouvert-houle"], 2.0],
	"glace": [["snowfall"], 2.5, -2.0, 1.3],
	"sable": [["ouvert-sable"], -0.5],
	"herbe": [["ouvert-herbe"], 1.0],
	"aiguilles": [["ouvert-aiguilles"], 3.0],
	"feuilles": [["ouvert-feuilles"], 1.0],
	"dures": [["ouvert-dures"], 2.5],
	"roche": [["ouvert-roche"], 4.5, -5.0, 0.8],
}
## Ce qui sonne dans chaque biome, dans l'ordre d'`open_biomes.gd`.
const LAND := [
	{"glace": 1.0},
	{"glace": 0.6, "roche": 0.4},
	{"aiguilles": 1.0},
	{"feuilles": 1.0},
	{"feuilles": 1.0},
	{"herbe": 1.0},
	{"dures": 1.0},
	{"herbe": 0.8, "dures": 0.2},
	{"sable": 1.0},
	{"herbe": 1.0},
	{"herbe": 0.6, "sable": 0.4},
	{"roche": 1.0},
]
## L'eau porte plus loin que ce qui pousse.
const WATER_WEIGHT := 1.6
## Cercles où la carte est lue autour du point regardé (m).
const RINGS := 3
const RING_NAMED := 260.0
const RING_SHARE := 0.05
const RING := Vector2(60.0, 600.0)
## Pas de l'enveloppe d'un son, pour choisir où y entrer (s).
const STEP_S := 0.5


## Une bouffée en cours.
class Gust:
	var player: AudioStreamPlayer
	var sound := ""
	var entry := 0.0
	var matter := ""
	var length := 6.0
	var rise := 0.4
	var gain := 0.1
	## Une vague a déjà sa forme ; une bouffée de vent la reçoit ici.
	var shaped := true
	var age := 0.0
	var released := -1.0

	func level() -> float:
		var out := gain
		if shaped:
			out *= swell(clampf(age / length, 0.0, 1.0), rise)
		if released >= 0.0:
			out *= 1.0 - smoothstep(0.0, RELEASE_S, released)
		return out

	## La forme d'une bouffée : elle monte jusqu'à `crest` (part de sa durée), puis retombe.
	static func swell(x: float, crest: float) -> float:
		var side := x / crest if x < crest else (1.0 - x) / (1.0 - crest)
		return pow(sin(side * PI * 0.5), 2.0)

	func is_over() -> bool:
		return age >= length or released >= RELEASE_S


var _filter: AudioEffectLowPassFilter
var _bank := Bank.new()
var _gusts: Array[Gust] = []
var _presence := 0.0
var _unseen := PATIENCE + 1
var _near := 0.0
## Part du lieu : 0 on n'en entend rien, 1 il est là.
var _here := 0.0
var _place := {}
var _candidate := ""
var _held := 0.0
var _main := ""
## Le lieu pris : sa matière et, s'il est désigné, lequel.
var _told := ""
var _named := false
var _next_air := 0.0
var _next_place := 0.0
var _read_in := 0.0
var _last_spot := NOWHERE
var _read_place := {}
## Enveloppe de chaque son déjà joué, et ses derniers points d'entrée.
var _shapes := {}
var _entries := {}
var _asked := {}


func _ready() -> void:
	Mix.bus(WORLD)
	_filter = Mix.bus(BUS)
	var index := AudioServer.get_bus_index(BUS)
	AudioServer.set_bus_volume_db(index, 0.0)
	AudioServer.set_bus_send(index, WORLD)
	if AudioServer.get_bus_effect_count(index) < 2:
		var low := AudioEffectHighPassFilter.new()
		low.cutoff_hz = LOW_CUT
		low.resonance = 0.5
		AudioServer.add_bus_effect(index, low)
	_ask([HIGH_AIR, LOW_AIR])


func _exit_tree() -> void:
	_bank.cancel()


func watch(view: Node3D, spot := NOWHERE) -> void:
	_read_in -= get_process_delta_time()
	if _read_in <= 0.0 or spot != _last_spot:
		_read_in = READ_S
		_last_spot = spot
		var named := spot.is_finite()
		var at := spot if named else Vector2(view.orbit.x, view.orbit.y)
		var ring := clampf(view.orbit.high * RING_SHARE, RING.x, RING.y)
		_read_place = read_place(view.data, at, RING_NAMED if named else ring)
	follow(view.orbit.high, _read_place, spot.is_finite())


## `place` : poids de chaque matière (`read_place`).
func follow(high: float, place: Dictionary, named := false) -> void:
	_unseen = 0
	_near = 1.0 - smoothstep(log(NEAR), log(FAR), log(maxf(high, 1.0)))
	_here = 1.0 - smoothstep(log(NEAR), log(PLACE_FROM), log(maxf(high, 1.0)))
	if named:
		_here = 1.0
	_place = place
	_named = named


## Ce qu'il y a autour de `at` sur la carte de la planète : le poids de chaque matière.
static func read_place(data: Object, at: Vector2, ring: float) -> Dictionary:
	var out := {}
	var climate: PackedByteArray = data.climate
	var ground: PackedByteArray = data.ground_kind
	if climate.is_empty() or ground.is_empty():
		return out
	var spots: Array[Vector2] = [at]
	for r in RINGS:
		for k in 8:
			spots.append(at + Vector2.from_angle(TAU * (k + 0.5 * r) / 8.0) * ring * (r + 1))
	for spot in spots:
		var cell: int = data._cell_at(spot.x, spot.y) * 4
		var share := 1.0 / spots.size()
		if ground[cell] == 1:
			_add(out, "mer", share * WATER_WEIGHT)
		elif ground[cell] == 2:
			_add(out, "lac", share * WATER_WEIGHT)
		else:
			var land: Dictionary = LAND[mini(climate[cell + 3], LAND.size() - 1)]
			for matter: String in land:
				_add(out, matter, share * land[matter])
	return out


static func _add(out: Dictionary, matter: String, weight: float) -> void:
	out[matter] = float(out.get(matter, 0.0)) + weight


## Les deux matières les plus fortes, la première d'abord ; la seconde seulement si elle compte.
static func strongest(place: Dictionary) -> Array[String]:
	var names: Array[String] = []
	names.assign(place.keys())
	names.sort_custom(func(a: String, b: String) -> bool: return place[a] > place[b])
	if names.size() > 1 and place[names[1]] < 0.35 * place[names[0]]:
		names.resize(1)
	return names.slice(0, 2)


func _process(delta: float) -> void:
	_unseen += 1
	var heard := _unseen <= PATIENCE
	_presence = move_toward(_presence, 1.0 if heard else 0.0, delta / (IN_S if heard else OUT_S))
	if _presence <= 0.0:
		_hush()
		return
	_filter.cutoff_hz = CUT.x * pow(CUT.y / CUT.x, _near)
	_settle(delta)
	if heard:
		_blow(delta)
	var all := smoothstep(0.0, 1.0, _presence)
	for i in range(_gusts.size() - 1, -1, -1):
		var gust := _gusts[i]
		gust.age += delta * gust.player.pitch_scale
		if gust.released >= 0.0:
			gust.released += delta
		if gust.is_over():
			gust.player.queue_free()
			_gusts.remove_at(i)
		else:
			gust.player.volume_db = linear_to_db(maxf(gust.level() * all, 0.00001))


func _hush() -> void:
	for gust in _gusts:
		gust.player.queue_free()
	_gusts.clear()
	_next_air = 0.0
	_next_place = 0.0
	_main = ""
	_told = ""
	_candidate = ""


## Prend le lieu quand il a tenu assez longtemps ; ce qui n'est plus sous l'œil s'éteint.
func _settle(delta: float) -> void:
	var names := strongest(_place)
	var first := names[0] if _here > 0.05 and not names.is_empty() else ""
	# Deux lieux désignés de même matière restent deux lieux : le second se fait entendre aussi.
	var key := first + (str(_place.hash()) if _named else "")
	if key != _candidate:
		_candidate = key
		_held = 0.0
	_held += delta
	if key == _told or _held < SETTLE_S:
		return
	_told = key
	_main = first
	_next_place = 0.0
	for gust in _gusts:
		if gust.matter != "" and gust.released < 0.0 and (_named or gust.matter not in names):
			gust.released = 0.0
	for matter in names if first != "" else []:
		_ask(MATTERS[matter][0])


## Demande des sons à la banque, une fois chacun, quand on en a besoin et pas avant.
func _ask(names: Array) -> void:
	var wanted: Array[String] = []
	wanted.assign(names.filter(func(name: String) -> bool: return not _asked.has(name)))
	for name in wanted:
		_asked[name] = true
	if not wanted.is_empty():
		Bank.prepare(wanted)


func _blow(delta: float) -> void:
	_next_air -= delta
	if _next_air <= 0.0:
		var low := randf() < smoothstep(0.1, 0.9, _near)
		var db := lerpf(AIR_DB[0], AIR_DB[1], _near) + AIR_YIELD * _here
		db += randf_range(AIR_UNEVEN.x, AIR_UNEVEN.y)
		var length := _between(AIR_LENGTH)
		if _gust(LOW_AIR if low else HIGH_AIR, "", length, db):
			_next_air = length + _between(AIR_GAP)
	_next_place -= delta
	if _main != "" and _next_place <= 0.0:
		var names := strongest(_place)
		if names.is_empty():
			return
		var matter := names[0]
		if names.size() > 1:
			var total: float = _place[names[0]] + _place[names[1]]
			# Un lieu qu'on vient de désigner se dit d'abord par ce qui le marque le plus.
			if _held > 6.0 and randf() * total > _place[names[0]]:
				matter = names[1]
		var db: float = PLACE_DB + MATTERS[matter][1] + linear_to_db(maxf(_here, 0.05))
		db += randf_range(PLACE_UNEVEN.x, PLACE_UNEVEN.y)
		var length := randf_range(PLACE_LENGTH.x, PLACE_LENGTH.y)
		var sounds: Array = MATTERS[matter][0]
		if _gust(_draw(sounds), matter, length, db):
			var gust := _gusts[-1]
			_next_place = gust.length / gust.player.pitch_scale
			if not gust.shaped:
				_next_place *= WAVE_BODY
			_next_place += randf_range(PLACE_GAP.x, PLACE_GAP.y)
			if MATTERS[matter].size() > 2:
				var over: float = MATTERS[matter][3]
				if _gust(HIGH_AIR, matter, length * over, db + MATTERS[matter][2], over):
					_gusts[-1].rise = gust.rise


func _between(ends: Array) -> float:
	return lerpf(randf_range(ends[0].x, ends[0].y), randf_range(ends[1].x, ends[1].y), _near)


## Un son de la liste, jamais le dernier entendu quand il y a le choix.
func _draw(sounds: Array) -> String:
	var free := sounds.filter(func(name: String) -> bool: return name != _entries.get("last"))
	var name: String = (free if not free.is_empty() else sounds).pick_random()
	_entries["last"] = name
	return name


## `false` si le son n'est pas encore prêt : on revient le voir à l'image suivante.
func _gust(name: String, matter: String, length: float, db: float, pitch := 1.0) -> bool:
	_ask([name])
	var stream := _bank.fetch(name)
	if stream == null:
		return false
	var gust := Gust.new()
	gust.sound = name
	gust.matter = matter
	gust.shaped = stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
	gust.length = length if gust.shaped else stream.get_length()
	gust.rise = randf_range(0.3, 0.65)
	var from := 0.0
	var force := 0.0
	var shape := _shape_of(name, stream)
	if gust.shaped:
		# Le meilleur de quelques points d'entrée : jamais dans un blanc de la boucle, ni là où
		# l'on vient d'entrer.
		for _try in 10:
			var at := randf() * stream.get_length()
			var there := _force(shape, at, gust.length, gust.rise)
			if absf(at - float(_entries.get(name, -100.0))) < 3.0:
				there *= 0.5
			if there > force:
				force = there
				from = at
		_entries[name] = from
	else:
		force = _force(shape, 0.0, gust.length, 0.0)
	gust.gain = minf(db_to_linear(db) / maxf(force, 0.001), MOST_GAIN)
	gust.entry = from
	gust.player = Mix.loop(self, stream, BUS)
	var bend := randf_range(0.92, 1.06) if gust.shaped else randf_range(0.84, 0.95)
	gust.player.pitch_scale = pitch * bend
	gust.player.play(from)
	_gusts.append(gust)
	return true


## Force du son par demi-seconde, mesurée une fois ; quelques centaines de points suffisent.
func _shape_of(name: String, stream: AudioStreamWAV) -> PackedFloat32Array:
	if _shapes.has(name):
		return _shapes[name]
	var data := stream.data
	var frames := data.size() / 4
	var step := int(STEP_S * stream.mix_rate)
	var out := PackedFloat32Array()
	for start in range(0, frames - step / 2, step):
		var sum := 0.0
		var count := 0
		for i in range(start, mini(start + step, frames), 61):
			var value := data.decode_s16(i * 4) / 32768.0
			sum += value * value
			count += 1
		out.append(sum / maxi(count, 1))
	_shapes[name] = out
	return out


## Force entendue d'un passage : ce qui tombe sous la crête de la bouffée compte le plus, pour
## qu'un blanc de la boucle n'y vienne pas. `rise` nul : un son qui a déjà sa forme.
static func _force(shape: PackedFloat32Array, from: float, length: float, rise: float) -> float:
	var sum := 0.0
	var total := 0.0
	var count := maxi(int(length / STEP_S), 1)
	for k in count:
		var weight := Gust.swell((k + 0.5) / count, rise) if rise > 0.0 else 1.0
		sum += weight * shape[(int(from / STEP_S) + k) % shape.size()]
		total += weight
	return sqrt(sum / total)
