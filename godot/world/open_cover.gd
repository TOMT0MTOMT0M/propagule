extends "res://landscape/cover.gd"
## L'herbe du monde ouvert : les tuiles, les touffes et les brins de la rive, tels quels, sur le sol qui
## défile. Seuls changent le shader, fabriqué au chargement (`open_shader.gd`, `build_grass`), et ce qui
## décide de poser une tuile : ici, aucune carte n'est figée.
##
## Les tuiles sont rangées dans le repère du monde (mètres depuis la case 0) et ce nœud se décale d'un
## pas entier avec l'origine : une touffe garde sa place, sa taille et son tirage.
##
## Une tuile qui entre dans la grille hors de portée des brins attend son tour (`_queue`), pour les deux
## grandes familles ; celle qui peut se voir se pose toujours dans l'image même.
##
## Tout près de l'œil, les touffes prennent un maillage arrondi (`_round_near`) et s'écartent du corps du joueur
## (`open_spare` d'`open_grass.gdshaderinc`). `--near-grass=off` rend l'herbe d'avant.
##
## L'herbe triée par la carte graphique (spec 029) : le noyau est dans `grass_cook.gd`, la pose dans
## `grass_beds.gd`. Ici, seulement qui pose. `--grass-cook=off` : les tuiles se posent comme avant le tri.

const OpenShader := preload("res://world/open_shader.gd")
const PATCH := "res://world/shaders/open_ground.gdshaderinc"
const OURS := "res://world/shaders/open_grass.gdshaderinc"
const OpenGround := preload("res://world/open_ground.gd")
const GrassCook := preload("res://world/grass_cook.gd")
const GrassBeds := preload("res://world/grass_beds.gd")
const LAND := "res://landscape/shaders/grass.gdshader"
const CHECK := "res://world/grass_sort_check.gd"
const STEP := 1536.0
## Points lus par côté pour encadrer la hauteur d'une tuile, et marge (m) pour ce qui passe entre eux.
const PROBES := 5
const ROUGH := 0.6
## Familles dont une rangée neuve entre plus loin que son dernier brin : elle peut attendre.
const PATIENT: Array[String] = ["far", "sweep"]
## Temps donné par image aux tuiles qui attendent (µs), une au moins.
const BUDGET := 1000
## Au-delà de ce pas (m) d'une image à l'autre, c'est un chargement ou un voyage : tout se pose d'un coup.
const LEAP := 32.0
## Place où rien n'a encore été posé (`cover.gd`, `_lay`).
const NEVER := Vector2i(1 << 20, 0)
## Familles qui ont un maillage arrondi : de combien leur pointe retombe (part de la longueur), et portée de
## l'arrondi (parts de `ROUND` ou de `ROUND_LIGHT`) : un roseau, trois fois plus haut, montre ses angles de plus loin. `mid` ne
## s'arrondit que si elle pousse jusque sous l'œil : les grands corps, qui n'ont plus `near`.
const ROUNDED := {
	"near": Vector2(0.14, 1.0), "mid": Vector2(0.14, 1.0), "reeds": Vector2(0.08, 1.6)
}
## Du brin arrondi au brin ordinaire : début et fin (m, pour le corps de référence).
const ROUND := Vector2(2.0, 3.0)
## La même chose quand le profil donne l'herbe en deux segments (« bas », « moyen », « élevé ») : par vent fort, deux
## segments font un piquet coupé net. Plus loin, c'est mieux et plus cher : un brin arrondi vaut six brins ordinaires.
## À 3,6, 5 % de triangles d'herbe en plus dans le champ ; à 6,5, un tiers.
const ROUND_LIGHT := Vector2(2.9, 3.6)
## Un quart de tuile change de maillage un peu avant : la liste n'est refaite que si l'œil a bougé d'autant (m).
const ROUND_SLACK := 0.3

