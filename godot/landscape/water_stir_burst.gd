extends Node3D
## L'eau qu'une vraie chute soulève (spec 032) : une nappe claire qui se déchire en filets puis en gouttes ;
## pour un gros corps, le jet qui remonte quand le trou d'eau se referme ; et l'écume qui reste. Rendu
## seulement. `water_stir.gd` décide quand ; la loi est ici. `splash.gd` garde les petites entrées,
## et se tait à mesure que la nappe se lève.
##
## Regardé avant d'écrire (Wikimedia Commons, rien de copié) : « Splashing water 1 » et « 3 » (la même chute
## d'un caillou : une couronne claire à travers laquelle on voit l'étang, bordée de perles brillantes ; puis un
## jet clair et grumeleux), « Agua velocidad disparo elevada » (un filet d'eau : bords épais, milieu
## transparent), « Dock jumping splash » (un labrador : l'eau hachée, elle, est blanche). Les phases dans
## l'ordre : Rohilla et coll. 2025, « Mastering the Manu ».

const SHEET := preload("shaders/water_stir_sheet.gdshader")
const DROPS := preload("shaders/water_stir_drops.gdshader")
const FOAM := preload("shaders/water_stir_foam.gdshader")
const G := 9.81

# --- La loi ---
## Énergie à l'entrée (J) où la force passe 1, et décades de là à 2.
const OVER_FROM := 1000.0
const OVER_SPAN := 1.5
## La course compte moins que la chute, comme pour la gerbe de `water_stir.gd`.
const FLAT_SHARE := 0.85
## La nappe monte à cette part de v²/2g, au plus à tant de fois la taille du corps (racine cubique de son
## volume d'eau).
const SHARE := 0.68
const TALL := 3.2
## La nappe paraît entre ces énergies (J) et entre ces vitesses (m/s) : au pas, un corps lourd n'en lève pas.
const SHEET_FROM := Vector2(120.0, 900.0)
const SHEET_PACE := Vector2(3.2, 5.0)

# --- Le dessin ---
## Chutes dessinées à la fois, et jusqu'où (m) : une harde qui se jette à l'eau garde la gerbe de `splash.gd`.
const MOST := 5
const FAR := 60.0
## Durée de l'écume (s) : quand la force ne passe pas 1, puis pour la plus grande chute.
const FOAM_LIFE := Vector2(3.0, 6.0)
## Gouttes dont la retombée fait un rond : les premières de `_beads`, plus grosses que les autres.
const RINGS := 10
## Gouttes du plus gros corps. Leurs tirages sont faits une fois ; chaque chute en montre une part.
const BEADS := 3400
## Une goutte sur tant est grosse et se lit ; les autres font une poussière.
const READ := 7

## Faux avec `--water-burst=off` : la gerbe d'avant, seule, et la force qui s'arrête à 1.
var enabled := not "--water-burst=off" in OS.get_cmdline_user_args()
var daylight := 1.0

var _around := _plane(127, 15)
var _flat := _plane(0, 0)
var _bead := QuadMesh.new()
var _beads := MultiMesh.new()
## Les tirages des `RINGS` premières gouttes : les relire dans `_beads` ferait attendre la carte graphique.
var _first: Array[Array] = []
var _rng := RandomNumberGenerator.new()


## Une chute en cours.
class Plume:
	extends Node3D
	var clock := 0.0
	## Fin de ce qui vole, et fin de tout (s).
	var landed := 1.0
	## Durée du vol du bord de la nappe (s).
	var fly := 1.0
	var life := 1.0
	## Vitesse gardée du corps, vers l'avant, dans le repère de la chute (m/s).
	var drift := 0.0
	## La colonne part plus tard que le reste (s).
	var delay := 0.0
	var crown: ShaderMaterial
	var column: ShaderMaterial
	var drops: ShaderMaterial
	var foam: ShaderMaterial
	## Seule la nappe avance avec le corps. Le jet sort du trou d'eau et y reste ; les gouttes calculent leur vol.
	var veil: MeshInstance3D
	var beads: MultiMeshInstance3D
	var jet: MeshInstance3D


