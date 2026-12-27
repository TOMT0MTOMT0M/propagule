extends RefCounted
## Les touffes du bord des vasques : joncs et herbe de rive, un vert qui se voit de cent mètres en pays
## sec. Places, tailles et tirages viennent du pont (`banks.rs`), avec le morceau moyen de sol ; les
## arbustes du bord sont semés avec les bois et n'ont rien à faire ici.
##
## Matière de l'herbe du monde ouvert (`open_cover.gd`, `_grass`) : vent, traces, neige et lumière sont
## les siens, et c'est elle qui tient l'œil à jour. Une `MultiMesh` par vasque, enfant de la nappe de son
## morceau : posée, déplacée et retirée avec elle.

const Shapes := preload("res://landscape/shapes.gd")
## Nombres par touffe, dans le tampon du pont.
const TUFT := 16
## Une touffe rapetisse de la première distance à la seconde (m).
const REACH := Vector2(130.0, 170.0)
## De l'eau au brin le plus lointain, et au-dessus d'elle (m).
const ROOM := 5.0
const TALL := 4.0
## Près d'une vasque, ses brins sont arrondis (`Shapes.rounded`) : retombée de la pointe, comme les roseaux, et
## jusqu'où, en parts de l'herbe (`ROUND` d'`open_cover.gd`). Réglé pour l'œil reculé des plus grands corps : une
## vasque change de maillage d'un bloc, sa taille ne suit pas le joueur.
const ARCH := 0.08
const ROUND_WIDE := 3.0
## Le bout des brins, en vert et non en paille : la rive ne sèche pas.
const TIP := Color(0.36, 0.50, 0.17)
## En pays vert (forêt, prairie, marais), les touffes du pont se perdent dans l'herbe : deux ou trois
## paquets de joncs hauts et serrés s'ajoutent autour des plus hautes, d'un vert plus sombre et plus froid.
const RUSH_TIP := Color(0.18, 0.44, 0.23)
## Sécheresse de l'herbe (`soil_maps.gd`, `LAWN`) au-dessus de laquelle le pays n'est plus vert.
const GREEN := 0.54
## Du plus gros paquet au plus petit : joncs, et demi-longueur le long de la rive (m).
const PACKS: Array[Vector2] = [Vector2(24, 0.95), Vector2(13, 0.6), Vector2(7, 0.35)]
## Entre deux paquets (m).
const APART := 1.8
## Le pied d'un jonc, du niveau de l'eau (m) : `WADE` de `banks.rs`, et la terre encore mouillée.
const FOOT := Vector2(-0.16, 0.45)

## `--bank-tuft=off`, pour comparer : au loin, toutes les touffes du même vert, sans pied sombre.
static var flat := "--bank-tuft=off" in OS.get_cmdline_user_args()

var _matter: ShaderMaterial
var _rush: ShaderMaterial
var _ground: Node3D
var _tuft: ArrayMesh
## La même touffe arrondie, et la distance (m) où le shader l'a ramenée à l'autre ; `null` avec `--near-grass=off`.
var _round_tuft: ArrayMesh
var _round_end := 0.0
var _shaded := true


## `cover` : l'herbe du monde ouvert.
func _init(cover: Node3D) -> void:
	_matter = cover.call("_grass", 1.0)
	_matter.set_shader_parameter("reach", Vector4(-1.0, 0.0, REACH.x, REACH.y))
	_matter.set_shader_parameter("tip_color", TIP)
	_rush = cover.call("_grass", 1.0)
	_rush.set_shader_parameter("reach", Vector4(-1.0, 0.0, REACH.x, REACH.y))
	_rush.set_shader_parameter("tip_color", RUSH_TIP)
	for matter: ShaderMaterial in [_matter, _rush]:
		matter.set_shader_parameter("bank_tuft", 0.0 if flat else 1.0)
	_ground = cover.get("_ground")
	_shaded = cover.get("_shadows")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_tuft = Shapes.tuft(rng, 18, 3, 0.95, 0.015, 0.09)
	var band: Vector2 = _matter.get_shader_parameter("near_grass") * ROUND_WIDE
	if band.y > 0.0:
		_round_tuft = Shapes.rounded(_tuft, ARCH)
		_round_end = band.y
		for matter: ShaderMaterial in [_matter, _rush]:
			matter.set_shader_parameter("near_grass", band)