## Tuiles posées avant que leur sol n'arrive : [famille, premier nœud, tuile].
var _early: Array[Array] = []
## Tuiles hors de portée qui attendent leur tour : (famille, premier nœud) -> tuile. La place montre
## l'ancienne, elle aussi hors de portée.
var _queue := {}
## L'œil de la dernière image, vu de dessus, repère du monde.
var _eye := Vector2.INF
var _at_once := true
var _rounds := not "--near-grass=off" in OS.get_cmdline_user_args()
## Liste de touffes -> la même au maillage arrondi, et l'inverse.
var _twins := {}
var _plain := {}
## L'œil de la dernière liste des quarts arrondis ; INF : à refaire.
var _rounded_from := Vector2.INF
## Une preuve arrondit plus loin que l'échange (m) ; zéro en jeu.
var round_more := 0.0:
	set(value):
		round_more = value
		_rounded_from = Vector2.INF
		if sorted != null:
			sorted._rounded_from = Vector2.INF

## Le tri, et la pose qui va avec ; nuls s'il est éteint ou impossible : l'herbe se dessine alors comme avant.
var _cook: GrassCook
var sorted: GrassBeds
## Le shader d'avant, pour les touffes des vasques, qui ne sont pas triées.
var _plain_grass: Shader
## Le tri, sa pose et son shader, gardés pendant qu'une preuve l'éteint (`sort_grass`).
var _aside := []
## Valeur de `--grass-cook=` ; vide : rien n'est écrit au journal.
var _told := ""
## Le coût de la pose (spec 029). `spent` : µs de `follow` à la dernière image ; `worst` : son pire par cas,
## `arrival` (chargement ou voyage), `recentre` (l'origine vient de changer), `run` (tout le reste).
var spent := 0
var worst := {"arrival": 0, "recentre": 0, "run": 0}
var _recentred := false
var _arrival := {}
var _last := Time.get_ticks_usec()
## Toutes les valeurs de `spent`, par cas : tenues seulement si `--grass-cook=` est donné.
var _log := {"arrival": PackedInt32Array(), "recentre": PackedInt32Array(), "run": PackedInt32Array()}


func build(
	ground: Node3D,
	trail: Node,
	plants: Texture2DArray,
	plant_detail: Texture2DArray,
	_bark: ShaderMaterial
) -> void:
	_ground = ground
	_trail = trail
	_plants = plants
	_plant_detail = plant_detail
	_rng.seed = 2200
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--grass-cook="):
			_told = argument.get_slice("=", 1)
	_plain_grass = OpenShader.new().build_grass(LAND, PATCH, OURS)
	GRASS = _plain_grass
	if _told != "off" and RenderingServer.get_rendering_device() != null:
		GRASS = OpenShader.new().build_grass(LAND, PATCH, OURS, true)
		_cook = GrassCook.new()
		if _told in GrassCook.Floor.MODES:
			GrassCook.Floor.shader(GRASS, _told)
	_blades()
	if _cook != null:
		_start_cook()
	_ground.moved.connect(_on_moved)
	_ground.laid.connect(_on_laid)


## Tout ce que le tri a de long, au chargement : programmes, touffes rangées, échelles.
func _start_cook() -> void:
	if not _cook.start(_beds[0].material, false, _told == "floor"):
		push_error("GRASS-COOK: the sort cannot run here, grass is drawn unsorted")
		_cook = null
		GRASS = _plain_grass
		for bed in _beds:
			bed.material.shader = GRASS
		return
	sorted = GrassBeds.new(self, _cook, _told)
	if _told == "check":
		var check: Node = load(CHECK).new()
		check.watch(self, _cook)
		add_child(check)


## La carte n'a plus de place pour un atlas : l'herbe d'avant le tri, posée dans la même image, et rien du tri sur la carte.
func _give_up() -> void:
	push_error("GRASS-COOK: no room for a list of tufts, grass is drawn unsorted")
	sort_grass(false)
	_aside[0].close()
	_aside = []


