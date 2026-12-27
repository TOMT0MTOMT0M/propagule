extends RefCounted
## Le type de sol sous un point : la table des sols, et le sol qui domine sous une position avec ses
## poids. Les poids sont ceux du shader du sol, refaits ici avec les mêmes constantes
## (`terrain_body.gdshaderinc`, puis `open_beach`, `open_country`, `open_weights` et `open_drench`) ;
## `soil_proof.gd` compare les deux.
##
## Marche aussi sur la rive, avec `Soil.new(ground)` : il n'y a simplement pas de carte des côtes.
## Une règle de jeu ne doit pas s'appuyer dessus : c'est du calcul flottant, côté Godot.

## Identifiants stables : ne jamais renuméroter, ajouter à la fin. `CRACKED_EARTH` et `ICE` ont leur place
## mais ne sont pas encore rendus.
enum {
	NONE = 0,  ## sous l'eau, ou aucun sol chargé
	DRY_SAND = 1,
	WET_SAND = 2,
	MUD = 3,
	PEBBLES = 4,
	GRAVEL = 5,
	ROCK = 6,
	MOSS = 7,
	LITTER = 8,
	BARE_EARTH = 9,
	GRASS = 10,
	CRACKED_EARTH = 11,
	ASH = 12,
	SNOW = 13,
	ICE = 14,
	WRACK = 15,  ## laisse de mer : algues et bois flotté
	THATCH = 16,  ## chaume : herbe morte couchée
	LICHEN = 17,  ## toundra : lichen, mousse rase, arbrisseaux nains
}
const COUNT := 18

## Par identifiant : nom, et matière des sons de pas (`landscape/trail.gd`, `matter_on`).
const TABLE: Array[Array] = [
	[&"none", &"eau"],
	[&"dry_sand", &"sable"],
	[&"wet_sand", &"sable"],
	[&"mud", &"vase"],
	[&"pebbles", &"galets"],
	[&"gravel", &"galets"],
	[&"rock", &"pierre"],
	[&"moss", &"mousse"],
	[&"litter", &"herbe"],
	[&"bare_earth", &"herbe"],
	[&"grass", &"herbe"],
	[&"cracked_earth", &"pierre"],
	[&"ash", &"cendre"],
	[&"snow", &"neige"],
	[&"ice", &"pierre"],
	[&"wrack", &"herbe"],
	[&"thatch", &"herbe"],
	[&"lichen", &"mousse"],
]

const Place := preload("res://landscape/place.gd")
## Pas de recentrage de l'origine : la période de tous les bruits du monde ouvert.
const STEP := 1536.0

var _ground: Node3D


## `ground` : le sol, celui du monde ouvert ou celui de la rive.
func _init(ground: Node3D) -> void:
	_ground = ground


static func name_of(kind: int) -> StringName:
	return TABLE[kind][0]


## Le nom que les sons de pas donnent à ce sol.
static func step_sound(kind: int) -> StringName:
	return TABLE[kind][1]


## Le sol qui domine sous un point (repère de Godot), `NONE` sous l'eau.
func kind_at(at: Vector2) -> int:
	var shares := weights_at(at)
	var best := NONE
	for kind in COUNT:
		if shares[kind] > shares[best]:
			best = kind
	return best