## `places` : `x`, `z`, niveau et portée de la nappe de chaque vasque, depuis le coin de `sheet`.
func lay(
	sheet: Node3D, places: PackedVector4Array, tufts: PackedFloat32Array, ends: PackedInt32Array
) -> void:
	var from := 0
	for i in places.size():
		var place := places[i]
		var count := ends[i] - from
		if count > 0:
			var own := tufts.slice(from * TUFT, ends[i] * TUFT)
			_plant(sheet, place, own, _matter)
			var rushes := _rushes(sheet, place, own)
			if not rushes.is_empty():
				_plant(sheet, place, rushes, _rush)
		from = ends[i]


## Deux nœuds aux mêmes touffes, jamais dessinés ensemble : l'arrondi quand l'œil est tout près, l'ordinaire au-delà.
func _plant(
	sheet: Node3D, place: Vector4, tufts: PackedFloat32Array, matter: ShaderMaterial
) -> void:
	var out := place.w + ROOM
	if _round_tuft == null:
		_stand(sheet, place, tufts, matter, _tuft, Vector2(0.0, REACH.y + out))
		return
	# Godot compte depuis le milieu de la boîte. À cette distance, le pied le plus proche est encore au-delà de
	# `_round_end` : les deux maillages ont la même forme, l'échange ne se voit pas.
	var swap := _round_end + Vector2(out, TALL * 0.5).length()
	_stand(sheet, place, tufts, matter, _round_tuft, Vector2(0.0, swap))
	_stand(sheet, place, tufts, matter, _tuft, Vector2(swap, REACH.y + out))


## `seen` : début et fin de la portée (m).
func _stand(
	sheet: Node3D,
	place: Vector4,
	tufts: PackedFloat32Array,
	matter: ShaderMaterial,
	mesh: ArrayMesh,
	seen: Vector2
) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = tufts.size() / TUFT
	multi.buffer = tufts
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = matter
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not _shaded:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var out := place.w + ROOM
	node.custom_aabb = AABB(Vector3(-out, -1.0, -out), Vector3(out * 2.0, TALL + 1.0, out * 2.0))
	node.visibility_range_begin = seen.x
	node.visibility_range_end = seen.y
	node.position = Vector3(place.x, place.z, place.y)
	sheet.add_child(node)


## Les paquets de joncs d'une vasque en pays vert, vide ailleurs. Leurs pieds sont jugés sur la hauteur vraie
## du sol et tirés de la place de la vasque : les mêmes à chaque passage.
func _rushes(sheet: Node3D, place: Vector4, tufts: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var local := Vector2(sheet.position.x + place.x, sheet.position.z + place.y)
	var home: Vector2 = _ground.world_at(local)
	if _ground.soil_maps.read_one(home, 2).z > GREEN:
		return out
	# Les plus hautes d'abord : elles sont au ras de l'eau, là où le pont a mis ses joncs.
	var order := range(tufts.size() / TUFT)
	var taller := func(a: int, b: int) -> bool: return tufts[a * TUFT + 5] > tufts[b * TUFT + 5]
	order.sort_custom(taller)
	var hearts: Array[Vector2] = []
	for k: int in order:
		var at := Vector2(tufts[k * TUFT + 3], tufts[k * TUFT + 11])
		var clear := func(heart: Vector2) -> bool: return heart.distance_to(at) > APART
		if hearts.size() < PACKS.size() and hearts.all(clear):
			hearts.append(at)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i((home * 10.0).round()))
	for n in hearts.size():
		var away := hearts[n].normalized()
		for k in int(PACKS[n].x):
			# Serrés au milieu, plus bas et plus rares vers les bouts.
			var aside := (rng.randf() + rng.randf() + rng.randf()) * 2.0 / 3.0 - 1.0
			var at := hearts[n] + away.orthogonal() * aside * PACKS[n].y * 1.6
			at += away * rng.randf_range(-0.2, 0.45)
			var broad := rng.randf_range(0.7, 1.05)
			var tall := rng.randf_range(0.9, 1.35) * (1.0 - 0.5 * aside * aside)
			var spin := Vector2.from_angle(rng.randf() * TAU) * broad
			var fate := [0.0, rng.randf(), rng.randf(), rng.randf()]
			var mm := Vector2i(((home + at) * 1000.0).round())
			var over: float = _ground.source.call("height_mm", mm.x, mm.y) / 1000.0 - place.z
			if over < FOOT.x or over > FOOT.y:
				continue
			out.append_array([spin.x, 0.0, spin.y, at.x])
			out.append_array([0.0, tall, 0.0, over])
			out.append_array([-spin.y, 0.0, spin.x, at.y])
			out.append_array(fate)
	return out