## Éteint ou rallume le tri en marche : le témoin d'une preuve, dans le même monde et au même instant.
func sort_grass(on: bool) -> void:
	if on == (_cook != null) or (on and _aside.is_empty()):
		return
	if on:
		for bed in _beds:
			for node: Node in bed.nodes:
				node.free()
			bed.nodes = [] as Array[MultiMeshInstance3D]
			bed.side = 0
			if bed.has("rounded"):
				bed.rounded = {}
		_early.clear()
		_queue.clear()
	else:
		sorted.clear()
		_aside = [_cook, sorted, GRASS]
	_cook = _aside[0] if on else null
	sorted = _aside[1] if on else null
	GRASS = _aside[2] if on else _plain_grass
	for pair: Array in _aside[1]._skins:
		for material: ShaderMaterial in pair:
			material.shader = GRASS
	_eye = Vector2.INF
	_apply()


## Les mêmes familles, même tirage ; les maillages arrondis se tirent de ceux qu'elles ont déjà.
func _blades() -> void:
	super()
	if not _rounds:
		return
	for bed in _beds:
		if not ROUNDED.has(bed.name):
			continue
		var round_ones: Array[ArrayMesh] = []
		for mesh: ArrayMesh in bed.meshes:
			var round_one := Shapes.rounded(mesh, ROUNDED[bed.name].x)
			if round_one != null:
				round_ones.append(round_one)
		if round_ones.size() != bed.meshes.size():
			continue
		bed["rounds"] = round_ones
		bed["rounded"] = {}
		for rank: Array in bed.lists:
			for list: Dictionary in rank:
				_twin(list, round_ones[0])


func _apply() -> void:
	if sorted != null:
		sorted.apply()
		return
	super()
	for bed in _beds:
		bed.material.set_shader_parameter("near_grass", _near_band(bed))


## Du brin arrondi au brin ordinaire, pour une famille.
func _near_band(bed: Dictionary) -> Vector2:
	if not _rounds:
		return Vector2.ZERO
	if not ROUNDED.has(bed.name):
		return ROUND * bed.stretch
	var light: bool = bed.sets[0].mesh != bed.meshes[0]
	return (ROUND_LIGHT if light else ROUND) * ROUNDED[bed.name].y * bed.stretch


func set_geometry(light_blades: bool, light_litter: bool, plant_shade: float, grass_shade: float) -> void:
	super(light_blades, light_litter, plant_shade, grass_shade)
	_rounded_from = Vector2.INF
	if sorted != null:
		sorted.set_meshes()


func set_scale_factor(layers: RefCounted) -> void:
	super(layers)
	for material in living:
		if material.shader == _plain_grass:
			material.set_shader_parameter("dew", 0.3 * layers.weight("grain"))


func _grass(reed: float) -> ShaderMaterial:
	var material := super(reed)
	# Demandée une fois les familles posées : les touffes d'une vasque, que rien ne trie.
	if not _beds.is_empty() and _beds[-1].name == "reeds":
		material.shader = _plain_grass
	_ground.share(material)
	# Pour les touffes des vasques aussi (`open_banks.gd`), qui ne sont pas une famille d'ici : elles raccourcissent
	# devant le corps qui boit. `_apply` règle ensuite les familles sur la taille du corps.
	material.set_shader_parameter("near_grass", ROUND if _rounds else Vector2.ZERO)
	return material


## L'œil arrive dans le repère de Godot ; les tuiles se comptent dans celui du monde.
func follow(eye: Vector3) -> void:
	if _ground.soil_maps.is_waiting():
		return
	var start := Time.get_ticks_usec()
	# À valeur égale, l'écriture prévient quand même les 7 000 nœuds d'herbe : 2 ms par image environ.
	var home := _home()
	if position != home:
		position = home
	var at := eye - position
	var flat := Vector2(at.x, at.z)
	if sorted != null:
		_follow_sorted(eye, flat, start)
		if sorted != null:
			return
	_at_once = not _eye.is_finite() or flat.distance_to(_eye) > LEAP
	_eye = flat
	super(at)
	if not _queue.is_empty():
		_drain(start)
	_round_near()
	for material in living:
		material.set_shader_parameter("focus", eye)
	_note(start, "arrival" if _at_once else ("recentre" if _recentred else "run"))