func _init() -> void:
	# Les tirages des gouttes, les mêmes pour toutes les chutes : c'est `draw` qui change d'une chute à l'autre.
	_rng.seed = hash("water burst")
	_bead.size = Vector2(2.0, 2.0)
	_beads.transform_format = MultiMesh.TRANSFORM_3D
	_beads.use_colors = true
	_beads.use_custom_data = true
	_beads.mesh = _bead
	_beads.instance_count = BEADS
	for i in BEADS:
		# Rien entre 3 et 3,4 mm : `bead`, dans le shader, y sépare les grosses de la poussière.
		var wide := lerpf(0.0034, 0.0075, pow(_rng.randf(), 2.5)) if i % READ == 0 else lerpf(0.0010, 0.0030, pow(_rng.randf(), 3.0))
		wide = 0.0075 if i < RINGS else wide
		var one := Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf())
		var more := Color(wide, _rng.randf(), _rng.randf(), _rng.randf())
		_beads.set_instance_transform(i, Transform3D.IDENTITY)
		_beads.set_instance_custom_data(i, one)
		_beads.set_instance_color(i, more)
		if i < RINGS:
			_first.append([one, more])


# --- La loi ---


## Énergie (J) d'un corps qui touche l'eau : masse (kg), vitesse à plat et chute (m/s).
static func energy(mass: float, flat: float, rise: float) -> float:
	return mass * G * fall_of(flat, rise)


## La hauteur de chute que valent ces vitesses (m) : v²/2g.
static func fall_of(flat: float, rise: float) -> float:
	return (rise * rise + pow(FLAT_SHARE * flat, 2.0)) / (2.0 * G)


## Ce que la force dépasse 1 : 0 jusqu'à 1 kJ, 1 à partir de 32 kJ, en suivant le logarithme de l'énergie,
## comme l'oreille. Un corps de 230 kg y arrive de 15 m, un de 4 kg jamais.
static func over(joules: float) -> float:
	return clampf(log(maxf(joules, 1.0) / OVER_FROM) / log(10.0) / OVER_SPAN, 0.0, 1.0)


## Part de la nappe, de 0 (rien) à 1.
static func sheet(mass: float, flat: float, rise: float) -> float:
	var pace := Vector2(FLAT_SHARE * flat, rise).length()
	var strong := smoothstep(SHEET_FROM.x, SHEET_FROM.y, energy(mass, flat, rise))
	return strong * smoothstep(SHEET_PACE.x, SHEET_PACE.y, pace)


## Hauteur de la nappe (m).
static func crown(mass: float, flat: float, rise: float) -> float:
	return minf(SHARE * fall_of(flat, rise), TALL * pow(mass / 1000.0, 1.0 / 3.0))


## Hauteur du jet (m), du tiers aux deux tiers de la nappe ; 0 : pas de jet, la force ne passe pas 1. Pour 230 kg
## de 15 m, une fois et demie la largeur du corps : une plaque plate de 5 cm tombée à 2 m/s en donne une fois
## et quart (« Mastering the Manu »). Un plongeur qui ouvre l'eau exprès monte bien plus haut ; une bête, non.
static func column(mass: float, flat: float, rise: float) -> float:
	var more := over(energy(mass, flat, rise))
	if more <= 0.0:
		return 0.0
	return crown(mass, flat, rise) * (0.35 + 0.25 * more)


# --- Une chute ---