## La part de chaque sol sous un point, rangée par identifiant, de somme 1.
func weights_at(at: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(COUNT)
	var a: Vector4 = _ground.sample(at.x, at.y)
	var over: float = a.x - _ground.water_y(at.y)
	if a == Vector4.ZERO or over < -0.015:
		out[NONE] = 1.0
		return out
	var found := roles(at, a, _ground.sample_extra(at.x, at.y), over)
	var w: PackedFloat32Array = found[0]
	var soil: Vector4 = found[1]
	var wrack := 1.5 * soil.w
	# Le rôle 4 : sable ou vase sur une côte, terre ou boue ailleurs ; mouillé, au bord de l'eau.
	var soaked := 1.0 - smoothstep(0.10, 0.42, over)
	var sandy := soil.x if soil.z < 0.5 else 0.0
	out[WRACK] = wrack
	out[ROCK] = w[2]
	if found.size() < 4:
		var grass := 0.5 * float(found[2])
		out[LITTER] = maxf(w[0] - wrack, 0.0)
		out[GRASS] = grass
		out[MOSS] = maxf(w[1] - grass, 0.0)
		out[PEBBLES] = w[3]
	else:
		var land: Dictionary = found[3]
		soaked = maxf(soaked, land.pool)
		var straw: float = land.straw / maxf(land.fall + land.straw, 0.001)
		var cloak: Vector4 = land.cloak
		var earth: Vector4 = land.earth
		# L'herbe debout compte plus que ce qu'elle cache.
		out[GRASS] = 1.3 * float(found[2])
		out[LITTER] = maxf(w[0] - wrack, 0.0) * (1.0 - straw)
		out[THATCH] = maxf(w[0] - wrack, 0.0) * straw
		out[MOSS if earth.w >= 0.0 else LICHEN] = w[1]
		out[PEBBLES] = w[3] * soil.x
		out[GRAVEL] = w[3] * (1.0 - soil.x)
		# Dans les terres : sable, neige tassée, cendre du volcan, ou terre. Au bord d'une vasque ou d'un lac, le
		# shader ne peint de vase ni dans le sable ni dans la neige : le sable y est mouillé, la neige reste neige.
		var inland := w[4] * (1.0 - soil.x)
		var bare := inland * (1.0 - soaked)
		var fire: float = land.fire
		var white := smoothstep(0.45, 0.60, minf(earth.x, earth.z))
		out[SNOW] = inland * white
		out[ASH] = bare * (1.0 - white) * fire
		out[DRY_SAND] = bare * (1.0 - white) * (1.0 - fire) * cloak.w
		out[WET_SAND] = inland * soaked * (1.0 - white) * cloak.w
		w[4] = maxf(w[4] - out[SNOW] - out[ASH] - out[DRY_SAND] - out[WET_SAND], 0.0)
	out[WET_SAND] += w[4] * sandy * soaked
	out[DRY_SAND] += w[4] * sandy * (1.0 - soaked)
	out[MUD] = w[4] * (1.0 - sandy) * maxf(soaked, soil.x)
	out[BARE_EARTH] = w[4] * (1.0 - sandy) * (1.0 - maxf(soaked, soil.x))
	var total := 0.0
	for share in out:
		total += share
	for kind in COUNT:
		out[kind] /= total
	return out


## Les poids du shader : [les cinq rôles, (rive, galets, vase, laisse), herbe], et dans le monde ouvert le
## pays (litière, chaume, ses cartes). `a` et `b` : les cartes du sol en ce point ; `over` : hauteur
## au-dessus de l'eau.
func roles(at: Vector2, a: Vector4, b: Vector4, over: float) -> Array:
	var slope := Vector2(b.x, b.y).length()
	var bare := smoothstep(0.20, 0.38, b.w + a.y * 0.25)
	var grass := smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7) * (1.0 - a.w)
	var open := "soil_maps" in _ground
	var maps: Array[Vector4] = []
	if open:
		maps = _ground.soil_maps.read(_ground.world_at(at))
		grass *= lerpf(0.45, 1.0, bare) * (1.0 - smoothstep(0.42, 0.72, slope)) * _lawn(at, maps[2])
		grass *= 1.0 - smoothstep(0.05, 0.55, -a.y)
	else:
		grass *= lerpf(0.28, 1.0, bare) * (1.0 - smoothstep(0.55, 1.05, slope))
		grass *= minf(Place.get_value("meadow"), 1.0)
	var w := PackedFloat32Array([0.5, 0.0, a.w * 2.6, 0.0, 0.0])
	w[1] = smoothstep(0.35, 0.75, a.y) * smoothstep(0.1, 0.7, over) * (0.4 + b.w) + grass * 0.5
	w[3] = (
		(1.0 - smoothstep(0.35, 1.0, over + b.w - 0.5)) * smoothstep(0.35, 0.55, b.w + 0.12) * 1.8
	)
	w[4] = 1.0 - smoothstep(0.1, 0.65, over)
	var rise := slope + (_noise(at, 1.3, 0.0) - 0.5) * 0.20 + (_noise(at, 5.1, 0.0) - 0.5) * 0.08
	var crag := smoothstep(0.45, 0.75, rise)
	var hold := 1.0 - crag * smoothstep(-0.05, 0.10, over)
	w[0] *= hold
	w[3] *= hold
	w[4] *= hold
	w[1] *= 1.0 - smoothstep(0.85, 1.25, rise)
	w[2] += crag * 2.2
	if not open:
		return [w, Vector4.ZERO, grass]
	var coast := maps[0]
	var grain := Vector3(_noise(at, 0.0335, 83.0), _noise(at, 0.25, 29.0), _noise(at, 2.0, 61.0))
	grain -= Vector3.ONE * 0.5
	var soil := beach(over, coast, grain)
	var near := 1.0 - smoothstep(66.0, 86.0, at.distance_to(_ground.shade.eye))
	var cover := _country(
		w, grass, maps[4], maps[3].w, Vector2(_ground.shade.canopy_at(at), near), grain
	)
	grass = _weigh(w, grass, soil, coast, grain)
	var pool := _pool(a.y, grain)
	w[0] *= 1.0 - pool
	w[1] *= 1.0 - pool
	w[3] *= 1.0 - 0.55 * pool
	w[4] = lerpf(w[4], 1.2, pool)
	grass *= 1.0 - pool
	return [
		w,
		soil,
		grass,
		{
			"fall": cover.x,
			"straw": cover.y,
			"earth": maps[3],
			"cloak": maps[4],
			"fire": maps[1].w,
			"pool": pool
		}
	]


