extends RefCounted
## Ce que le corps touche : l'herbe qui le cache (dite à la règle par `ShoreSim.look`) et le
## frottement contre un obstacle. Avec `--trace-senses`, compte aussi les sons branchés.

const Place := preload("res://landscape/place.gd")
const Ground := preload("res://landscape/ground.gd")
## Hauteur, en m, des grands brins d'une touffe (`cover.gd`) avant la vigueur du lieu.
const GRASS_BLADE := 0.34
const REED_BLADE := 0.95
## Neige (m) au-delà de laquelle le pré ne cache plus rien.
const DEEP_SNOW := 0.06
## Images sans contact tolérées avant de dire qu'on a quitté l'obstacle.
const LET_GO := 2
## Secondes entre deux bilans de la trace.
const TALLY_EVERY := 10.0

var trace := false
var _apart := LET_GO + 1
var _was := Vector2.INF
var _counts := {}
var _next := 0.0


## Hauteur de l'herbe ou des roseaux au point `at`, en m, telle qu'on la voit : mêmes poids et même
## vigueur que `grass.gdshader`. Zéro dans l'eau, sur la roche, sous une neige épaisse.
static func grass_height(land: Node3D, at: Vector2) -> float:
	var snow: float = land.weather.sky.director.state.snow_depth
	if land.depth_at(at) > 0.02 or snow > DEEP_SNOW:
		return 0.0
	var ground: Node3D = land.ground
	var a: Vector4 = ground.sample(at.x, at.y)
	var b: Vector4 = ground.sample_extra(at.x, at.y)
	var over: float = a.x - ground.water_y(at.y) - land.river.rise
	var open := 1.0 - _glade(land, at)
	var factor: float = Place.get_value("grass_tall")
	var reeds := (
		smoothstep(-0.30, -0.05, over)
		* smoothstep(0.42, 0.12, over)
		* smoothstep(0.50, 0.62, b.w)
		* (1.0 - a.w)
		* open
	)
	if reeds > 0.3 and float(Place.get_value("reeds")) > 0.0:
		return REED_BLADE * factor
	var meadow := (
		smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7)
		* (1.0 - a.w)
		* lerpf(0.28, 1.0, smoothstep(0.20, 0.38, b.w + a.y * 0.25))
		* smoothstep(1.05, 0.55, Vector2(b.x, b.y).length())
		* minf(float(Place.get_value("meadow")), 1.0)
		* open
	)
	# Un pré clairsemé (désert, roche) ne cache personne.
	if meadow <= 0.5 or float(Place.get_value("grass")) < 0.3:
		return 0.0
	var vigor := clampf(0.60 + 0.75 * a.y + 0.9 * (b.w - 0.4), 0.28, 1.4)
	return GRASS_BLADE * vigor * factor * (1.0 - 0.35 * clampf(snow / 0.09, 0.0, 1.0))


## La part de clairière (`undergrowth.gd`) : l'herbe n'y est pas semée.
static func _glade(land: Node3D, at: Vector2) -> float:
	var map: Image = land.undergrowth._glades
	var spot := Vector2i(((at / Ground.NEAR_SIZE + Vector2.ONE * 0.5) * map.get_width()).floor())
	if spot.x < 0 or spot.y < 0 or spot.x >= map.get_width() or spot.y >= map.get_height():
		return 0.0
	return map.get_pixelv(spot).r


## À chaque image où le corps du joueur est à terre. `at` : où il était ; `clear` : où l'obstacle
## le remet (égal à `at` sans contact) ; `matter` : ce qu'on entend. Un choc au contact, puis le
## raclement à la vitesse réelle de glissement : un corps bloqué de face ne racle pas.
func rub(
	ambience: Node,
	at: Vector2,
	clear: Vector2,
	forward: Vector2,
	speed: float,
	mass: float,
	delta: float,
	matter := &"pierre"
) -> void:
	if clear == at:
		_apart += 1
		return
	var normal := (clear - at).normalized()
	if _apart > LET_GO:
		var head_on := speed * maxf(-forward.dot(normal), 0.0)
		ambience.bump(head_on, matter, mass)
		note(&"bump", head_on)
		note(StringName("bump_%s" % matter))
		_was = clear
	var moved := (clear - _was) / maxf(delta * (mini(_apart, LET_GO) + 1), 0.001)
	# Un saut d'un obstacle à un autre ne va pas plus vite que le corps.
	var slide := minf((moved - normal * moved.dot(normal)).length(), speed)
	ambience.scrape(slide, matter, mass)
	note(&"scrape", slide)
	_was = clear
	_apart = 0


## Le corps n'est plus à terre : le prochain contact sera un nouveau choc.
func lift() -> void:
	_apart = LET_GO + 1


## Trace des essais : compte par son (et par valeur extrême), sans effet en jeu normal.
func note(what: StringName, value := 0.0) -> void:
	if not trace:
		return
	if not _counts.has(what):
		_counts[what] = [0, value, value]
		print("SENSES: first %s %.2f" % [what, value])
	var entry: Array = _counts[what]
	entry[0] += 1
	entry[1] = minf(entry[1], value)
	entry[2] = maxf(entry[2], value)


func tally(time: float, extra := "") -> void:
	if not trace or time < _next:
		return
	_next = time + TALLY_EVERY
	var parts := PackedStringArray()
	for what: StringName in _counts:
		var entry: Array = _counts[what]
		parts.append("%s n=%d [%.2f..%.2f]" % [what, entry[0], entry[1], entry[2]])
	print("SENSES: %5.1f s %s %s" % [time, ", ".join(parts), extra])