## Soulève l'eau. `at` : à la surface. `drift` : vitesse que l'eau garde du corps (m/s). `eye` : le joueur.
## Rend les ronds à venir : [dans combien de temps (s), où (x, z), rayon (m)].
func launch(at: Vector3, able: Object, pace: Vector2, drift: Vector3, eye: Vector2) -> Array[Array]:
	var none: Array[Array] = []
	var mass: float = able.mass
	var heading: float = able.heading
	var amount := sheet(mass, pace.x, pace.y)
	if not enabled or amount < 0.05 or get_child_count() >= MOST or eye.distance_to(Vector2(at.x, at.z)) > FAR:
		return none
	var size := pow(mass / 1000.0, 1.0 / 3.0)
	# Le rayon d'une boule d'eau du même poids ; un corps est plus long que large.
	var ball := 0.62 * size
	var ring := Vector2(0.9, 1.4) * ball
	var speed := sqrt(2.0 * G * crown(mass, pace.x, pace.y) * lerpf(0.6, 1.0, amount))
	var fast := sqrt(2.0 * G * column(mass, pace.x, pace.y))
	var tempo := sqrt(ball / G)
	var sides := clampf(absf(pace.x) / maxf(absf(pace.x) + absf(pace.y), 0.1) * 1.6 - 0.5, 0.0, 1.0)
	var front := clampf(absf(pace.x) / maxf(absf(pace.x) + absf(pace.y), 0.1) * 2.0, 0.0, 1.0)
	var plume := Plume.new()
	plume.drift = Vector2(drift.x, drift.z).length()
	plume.fly = 2.0 * speed / G
	plume.delay = 2.2 * tempo
	plume.landed = maxf(2.0 * 1.12 * speed / G + tempo, plume.delay + tempo + 2.0 * 1.02 * fast / G)
	var stay := lerpf(FOAM_LIFE.x, FOAM_LIFE.y, over(energy(mass, pace.x, pace.y)))
	plume.life = maxf(plume.landed, stay)
	# D'après le lieu et l'instant : la première chute d'une partie n'est pas toujours la même.
	var draw := float(hash(Vector3i(roundi(at.x), roundi(at.z), Time.get_ticks_msec())) % 6000) * 0.01
	# Ce que la nappe et les gouttes ont en commun : la même eau.
	var water := {"ring": ring, "speed": speed, "span": 0.9 * tempo, "sides": sides, "front": front, "draw": draw}
	var scale_ := size / 0.61
	var wide := 2.0 * ring.y + maxf(speed, fast) + plume.drift * plume.landed
	plume.crown = _matter(SHEET, water)
	plume.crown.set_shader_parameter("body", amount)
	plume.crown.set_shader_parameter("scale", scale_)
	plume.crown.set_shader_parameter("area", TAU * 1.15 * ball * 0.55 * crown(mass, pace.x, pace.y))
	plume.veil = _part(plume, _around, plume.crown, wide)
	if fast > 0.0:
		plume.column = _matter(SHEET, {"column": 1.0, "ring": Vector2.ONE * 0.6 * ball, "speed": fast, "span": 0.9 * fast / G, "draw": draw + 9.0, "scale": scale_})
		plume.jet = _part(plume, _around, plume.column, ball + fast)
	var told := water.merged({"jet": Vector2(fast, plume.delay), "tempo": tempo, "drift": plume.drift, "heavy": clampf(size / 0.43, 0.5, 1.4), "size": size})
	plume.drops = _matter(DROPS, told)
	plume.drops.set_shader_parameter("count", mini(roundi(lerpf(160.0, 2600.0, amount) * clampf(size / 0.6, 0.35, 1.3)), BEADS))
	plume.beads = MultiMeshInstance3D.new()
	plume.beads.multimesh = _beads
	_dress(plume.beads, plume.drops, wide)
	plume.add_child(plume.beads)
	var reach := ball * 3.8
	plume.foam = _matter(FOAM, {"life": stay, "shut": 1.8 * tempo, "size": ball * 1.2, "reach": reach, "scale": maxf(0.38 / ball, 1.0), "draw": draw, "body": amount})
	_part(plume, _flat, plume.foam, reach).position.y = 0.012
	_tell(plume)
	add_child(plume)
	plume.global_position = at
	plume.rotation.y = heading
	return _rings(told, amount, at, heading)


## Où et quand retombent les plus grosses gouttes : le vol de `water_stir_drops.gdshader`, ligne pour ligne.
func _rings(told: Dictionary, amount: float, at: Vector3, heading: float) -> Array[Array]:
	var falls: Array[Array] = []
	var ring: Vector2 = told.ring
	for i in roundi(RINGS * amount):
		var one: Color = _first[i][0]
		var more: Color = _first[i][1]
		var a := fposmod(one.r + told.draw * 0.618, 1.0) * TAU
		var from := Vector2.ZERO
		var go := Vector2.ZERO
		var up := 0.0
		var start := 0.0
		if told.jet.x > 0.0 and i % 10 < 3:
			start = told.jet.y + 0.9 * told.tempo * pow(one.g, 1.5)
			up = told.jet.x * lerpf(1.02, 0.45, pow(one.b, 0.7))
			var way := Vector2(cos(a), sin(a))
			go = way * up * 0.20 * pow(more.a, 1.5)
			from = way * 0.08 * told.size
		else:
			var other := fposmod(more.g + told.draw * 0.382, 1.0) * TAU
			if more.b < 0.8 and _reach(told, other) > _reach(told, a):
				a = other
			var way := Vector2(cos(a), sin(a))
			var late := one.g * one.g
			start = late * told.span
			up = told.speed * lerpf(_reach(told, a), 0.64, 0.75 * late) * (1.0 - 0.62 * late) * lerpf(0.85, 1.10, one.b)
			var lean := lerpf(0.42, 0.14, late) * (1.0 + 0.30 * sin(a * 3.0 + told.draw * 1.3))
			go = (way * Vector2(ring.y, ring.x)).normalized() * up * lean * lerpf(0.7, 1.5, more.a) + Vector2(0.0, told.drift)
			from = way * ring * (1.0 + 0.35 * late) + Vector2(0.0, told.drift * start)
		var flight := 2.0 * up / G
		var local := from + go * flight
		var spot := at + Vector3(local.x, 0.0, local.y).rotated(Vector3.UP, heading)
		falls.append([start + flight, Vector2(spot.x, spot.z), clampf(more.r * told.heavy * 9.0, 0.05, 0.09)])
	return falls