## Double d'`open_share` : la part d'herbe selon le pays, le couvert des arbres et les plaques.
func _lawn(at: Vector2, lawn: Vector4) -> float:
	var near := 1.0 - smoothstep(66.0, 86.0, at.distance_to(_ground.shade.eye))
	var share := lerpf(2.1, 0.30, _ground.shade.canopy_at(at))
	share = minf(lawn.x * lerpf(1.0, share, clampf(lawn.w, 0.0, 1.0) * near), 1.0)
	var spots := _noise(at, 0.14, 5.0) * 0.62 + _noise(at, 0.62, 41.0) * 0.38 - 0.5
	return clampf(share + spots * 4.4 * minf(share, 1.0 - share), 0.0, 1.0)


## Double d'`open_beach`.
static func beach(over: float, coast: Vector4, grain: Vector3) -> Vector4:
	var near := smoothstep(0.03, 0.12, coast.w)
	if near <= 0.0:
		return Vector4.ZERO
	var top := lerpf(0.55, 2.8, coast.x) * (1.0 + grain.x * 1.1 + grain.y * 0.35)
	var up := over / top
	var part := near * (1.0 - smoothstep(0.74, 1.22, up + grain.y * 0.46 + grain.z * 0.24))
	var mud := smoothstep(0.42, 0.58, coast.z + grain.x * 0.35 + grain.y * 0.30)
	var ridge := smoothstep(0.30, 0.75, up) * 0.34 - 0.12
	var stones := smoothstep(
		0.40, 0.66, coast.y + ridge + grain.x * 0.75 + grain.y * 0.55 + grain.z * 0.20
	)
	var off := (up - 0.46 - grain.x * 0.36 - grain.y * 0.10) / 0.045
	var wrack := exp(-off * off) * smoothstep(-0.12, 0.16, grain.y + grain.z * 0.4 + grain.x * 0.3)
	wrack *= smoothstep(0.16, 0.34, coast.w)
	return Vector4(part, stones * (1.0 - 0.85 * mud), mud, wrack * part * coast.x)


## Double d'`open_pool` : la part de vase mouillée au fond et autour d'une vasque ou d'un lac.
static func _pool(damp: float, grain: Vector3) -> float:
	var near := maxf(-damp, 0.0)
	var torn := near + grain.z * 0.55 + grain.y * 0.20
	return smoothstep(0.0, 0.12, near) * smoothstep(0.12, 0.55, torn)