## La même image, la pose confiée à `grass_beds.gd`. `flat` : l'œil vu de dessus, repère du monde.
func _follow_sorted(eye: Vector3, flat: Vector2, start: int) -> void:
	var lens := _lens_fade(eye - position)
	for material in living:
		material.set_shader_parameter("focus", eye)
		material.set_shader_parameter("clear", clear)
		material.set_shader_parameter("lens", lens)
	_eye = flat
	# Le joueur tel que le shader le tient à cette image.
	var walker: Vector2 = _beds[0].material.get_shader_parameter("open_eye")
	sorted.follow(flat, walker - Vector2(position.x, position.z), start)
	if _cook.broken:
		_give_up()
		return
	var kind := "arrival" if sorted._whole else ("recentre" if _recentred else "run")
	_note(start, kind)
	if _told == "":
		return
	_watch(start, kind == "arrival")
	sorted.say_settled()
	if spent > 2000:
		print(
			"GRASS-COOK: %s, %s, %.1f ms, %d quarters laid, %d ms, tiles, pressed, shared, send (us): %s, %s"
			% [_told, kind, spent / 1000.0, sorted.laid, start / 1000, sorted.parts, sorted.done]
		)


## Après une arrivée ou un voyage : les quarts posés, l'image la plus chère au processeur, à la carte, et la plus longue
## des deux secondes qui suivent. La carte n'est connue que si quelqu'un la mesure (`--ribbon-passes`), sinon 0.
func _watch(now: int, arrives: bool) -> void:
	if arrives:
		if _arrival.is_empty():
			_arrival = {"quarters": 0, "cpu": 0, "longest": 0, "card": 0.0}
			# La première image d'un monde suit tout le chargement : elle ne compte pas.
			_last = now
		_arrival.until = now + 2000000
		_arrival.quarters += sorted.laid
	if not _arrival.is_empty():
		_arrival.cpu = maxi(_arrival.cpu, spent)
		_arrival.longest = maxi(_arrival.longest, now - _last)
		var view := get_viewport().get_viewport_rid()
		_arrival.card = maxf(_arrival.card, RenderingServer.viewport_get_measured_render_time_gpu(view))
		if now > _arrival.until:
			print(
				"GRASS-COOK: arrival %s, %d quarters, cpu %.2f ms, card %.2f ms, longest frame %.1f ms"
				% [_told, _arrival.quarters, _arrival.cpu / 1000.0, _arrival.card, _arrival.longest / 1000.0]
			)
			_arrival = {}
	_last = now


func _note(start: int, kind: String) -> void:
	spent = Time.get_ticks_usec() - start
	worst[kind] = maxi(worst[kind], spent)
	_recentred = false
	if _told != "":
		_log[kind].append(spent)


func _exit_tree() -> void:
	super()
	if _cook != null:
		_cook.close()
	elif not _aside.is_empty():
		_aside[0].close()
	if _told != "":
		for kind: String in _log:
			_tell(kind, _log[kind])


func _tell(kind: String, all: PackedInt32Array) -> void:
	if all.is_empty():
		return
	var ranked := all.duplicate()
	ranked.sort()
	var over := all.size() - ranked.bsearch(BUDGET, false)
	print(
		"GRASS-COOK: %s, %s: %d images, median %d us, 95%% %d, 99%% %d, worst %d, %d over %d us"
		% [
			_told, kind, all.size(), ranked[all.size() / 2], ranked[all.size() * 95 / 100],
			ranked[all.size() * 99 / 100], ranked[-1], over, BUDGET
		]
	)


func _home() -> Vector3:
	return Vector3(-_ground.anchor.x, 0.0, -_ground.anchor.y) * STEP


## L'origine change au milieu d'une image déjà préparée : l'œil du shader suit aussitôt.
func _on_moved() -> void:
	_recentred = true
	var shift := position - _home()
	position -= shift
	if sorted != null:
		sorted.moved(Vector2(-shift.x, -shift.z))
	for material in living:
		var eye: Variant = material.get_shader_parameter("focus")
		if eye != null:
			material.set_shader_parameter("focus", eye - shift)