## `reach` de `water_stir_burst.gdshaderinc`.
static func _reach(told: Dictionary, a: float) -> float:
	var draw: float = told.draw
	var wide := 0.5 + 0.30 * sin(a * 2.0 + draw) + 0.20 * sin(a * 3.0 + draw * 1.7)
	var tip := pow(0.5 + 0.5 * sin(a * 7.0 + draw * 2.7 + 1.4 * sin(a * 2.0 + draw * 0.6)), 3.0)
	var fine := pow(0.5 + 0.5 * sin(a * 17.0 + draw * 4.1 + 1.9 * sin(a * 5.0 + draw)), 2.0)
	var x := cos(a)
	return (0.50 + 0.20 * wide + 0.20 * tip + 0.10 * fine) * lerpf(1.0, 0.45 + 0.55 * x * x, told.sides) * lerpf(1.0, 0.86 + 0.14 * sin(a), told.front)


## Une image.
func follow(delta: float) -> void:
	for plume: Plume in get_children():
		plume.clock += delta
		if plume.clock > plume.life:
			remove_child(plume)
			plume.queue_free()
			continue
		plume.veil.position.z = plume.drift * plume.clock
		_tell(plume)


func _tell(plume: Plume) -> void:
	# Passé 86 % de son vol, il n'y a plus de nappe : que des gouttes.
	plume.veil.visible = plume.clock < 0.86 * plume.fly
	plume.beads.visible = plume.clock < plume.landed
	for matter: ShaderMaterial in [plume.crown, plume.drops, plume.foam]:
		matter.set_shader_parameter("clock", plume.clock)
		matter.set_shader_parameter("clear", daylight)
	if plume.column != null:
		plume.jet.visible = plume.clock > plume.delay and plume.clock < plume.landed
		plume.column.set_shader_parameter("clock", maxf(plume.clock - plume.delay, 0.0))
		plume.column.set_shader_parameter("clear", daylight)


## Voyage, recentrage : plus rien en l'air.
func clear() -> void:
	for plume in get_children():
		remove_child(plume)
		plume.queue_free()


## Au chargement : les trois matières, sinon la première chute fige l'image.
func warm(warmup: Node) -> int:
	if not enabled:
		return 0
	warmup.add(_around, _matter(SHEET, {}))
	warmup.add(_flat, _matter(FOAM, {}))
	warmup.add(_bead, _matter(DROPS, {}), {"multimesh": true, "colors": true, "custom_data": true})
	return 3


func _matter(shader: Shader, told: Dictionary) -> ShaderMaterial:
	var matter := ShaderMaterial.new()
	matter.shader = shader
	# Après la nappe d'eau, qui est transparente elle aussi.
	matter.render_priority = 1
	for key: String in told:
		matter.set_shader_parameter(key, told[key])
	return matter


func _part(parent: Node3D, mesh: Mesh, matter: ShaderMaterial, wide: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	_dress(part, matter, wide)
	parent.add_child(part)
	return part


## Le shader déplace les sommets : le moteur ne sait pas où ils vont.
func _dress(part: GeometryInstance3D, matter: ShaderMaterial, wide: float) -> void:
	part.material_override = matter
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.custom_aabb = AABB(Vector3(-wide, -0.2, -wide), Vector3(2.0 * wide, 0.2 + wide, 2.0 * wide))


## Un plan de 2 m de côté, centré, ses `UV` de 0 à 1.
static func _plane(around: int, along: int) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	plane.subdivide_width = around
	plane.subdivide_depth = along
	return plane