## Double d'`open_country` : change `w`, rend la litière et le chaume.
static func _country(
	w: PackedFloat32Array, grass: float, cloak: Vector4, moss: float, shade: Vector2, grain: Vector3
) -> Vector2:
	var hold := 2.0 * w[0]
	var worn := grain.x * 0.7 + grain.y * 0.8 + grain.z * 0.5
	var fall := lerpf(
		cloak.x * 0.75,
		smoothstep(0.06, 0.50, shade.x + grain.y * 0.30) * (0.35 + 0.65 * cloak.x) + 0.20 * cloak.x,
		shade.y
	)
	fall = clampf(fall + worn * 3.0 * minf(fall, 1.0 - fall), 0.0, 1.0)
	var straw := cloak.y * lerpf(0.60, 1.12, grass)
	var tossed := grain.y * 1.0 + grain.z * 0.9 - grain.x * 0.4
	straw = clampf(straw + tossed * 3.0 * minf(straw, 1.0 - straw), 0.0, 1.0) * (1.0 - fall)
	w[0] = hold * 1.05 * (fall + straw)
	w[1] = (
		w[1] * absf(moss)
		+ (
			hold
			* 1.15
			* maxf(-moss, 0.0)
			* smoothstep(-0.22, 0.16, grain.y * 0.8 + grain.x * 0.6 - grain.z * 0.4)
		)
	)
	w[1] += (
		hold
		* 0.95
		* smoothstep(0.82, 1.0, moss)
		* smoothstep(-0.20, 0.14, grain.y * 0.8 - grain.x * 0.6 + grain.z * 0.4)
		* (1.0 - 0.6 * fall)
	)
	var strewn := cloak.z + (grain.z * 0.7 - grain.y * 0.9 + grain.x * 0.5) * 0.9
	w[3] += hold * 1.5 * smoothstep(0.34, 0.80, strewn) * (1.0 - 0.7 * fall)
	w[4] += hold * (1.0 - 0.80 * (fall + straw))
	return Vector2(fall, straw)


## Double d'`open_weights` : change `w`, rend l'herbe.
static func _weigh(
	w: PackedFloat32Array, grass: float, soil: Vector4, coast: Vector4, grain: Vector3
) -> float:
	var part := soil.x
	var keep := 1.0 - part
	w[0] = w[0] * keep + soil.w * 1.5
	w[1] *= keep * keep
	w[2] += (
		1.1
		* part
		* (1.0 - coast.x)
		* (1.0 - soil.z)
		* smoothstep(-0.10, 0.25, grain.x + grain.y * 0.5)
	)
	w[3] = lerpf(w[3], 0.30 + 0.34 * smoothstep(0.0, 0.35, grain.y) + 1.3 * soil.y, part)
	w[4] = lerpf(w[4], 1.1 - 0.95 * soil.y, part)
	return grass * keep


## Le bruit du sol (`open_noise` ; sur la rive, `tone_noise`). Les vecteurs de Godot comptent en
## simple précision, comme la carte graphique : la même suite de calculs rend le même tirage.
func _noise(at: Vector2, pace: float, shift: float) -> float:
	var turns := 0.0
	var p := at * pace + Vector2.ONE * shift
	if "soil_maps" in _ground:
		turns = maxf(roundf(pace * STEP), 1.0)
		p = at * (turns / STEP) + Vector2.ONE * shift
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2.ONE * 3.0 - f * 2.0)
	var a := i
	var b := i + Vector2.ONE
	if turns > 0.0:
		a = i - ((i + Vector2.ONE * 0.5) / turns).floor() * turns
		b = a + Vector2.ONE
		b.x -= turns if b.x >= turns - 0.5 else 0.0
		b.y -= turns if b.y >= turns - 0.5 else 0.0
	return lerpf(
		lerpf(_hash(a), _hash(Vector2(b.x, a.y)), f.x),
		lerpf(_hash(Vector2(a.x, b.y)), _hash(b), f.x),
		f.y
	)


## « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
static func _hash(p: Vector2) -> float:
	var q := Vector3(p.x, p.y, p.x) * 0.1031
	q -= q.floor()
	q += Vector3.ONE * q.dot(Vector3(q.y, q.z, q.x) + Vector3.ONE * 33.33)
	var last := Vector3((q.x + q.y) * q.z, 0.0, 0.0)
	return last.x - floorf(last.x)