func _on_laid(_ring: int, _waited: float) -> void:
	if sorted != null:
		sorted.ground_came()
		return
	var again := _early
	_early = []
	for entry in again:
		var bed: Dictionary = _beds[entry[0]]
		var place: int = entry[1] / QUARTERS
		if place < bed.tiles.size() and bed.tiles[place] == entry[2]:
			_place(bed, entry[1], entry[2])
			bed.eye = Vector2(INF, INF)


func _lens_fade(eye: Vector3) -> Vector3:
	return super(eye + position)


## Les pieds d'arbres viennent d'`open_shade.gd` ; ni pierre ni gîte ici.
func _footprints(_den: Node3D) -> void:
	pass


## Le double d'ombre des roseaux n'a jamais reçu les cartes du sol ouvert : sa matière est une copie que
## `_ground.share` ne connaît pas, son shader écarte toutes ses touffes. Il n'est donc pas posé. Les
## roseaux restent marqués doublés : ils ne projettent rien tant que `_plant_shade` n'est pas nul.
func _shadow_double(_mesh: Mesh) -> void:
	_beds[-1].doubled = true


## Donne le maillage arrondi aux quarts de tuile proches de l'œil, et le reprend à ceux qui s'éloignent. Le shader
## a déjà ramené leurs brins à la forme ordinaire à cette distance, rang pour rang (`Shapes.rounded`) : les deux maillages
## donnent alors les mêmes triangles, vent compris. Preuve : `open_grass_film.gd`, une passe `tout` contre une sans.
func _round_near() -> void:
	if not _rounds or _rounded_from.distance_to(_eye) < ROUND_SLACK:
		return
	_rounded_from = _eye
	for bed in _beds:
		if not bed.has("rounds"):
			continue
		var nodes: Array[MultiMeshInstance3D] = bed.nodes
		var now := {}
		if bed.on and bed.ring.x <= 0.0:
			var size: float = bed.size
			var side: int = bed.side
			var part := size / SPLIT
			var reach := _near_band(bed).y + ROUND_SLACK + round_more
			var low := Vector2i(((_eye - Vector2.ONE * reach) / size).floor())
			var high := Vector2i(((_eye + Vector2.ONE * reach) / size).floor())
			for y in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var first := (posmod(y, side) * side + posmod(x, side)) * QUARTERS
					if bed.tiles[first / QUARTERS] != Vector2i(x, y):
						continue
					for quarter in QUARTERS:
						var corner := Vector2(x, y) * size + Vector2(quarter % SPLIT, quarter / SPLIT) * part
						if _eye.distance_to(_eye.clamp(corner, corner + Vector2.ONE * part)) < reach and bed.dry[first + quarter] == 1:
							now[first + quarter] = true
		for index: int in bed.rounded:
			if not now.has(index) and index < nodes.size() and _plain.has(nodes[index].multimesh):
				nodes[index].multimesh = _plain[nodes[index].multimesh]
		for index: int in now:
			var list := nodes[index].multimesh
			if not _twins.has(list):
				continue
			# Le profil a pu changer de maillage ou de densité depuis le dernier échange.
			var twin: MultiMesh = _twins[list]
			var mesh: ArrayMesh = bed.rounds[maxi(bed.meshes.find(list.mesh), 0)]
			if twin.mesh != mesh:
				twin.mesh = mesh
			twin.visible_instance_count = list.visible_instance_count
			nodes[index].multimesh = twin
		bed.rounded = now


## Les mêmes touffes au maillage arrondi. Au chargement, et depuis les nombres gardés par la liste : copier la
## `MultiMesh` relirait son tampon sur la carte graphique, en pleine marche.
func _twin(list: Dictionary, mesh: ArrayMesh) -> void:
	var twin := MultiMesh.new()
	twin.transform_format = MultiMesh.TRANSFORM_3D
	twin.use_custom_data = true
	twin.mesh = mesh
	twin.instance_count = (list.picks as PackedInt32Array).size()
	if twin.instance_count > 0:
		twin.buffer = list.rows
	_twins[list.mm] = twin
	_plain[twin] = list.mm


## La grille d'une famille est refaite : ses attentes ne désignent plus rien.
func _lay(bed: Dictionary) -> void:
	super(bed)
	for key: Vector2i in _queue.keys():
		if key.x == bed.index:
			_queue.erase(key)


## Une place réattribuée remplace son attente.
func _settle(bed: Dictionary, first: int, tile: Vector2i) -> void:
	var key := Vector2i(bed.index, first)
	var waits: bool = not _at_once and bed.name in PATIENT and bed.tiles[first / QUARTERS] != NEVER
	if waits and _beyond(bed, tile) > 0.0:
		_queue[key] = tile
		return
	_queue.erase(key)
	_place(bed, first, tile)


## Mètres entre le dernier brin que l'œil peut voir de cette famille et le bord d'une tuile : au-dessus
## de zéro, le shader écrase tous ses brins (`ring`, dans `cover.gd`).
func _beyond(bed: Dictionary, tile: Vector2i) -> float:
	var size: float = bed.size
	var low := Vector2(tile) * size - _eye
	return low.max(-low - Vector2.ONE * size).max(Vector2.ZERO).length() - bed.ring.y


## Pose les tuiles qui attendent, les plus proches d'être vues d'abord, jusqu'à `BUDGET` depuis `start` ;
## toutes celles qui peuvent se voir, et toutes sans exception après un voyage.
func _drain(start: int) -> void:
	var waiting: Array[Array] = []
	for key: Vector2i in _queue:
		waiting.append([_beyond(_beds[key.x], _queue[key]), key])
	waiting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n in waiting.size():
		var late: bool = Time.get_ticks_usec() - start > BUDGET
		if n > 0 and late and waiting[n][0] > 0.0 and not _at_once:
			return
		var key: Vector2i = waiting[n][1]
		var bed: Dictionary = _beds[key.x]
		_place(bed, key.y, _queue[key])
		_queue.erase(key)
		_trim_tile(bed, key.y)


## Le tri de `_trim`, pour les quarts d'une seule tuile, depuis l'œil du dernier tri de la famille.
func _trim_tile(bed: Dictionary, first: int) -> void:
	var eye: Vector2 = bed.eye
	if not eye.is_finite():
		return
	var size: float = bed.size
	var slack := size * 0.25
	var ring: Vector2 = bed.ring
	var part := Vector2.ONE * (size / SPLIT)
	for index in range(first, first + QUARTERS):
		if bed.dry[index] == 0:
			continue
		var low: Vector2 = bed.lows[index] - eye
		var high := low + part
		var nearest := low.max(-high).max(Vector2.ZERO).length()
		var farthest := low.abs().max(high.abs()).length()
		bed.nodes[index].visible = nearest <= ring.y + slack and farthest >= ring.x - slack


func _place(bed: Dictionary, first: int, tile: Vector2i) -> void:
	var size: float = bed.size
	var corner := Vector2(tile) * size
	bed.tiles[first / QUARTERS] = tile
	_rounded_from = Vector2.INF
	var heights := _span(corner, size)
	var lists: Array = bed.lists
	var most := 0.0
	if heights.x > heights.y:
		_early.append([bed.index, first, tile])
	elif heights.y > 0.1:
		most = _reeds_most(corner, size) if bed.of == "reeds" else _share_most(corner, size)
	var source: Array = lists[clampi(ceili((most + 0.02) * 4.0) - 1, 0, lists.size() - 1)]
	# Le shader juge la finesse d'un brin depuis le pied du nœud : il doit être au niveau du sol.
	var level := (heights.x + heights.y) * 0.5
	var part: float = size / SPLIT
	var margin: float = bed.margin
	for quarter in QUARTERS:
		var node: MultiMeshInstance3D = bed.nodes[first + quarter]
		var low := corner + Vector2(quarter % SPLIT, quarter / SPLIT) * part
		var multimesh: MultiMesh = source[quarter].mm
		var dry: bool = most > 0.004 and multimesh.visible_instance_count != 0
		bed.dry[first + quarter] = 1 if dry else 0
		bed.lows[first + quarter] = low
		node.visible = dry
		if not dry:
			continue
		node.multimesh = multimesh
		node.position = Vector3(corner.x, level, corner.y)
		node.custom_aabb = AABB(
			Vector3(
				low.x - corner.x - margin, heights.x - ROUGH - level, low.y - corner.y - margin
			),
			Vector3(
				part + margin * 2.0, heights.y - heights.x + ROUGH * 2.0 + 2.2, part + margin * 2.0
			)
		)


## Hauteurs extrêmes d'une tuile ; x > y si son sol n'est pas encore là. Double de `_ground.height` (même
## calcul, au bit près), qui ne cherche le morceau de sol que lorsque le point en change : une fois pour
## une tuile qui y tient.
func _span(corner: Vector2, size: float) -> Vector2:
	var out := Vector2(INF, -INF)
	var from := corner + Vector2(position.x, position.z)
	var held := Vector2.INF
	var side := 0.0
	var heights := PackedFloat32Array()
	for y in PROBES:
		for x in PROBES:
			var at := from + Vector2(x, y) * size / (PROBES - 1)
			var cell := (at / OpenGround.SIDE[OpenGround.FINE]).floor()
			if cell != held:
				held = cell
				side = 0.0
				for ring in 2:
					var wide := OpenGround.SIDE[ring]
					var index := Vector2i((at / wide).floor())
					var chunk: Variant = _ground.chunks[ring].get(
						index + _ground.anchor * OpenGround.PER_STEP[ring]
					)
					if chunk != null:
						side = wide
						heights = chunk["heights"]
						break
				if side == 0.0:
					return Vector2(INF, -INF)
			var local := at / side
			var spot := (local - local.floor()) * (OpenGround.POINTS - 1)
			var i := mini(int(spot.x), OpenGround.POINTS - 2)
			var j := mini(int(spot.y), OpenGround.POINTS - 2)
			var u := spot.x - i
			var v := spot.y - j
			var first := j * OpenGround.POINTS + i
			var right := heights[first + 1]
			var down := heights[first + OpenGround.POINTS]
			var h: float
			if u + v <= 1.0:
				var near := heights[first]
				h = near + (right - near) * u + (down - near) * v
			else:
				var far := heights[first + OpenGround.POINTS + 1]
				h = far + (down - far) * (1.0 - u) + (right - far) * (1.0 - v)
			out = Vector2(minf(out.x, h), maxf(out.y, h))
	# Entre deux points d'une grande tuile, un creux ou une bosse de plus.
	var slack := size * 0.03
	return out + Vector2(-slack, slack)


## Le plus que l'herbe peut couvrir dans une tuile : `open_share`, plaque la plus drue, clairière.
func _share_most(corner: Vector2, size: float) -> float:
	var out := 0.0
	for lawn in _lawns(corner, size):
		var share := minf(lawn.x * lerpf(1.0, 2.1, clampf(lawn.w, 0.0, 1.0)), 1.0)
		out = maxf(out, share + 2.2 * minf(share, 1.0 - share))
	return minf(out, 1.0)


func _reeds_most(corner: Vector2, size: float) -> float:
	var out := 0.0
	for lawn in _lawns(corner, size):
		out = maxf(out, smoothstep(0.35, 0.85, -lawn.w + 0.02))
	return out


## La carte de l'herbe aux coins de la tuile : elle ne varie qu'à l'échelle de 48 m.
func _lawns(corner: Vector2, size: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var spots: Array[Vector2] = [Vector2.ONE * 0.5]
	if size > 8.0:
		spots = [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]
	for spot in spots:
		out.append(_ground.soil_maps.read_one(corner + spot * size, 2))
	return out
