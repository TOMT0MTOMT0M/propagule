extends Node3D
## Le sol du monde continu : deux anneaux de cartes à places fixes, calculées en Rust
## (`WorldGround`), leurs dalles dessinées et leurs dalles de collision. Répond aux mêmes appels que
## `landscape/ground.gd` (`height`, `normal`, `sample`, `water_y`…), dans le repère de Godot, dont
## l'origine est à `anchor` pas de 1 536 m de celle du monde.
##
## Une image ne pose que ce qui tient dans `BUDGET` ; la collision passe avant l'image.

## Un morceau vient d'être posé : anneau, attente depuis la demande (s).
signal laid(ring: int, waited: float)
## L'origine vient de changer (`anchor`), dans cette image.
signal moved

const OpenShader := preload("res://world/open_shader.gd")
const Place := preload("res://landscape/place.gd")
const Remains := preload("res://landscape/remains.gd")
const Soil := preload("res://world/soil.gd")
const SoilMaps := preload("res://world/soil_maps.gd")
const OpenShade := preload("res://world/open_shade.gd")
const TERRAIN := "res://landscape/shaders/terrain.gdshader"
const PATCH := "res://world/shaders/open_ground.gdshaderinc"
## Ce que lit un code écrit pour la rive : ici, aucun bord.
const NEAR_SIZE := 1.0e7
## Niveau de la mer, seule eau de ce monde pour l'instant.
const SEA := 0.0

const STEP := 1536.0
const POINTS := 513
const FINE := 0
const WIDE := 1
## Côté d'un morceau, pas de ses points, morceaux gardés par côté, morceaux par pas de recentrage.
const SIDE: Array[float] = [192.0, 768.0]
const PITCH: Array[float] = [0.375, 1.5]
const KEPT: Array[int] = [5, 3]
const PER_STEP: Array[int] = [8, 2]
## Morceaux fins par côté de la fenêtre moyenne : autant de grandes dalles.
const BLOCKS := 12
## Dalles de près dans un morceau fin, et morceaux fins ainsi découpés, au plus.
const SPLIT := 4
const NEAR_BLOCKS := 4
const TILE := 48.0
## Distances au joueur où le maillage change ; le shader a fini de fondre un peu avant.
const REACH := Vector2(78.0, 260.0)
const MELT := Vector4(52.0, 75.0, 200.0, 256.0)
## Dalles de collision par côté autour du joueur : 96 m d'avance au moins.
const SLABS := 5
const SLAB_POINTS := 129
## Temps de pose par image, en microsecondes.
const BUDGET := 2000
## Part du budget que l'on prévoit de remplir : une durée attendue peut être dépassée.
const MARGIN := 0.85
## Images qu'un travail peut attendre faute de place avant de passer quand même.
const PATIENCE := 8
## Ce qu'il faut poser d'un morceau, une chose à la fois, dans cet ordre.
const PARTS: Array[StringName] = [&"heights", &"take_a", &"map_a", &"take_b", &"map_b", &"show"]
## D'un morceau moyen, quand des bois sont plantés : avant `show`, qui clôt le morceau.
const WOODED: Array[StringName] = [
	&"heights", &"take_a", &"map_a", &"take_b", &"map_b", &"plants", &"show"
]

## Couche d'une dalle qu'aucune carte ne porte.
const BARE := -2


## Une dalle dessinée, et ce qu'elle montre.
class Tile:
	var node := MeshInstance3D.new()
	## Coin dans le morceau fin, et côté (m).
	var corner := Vector2.ZERO
	var size := 0.0
	var index := Vector2i.MAX
	## Couche fine, -1 si l'anneau moyen la remplace, ou `BARE`.
	var layer := BARE
	var wide := false
	var level := -1


## Origine de Godot, en pas de 1 536 m depuis celle du monde. L'est croît sans fin.
var anchor := Vector2i.ZERO
var near_material: ShaderMaterial
## Une seule matière pour les deux anneaux ; la rive en règle deux.
var far_material: ShaderMaterial:
	get:
		return near_material
var source: Object
## Les sols : cartes des côtes, et le type de sol sous un point (`soil.kind_at`).
var soil_maps := SoilMaps.new()
var soil := Soil.new(self)
## Le couvert des arbres et leurs pieds, autour du joueur.
var shade := OpenShade.new()
## Les bois (`landscape/trees/open_woods.gd`), `null` sans arbres. Voir `plant`.
var woods: Node3D
## Fiches des morceaux présents, par anneau : indice -> {heights, a, b, low, high}.
var chunks: Array[Dictionary] = [{}, {}]
## Mesures : pose la plus chère (µs) par travail, et temps de pose de la dernière image.
var worst := {}
var spent := 0
## Temps de pose permis par image (µs) : plus large pendant un chargement.
var budget := BUDGET

var _maps: Array[Texture2DArray] = []
## Matières qui lisent ces cartes, et ce qui leur a été dit : voir `share`.
var _skins: Array[ShaderMaterial] = []
var _told := {}
var _wanted: Array[Dictionary] = [{}, {}]
## Morceaux calculés, que le pont tient encore en tout ou en partie : indice -> octets pris.
var _coming: Array[Dictionary] = [{}, {}]
## Tableaux des morceaux quittés, 7 Mo par morceau : les lâcher d'un coup coûtait jusqu'à 5 ms.
var _scrap: Array = []
## Durée attendue par travail (µs) : monte d'un coup, redescend peu à peu.
var _usual := {}
var _patience := 0
## Grandes dalles à rhabiller, et fenêtres à redire au shader, avant toute nouvelle carte : une
## couche ne se réécrit que si plus rien ne la montre.
var _stale: Array[Vector2i] = []
var _corners_stale := false
var _choice_stale := false
## Le recentrage vient de prendre son temps à cette image.
var _moved_now := false
var _middle: Array[Vector2i] = [Vector2i.MAX, Vector2i.MAX]
var _jobs: Array[Dictionary] = []
var _wide_tiles: Array[Tile] = []
var _near_tiles: Array[Tile] = []
var _casters: Array[Tile] = []
## Morceau fin que tient chaque groupe de dalles de près.
var _split: Array[Vector2i] = []
var _meshes := {}
var _slabs: Array[StaticBody3D] = []
var _slab_of: Array[Vector2i] = []
var _slab_middle := Vector2i.MAX
var _eye := Vector2.INF
var _ahead := Vector2.ZERO
var _proxy := true
var _clock := 0.0


func build(world_seed: int, layers: Texture2DArray, detail: Texture2DArray) -> bool:
	if not ClassDB.class_exists("WorldGround"):
		push_error("OPEN WORLD: WorldGround is missing from the bridge")
		return false
	source = ClassDB.instantiate("WorldGround")
	source.call("configure", world_seed)
	soil_maps.open(world_seed)
	for ring in 2:
		for format: Image.Format in [Image.FORMAT_RGBAF, Image.FORMAT_RGBAH]:
			var blank := Image.create_empty(POINTS, POINTS, false, format)
			var images: Array[Image] = []
			images.resize(KEPT[ring] * KEPT[ring])
			images.fill(blank)
			var map := Texture2DArray.new()
			map.create_from_images(images)
			_maps.append(map)
	near_material = ShaderMaterial.new()
	near_material.shader = OpenShader.new().build(TERRAIN, PATCH)
	near_material.render_priority = 2
	near_material.set_shader_parameter("layers", layers)
	near_material.set_shader_parameter("layer_detail", detail)
	near_material.set_shader_parameter("dice", Remains._roll())
	near_material.set_shader_parameter("open_melt", MELT)
	var asked := OS.get_cmdline_user_args()
	# Le fond des vasques et des lacs, presque noir en tout pays, comme avant (`open_bed`, `open_mire`).
	if "--pool-bed=off" in asked:
		near_material.set_shader_parameter("open_bed_lit", 0.0)
	# Le fond noyé qui luit au soleil comme un sable mouillé, comme avant.
	if "--matte-bed=off" in asked:
		near_material.set_shader_parameter("open_bed_matte", 0.0)
	# La laisse de mer en feuilles mortes, comme avant (`open_layers`).
	if "--wrack=leaves" in asked:
		near_material.set_shader_parameter("open_wrack_reed", 0.0)
	bind(near_material)
	share(near_material)
	_tell("canopy_map", shade.canopy)
	_tell("trunk_map", shade.trunks)
	if float(Place.get_value("crust")) > 0.0:
		push_warning(
			"OPEN WORLD: the salt crust is not periodic, it will jump when the origin moves"
		)
	# Quatre maillages pour trois finesses : 128 ou 32 cases, sur une petite ou une grande dalle.
	_meshes = {
		"fine": _grid(TILE, 128, 0.6),
		"mid": _grid(TILE, 32, 0.6),
		"mid_wide": _grid(SIDE[FINE], 128, 0.6),
		"far": _grid(SIDE[FINE], 32, 1.5),
	}
	for i in BLOCKS * BLOCKS:
		_wide_tiles.append(_tile(Vector2.ZERO, SIDE[FINE]))
	for i in NEAR_BLOCKS * SPLIT * SPLIT:
		var corner := Vector2(i % SPLIT, i / SPLIT % SPLIT) * TILE
		_near_tiles.append(_tile(corner, TILE))
		# Double d'ombre grossier, un peu sous le sol vu (voir `landscape/ground.gd`).
		var twin := _tile(corner, TILE)
		twin.node.position.y = -0.35
		twin.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		twin.node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_casters.append(twin)
	_split.resize(NEAR_BLOCKS)
	_split.fill(Vector2i.MAX)
	for i in SLABS * SLABS:
		_slabs.append(_slab())
	_slab_of.resize(SLABS * SLABS)
	_slab_of.fill(Vector2i.MAX)
	return true


## À partir d'ici, chaque morceau moyen vient avec ses arbres, confiés à `with`. À appeler avant la
## première demande ; `home` : la naissance (mm), dont le tour reste libre.
func plant(with: Node3D, home: Vector2i) -> void:
	woods = with
	source.call("plant", true, home)


## Une image. `eye` : le joueur vu de dessus ; `ahead` : sa vitesse au sol. Une seule de ces trois
## choses par image : changer de fenêtre, demander des dalles, choisir les maillages ; puis la pose,
## dans ce qui reste.
func follow(eye: Vector2, ahead: Vector2, delta: float) -> void:
	var from := Time.get_ticks_usec()
	_clock += delta
	_tell("open_eye", eye)
	shade.follow(eye, anchor, woods)
	if soil_maps.is_waiting() and soil_maps.poll():
		_tell("coast_map", soil_maps.coast)
		_tell("sand_map", soil_maps.sand)
		_tell("lawn_map", soil_maps.lawn)
		_tell("earth_map", soil_maps.earth)
		_tell("cloak_map", soil_maps.cloak)
	if _moved_now:
		_moved_now = false
		spent = Time.get_ticks_usec() - from
		return
	if _ask(eye, ahead):
		# Le travail le plus long : la pose reprend à l'image suivante.
		_note(&"ask", from)
		spent = Time.get_ticks_usec() - from
		return
	_scrap.pop_back()
	if _want_slabs(eye):
		_note(&"want", from)
	elif _choice_stale or _eye.distance_squared_to(eye) > 1.0:
		_eye = eye
		_choose()
		_note(&"choose", from)
	_lay(from)
	spent = Time.get_ticks_usec() - from


## Déplace l'origine de `by` pas. L'appelant décale tout le reste dans la même image.
func recentre(by: Vector2i) -> void:
	anchor += by
	var shift := Vector3(by.x, 0.0, by.y) * STEP
	_eye -= Vector2(by) * STEP
	for list: Array[Tile] in [_wide_tiles, _near_tiles, _casters]:
		for tile in list:
			tile.node.position -= shift
	for body in _slabs:
		body.position -= shift
		# La collision doit suivre avant le premier rayon de cette image.
		body.force_update_transform()
	_tell("open_eye", _eye)
	shade.eye = _eye
	_tell_corners()
	_moved_now = true
	moved.emit()


## Tous les morceaux à portée sont là et posés.
func is_whole() -> bool:
	if _middle[FINE] == Vector2i.MAX or not (_jobs.is_empty() and _stale.is_empty()):
		return false
	if _corners_stale or _choice_stale or soil_maps.is_waiting():
		return false
	return _wanted[FINE].is_empty() and _wanted[WIDE].is_empty()


## Morceaux qui manquent : fins au contact du joueur (3 × 3), fins en tout, moyens.
func missing() -> Vector3i:
	var out := Vector3i(0, _wanted[FINE].size(), _wanted[WIDE].size())
	for index: Vector2i in _wanted[FINE]:
		if maxi(absi(index.x - _middle[FINE].x), absi(index.y - _middle[FINE].y)) <= 1:
			out.x += 1
	return out


## Attente la plus longue en cours, en secondes.
func longest_wait() -> float:
	var out := 0.0
	for ring in 2:
		for index: Vector2i in _wanted[ring]:
			out = maxf(out, _clock - float(_wanted[ring][index]))
	return out


# --- Demandes ---


## Vrai si la fenêtre ou la marche a changé.
func _ask(eye: Vector2, ahead: Vector2) -> bool:
	var turned := ahead.length() > 0.5 and _ahead.dot(ahead.normalized()) < 0.7
	if turned:
		_ahead = ahead.normalized()
	var moved := false
	for ring in 2:
		var middle := Vector2i((eye / SIDE[ring]).floor()) + anchor * PER_STEP[ring]
		if middle != _middle[ring]:
			_middle[ring] = middle
			_drop_far(ring)
			moved = true
	if not (moved or turned):
		return false
	for ring in 2:
		var half := KEPT[ring] >> 1
		for y in range(-half, half + 1):
			for x in range(-half, half + 1):
				var index := _middle[ring] + Vector2i(x, y)
				if _shown(ring, index) or _coming[ring].has(index):
					continue
				if not _wanted[ring].has(index):
					_wanted[ring][index] = _clock
				source.call("request", ring, index.x, index.y, _rank(ring, index, eye))
	_corners_stale = true
	return true


## Le plus proche d'abord, puis ce qui est devant. Un morceau moyen couvre seize fins : à distance
## égale, il passe avant.
func _rank(ring: int, index: Vector2i, eye: Vector2) -> int:
	var local := Vector2(index - anchor * PER_STEP[ring])
	var middle := (local + Vector2.ONE * 0.5) * SIDE[ring] - eye
	var gap := (middle.abs() - Vector2.ONE * SIDE[ring] * 0.5).max(Vector2.ZERO).length()
	var front := middle.normalized().dot(_ahead) if gap > 0.0 else 1.0
	return int(gap * (1.5 - 0.5 * front)) * 2 + (0 if ring == WIDE else 1)


func _drop_far(ring: int) -> void:
	var half := KEPT[ring] >> 1
	for list: Dictionary in [chunks[ring], _wanted[ring], _coming[ring]]:
		for index: Vector2i in list.keys():
			var away := (index - _middle[ring]).abs()
			if maxi(away.x, away.y) > half:
				if list == _wanted[ring]:
					source.call("forget", ring, index.x, index.y)
				elif list == _coming[ring]:
					source.call("release", ring, index.x, index.y)
				else:
					_scrap.append_array(list[index].values())
					if ring == FINE:
						_stale.append(index)
						source.call("leave", index.x, index.y)
				if ring == WIDE and woods != null:
					woods.drop(index.x, index.y)
				list.erase(index)
	if ring == WIDE:
		_stale_window()
	# Un morceau en cours de pose est attendu jusqu'à ce qu'il soit montré.
	_jobs = _jobs.filter(
		func(job: Dictionary) -> bool:
			return job.ring != ring or job.kind == &"slab" or _wanted[ring].has(job.index)
	)


# --- Pose ---


func _note(kind: StringName, start: int) -> void:
	var took := Time.get_ticks_usec() - start
	worst[kind] = maxi(int(worst.get(kind, 0)), took)
	_usual[kind] = maxf(took, lerpf(_usual.get(kind, 0.0), took, 0.1))


## Travaux de cette image, tant que le suivant tient dans le budget. S'il n'y tient jamais, il passe
## seul au bout de quelques images. Un sol sous les pieds n'attend pas.
func _lay(from: int) -> void:
	if _corners_stale:
		_corners_stale = false
		var start := Time.get_ticks_usec()
		_tell_corners()
		_note(&"corners", start)
	if not _stale.is_empty():
		var start := Time.get_ticks_usec()
		while not _stale.is_empty() and Time.get_ticks_usec() - from < budget * 3 / 4:
			_dress_wide(_stale.pop_back())
		_note(&"dress", start)
		if not _stale.is_empty():
			return
	if _jobs.size() < PARTS.size():
		_take()
	while not _jobs.is_empty():
		var job: Dictionary = _jobs[0]
		var used := Time.get_ticks_usec() - from
		var fits: bool = used + float(_usual.get(job.kind, 500.0)) <= budget * MARGIN
		if not (fits or job.get("urgent", false) or _patience >= PATIENCE):
			_patience += 1
			return
		_patience = 0
		_jobs.pop_front()
		var start := Time.get_ticks_usec()
		_do(job)
		_note(job.kind, start)


func _do(job: Dictionary) -> void:
	var ring: int = job.ring
	var index: Vector2i = job.index
	match job.kind:
		&"slab":
			_set_slab(index)
		&"heights":
			var chunk: Dictionary = job.chunk
			chunk["heights"] = source.call("heights", ring, index.x, index.y)
			chunks[ring][index] = chunk
			if ring == FINE:
				_slab_middle = Vector2i.MAX
		&"take_a":
			_coming[ring][index] = source.call("map", ring, index.x, index.y, 0)
		&"take_b":
			_coming[ring][index] = source.call("map", ring, index.x, index.y, 1)
		&"map_a", &"map_b":
			_upload(ring, index, job.kind == &"map_a")
		&"plants":
			woods.lay(index.x, index.y, source.call("plants", index.x, index.y))
		&"show":
			_show_chunk(ring, index)


func _take() -> void:
	var start := Time.get_ticks_usec()
	var made: Array = source.call("poll", 1)
	if made.is_empty():
		return
	for tile: Dictionary in made:
		var ring: int = tile.ring
		var index := Vector2i(tile.cx, tile.cy)
		if not _wanted[ring].has(index):
			source.call("release", ring, index.x, index.y)
			continue
		_coming[ring][index] = PackedByteArray()
		var chunk := {"low": tile.low, "high": tile.high, "shown": false}
		if tile.has("pools"):
			chunk["pools"] = [
				tile.pools, tile.pool_vertices, tile.pool_indices, tile.pool_tufts, tile.pool_ends
			]
		for kind in WOODED if ring == WIDE and woods != null else PARTS:
			_jobs.append({"kind": kind, "ring": ring, "index": index, "chunk": chunk})
	_note(&"poll", start)


func _upload(ring: int, index: Vector2i, first: bool) -> void:
	var bytes: PackedByteArray = _coming[ring][index]
	_coming[ring][index] = PackedByteArray()
	var format := Image.FORMAT_RGBAF if first else Image.FORMAT_RGBAH
	var image := Image.create_from_data(POINTS, POINTS, false, format, bytes)
	_maps[ring * 2 + (0 if first else 1)].update_layer(image, _layer(ring, index))
	# Rendre ces octets au pont lui évite d'en réserver d'autres ; les pas ne lisent que l'anneau fin.
	if ring == FINE:
		chunks[ring][index]["a" if first else "b"] = bytes


func _show_chunk(ring: int, index: Vector2i) -> void:
	chunks[ring][index]["shown"] = true
	laid.emit(ring, _clock - float(_wanted[ring][index]))
	_wanted[ring].erase(index)
	_coming[ring].erase(index)
	_corners_stale = true
	if ring == FINE:
		_stale.append(index)
		return
	for i in SPLIT * SPLIT:
		_stale.append(index * SPLIT + Vector2i(i % SPLIT, i / SPLIT))


## Couche d'un morceau : la même place revient tous les `KEPT` morceaux.
func _layer(ring: int, index: Vector2i) -> int:
	return posmod(index.x, KEPT[ring]) + posmod(index.y, KEPT[ring]) * KEPT[ring]


func _shown(ring: int, index: Vector2i) -> bool:
	return chunks[ring].has(index) and chunks[ring][index]["shown"]


## Les deux fenêtres, telles que `map_uv` les lit.
func _tell_corners() -> void:
	var corner := Vector4.ZERO
	for ring in 2:
		var half := KEPT[ring] >> 1
		var first := _middle[ring] - Vector2i.ONE * half
		var table := PackedInt32Array()
		for y in KEPT[ring]:
			for x in KEPT[ring]:
				var index := first + Vector2i(x, y)
				table.append(_layer(ring, index) if _shown(ring, index) else -1)
		_tell("open_fine_at" if ring == FINE else "open_wide_at", table)
		var at := Vector2(first - anchor * PER_STEP[ring]) * SIDE[ring]
		if ring == FINE:
			corner = Vector4(at.x, at.y, corner.z, corner.w)
		else:
			corner = Vector4(corner.x, corner.y, at.x, at.y)
	_tell("open_corner", corner)
	_tell("open_home", world_at(Vector2.ZERO))


# --- Dalles dessinées ---


## Toute la fenêtre moyenne est à revoir : une grande dalle par morceau fin.
func _stale_window() -> void:
	_stale.clear()
	var first := (_middle[WIDE] - Vector2i.ONE) * SPLIT
	for y in BLOCKS:
		for x in BLOCKS:
			_stale.append(first + Vector2i(x, y))


## Rhabille la grande dalle d'un morceau fin. Sa place dans la liste revient tous les douze
## morceaux, donc une dalle ne bouge que lorsqu'elle sort de la fenêtre.
func _dress_wide(index: Vector2i) -> void:
	var local := index - (_middle[WIDE] - Vector2i.ONE) * SPLIT
	if mini(local.x, local.y) < 0 or maxi(local.x, local.y) >= BLOCKS:
		return
	var tile := _wide_tiles[posmod(index.x, BLOCKS) + posmod(index.y, BLOCKS) * BLOCKS]
	_dress(tile, index)
	if tile.layer != BARE and _eye.is_finite() and _suit(tile):
		_choice_stale = true
	elif not _eye.is_finite():
		_choice_stale = true


## Pose une dalle : place, cartes lues, boîte. Sans carte qui la porte, elle reste nue. Ne fait rien
## si rien n'a changé.
func _dress(tile: Tile, index: Vector2i) -> void:
	var parent := Vector2i((Vector2(index) / SPLIT).floor())
	var fine := _shown(FINE, index)
	var wide := _shown(WIDE, parent)
	var layer := _layer(FINE, index) if fine else (-1 if wide else BARE)
	if tile.index == index and tile.layer == layer and tile.wide == wide:
		return
	tile.index = index
	tile.layer = layer
	tile.wide = wide
	tile.level = -1
	if layer == BARE:
		tile.node.visible = false
		return
	var at := Vector2(index - anchor * PER_STEP[FINE]) * SIDE[FINE] + tile.corner
	tile.node.position = Vector3(at.x, tile.node.position.y, at.y)
	var chunk: Dictionary = chunks[FINE][index] if fine else chunks[WIDE][parent]
	var low: float = chunk["low"] - 3.0
	tile.node.custom_aabb = AABB(
		Vector3(0.0, low, 0.0), Vector3(tile.size, float(chunk["high"]) + 3.0 - low, tile.size)
	)
	var inside := Vector2(index - parent * SPLIT) * SIDE[FINE]
	tile.node.set_instance_shader_parameter(
		"open_ring", Vector4(_layer(WIDE, parent), inside.x, inside.y, 0.0)
	)


func _finesse(tile: Tile, mesh: String, level: int) -> void:
	if tile.level == level:
		return
	tile.level = level
	tile.node.mesh = _meshes[mesh]
	tile.node.set_instance_shader_parameter(
		"open_tile", Vector4(tile.corner.x, tile.corner.y, level, tile.layer)
	)


## Maillage de chaque dalle selon sa distance au joueur. Deux voisines qui diffèrent se touchent là
## où la plus fine a fini de fondre : pas de fente.
func _choose() -> void:
	if not _eye.is_finite():
		return
	_choice_stale = false
	var close: Array[Vector2i] = []
	for tile in _wide_tiles:
		if tile.layer != BARE and _suit(tile):
			close.append(tile.index)
	for group in NEAR_BLOCKS:
		if _split[group] != Vector2i.MAX and not _split[group] in close:
			_split[group] = Vector2i.MAX
			for i in SPLIT * SPLIT:
				_near_tiles[group * SPLIT * SPLIT + i].node.visible = false
				_casters[group * SPLIT * SPLIT + i].node.visible = false
	for index in close:
		if not index in _split:
			_split[_split.find(Vector2i.MAX)] = index
	for i in _near_tiles.size():
		var index := _split[i / (SPLIT * SPLIT)]
		if index == Vector2i.MAX:
			continue
		var tile := _near_tiles[i]
		var twin := _casters[i]
		_dress(tile, index)
		_dress(twin, index)
		var fine := _gap(tile.node.position, TILE) < REACH.x
		_finesse(tile, "fine" if fine else "mid", 0 if fine else 1)
		_finesse(twin, "mid", 1)
		tile.node.visible = true
		twin.node.visible = fine and _proxy
		# Une propriété réécrite, même égale, compte pour le moteur comme un déplacement : tout le sol
		# passait dans la passe des objets qui bougent, et parfois dans les deux à la fois.
		var casts := (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if fine and _proxy
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		if tile.node.cast_shadow != casts:
			tile.node.cast_shadow = casts


## Maillage d'une grande dalle. Vrai si elle est assez près pour laisser la place aux petites.
func _suit(tile: Tile) -> bool:
	var gap := _gap(tile.node.position, SIDE[FINE])
	tile.node.visible = gap >= REACH.x
	if gap < REACH.x:
		return true
	if gap < REACH.y:
		_finesse(tile, "mid_wide", 1)
	else:
		_finesse(tile, "far", 2)
	return false


## Du joueur au bord de la dalle, vu de dessus.
func _gap(at: Vector3, size: float) -> float:
	var middle := Vector2(at.x, at.z) + Vector2.ONE * size * 0.5
	return ((_eye - middle).abs() - Vector2.ONE * size * 0.5).max(Vector2.ZERO).length()


func _tile(corner: Vector2, size: float) -> Tile:
	var tile := Tile.new()
	tile.corner = corner
	tile.size = size
	tile.node.material_override = near_material
	tile.node.visible = false
	add_child(tile.node)
	return tile


# --- Collision ---


func _slab() -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var field := HeightMapShape3D.new()
	field.map_width = SLAB_POINTS
	field.map_depth = SLAB_POINTS
	holder.shape = field
	body.add_child(holder)
	# Échelle uniforme, comme sur la rive : les hauteurs sont divisées d'autant.
	body.scale = Vector3.ONE * PITCH[FINE]
	body.position.y = -2.0e4
	add_child(body)
	return body


## Demande les dalles qui manquent autour du joueur, la plus proche d'abord. Vrai s'il a fallu voir.
func _want_slabs(eye: Vector2) -> bool:
	var middle := Vector2i((eye / TILE).floor()) + anchor * PER_STEP[FINE] * SPLIT
	if middle == _slab_middle:
		return false
	_slab_middle = middle
	_jobs = _jobs.filter(func(job: Dictionary) -> bool: return job.kind != &"slab")
	var found: Array[Dictionary] = []
	var half := SLABS >> 1
	for y in range(-half, half + 1):
		for x in range(-half, half + 1):
			var index := middle + Vector2i(x, y)
			if _slab_of[_slab_place(index)] == index:
				continue
			if chunks[FINE].has(Vector2i((Vector2(index) / SPLIT).floor())):
				var away := maxi(absi(x), absi(y))
				found.append(
					{
						"kind": &"slab",
						"ring": FINE,
						"index": index,
						"away": away,
						"urgent": away < 2
					}
				)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.away < b.away)
	_jobs = found + _jobs
	return true


func _slab_place(index: Vector2i) -> int:
	return posmod(index.x, SLABS) + posmod(index.y, SLABS) * SLABS


func _set_slab(index: Vector2i) -> void:
	var parent := Vector2i((Vector2(index) / SPLIT).floor())
	var chunk: Dictionary = chunks[FINE].get(parent, {})
	if chunk.is_empty():
		return
	var first := (index - parent * SPLIT) * (SLAB_POINTS - 1)
	var place := _slab_place(index)
	var body := _slabs[place]
	var field: HeightMapShape3D = (body.get_child(0) as CollisionShape3D).shape
	field.map_data = source.call("slab", chunk["heights"], first.x, first.y)
	var at := (Vector2(index - anchor * PER_STEP[FINE] * SPLIT) + Vector2.ONE * 0.5) * TILE
	body.position = Vector3(at.x, 0.0, at.y)
	body.force_update_transform()
	_slab_of[place] = index


## Le sol fin et sa collision sont là, sous ce point.
func bears(at: Vector2) -> bool:
	var slab := Vector2i((at / TILE).floor()) + anchor * PER_STEP[FINE] * SPLIT
	var parent := Vector2i((Vector2(slab) / SPLIT).floor())
	return chunks[FINE].has(parent) and _slab_of[_slab_place(slab)] == slab


## Dalles posées autour d'un point, sur les neuf qui le touchent.
func slabs_ready(at: Vector2) -> int:
	var middle := Vector2i((at / TILE).floor()) + anchor * PER_STEP[FINE] * SPLIT
	var count := 0
	for y in range(-1, 2):
		for x in range(-1, 2):
			var index := middle + Vector2i(x, y)
			count += int(_slab_of[_slab_place(index)] == index)
	return count


# --- Lecture d'un point ---


## Place dans la carte du monde (m) d'un point du repère de Godot, est-ouest enroulé.
func world_at(at: Vector2) -> Vector2:
	var steps := Vector2(posmod(anchor.x, int(SoilMaps.SIZE.x / STEP)), anchor.y)
	return steps * STEP + at


## Morceau qui porte le point et place dedans, en pas : [fiche, i, j] ; vide si aucun n'est là.
func _under(x: float, z: float) -> Array:
	for ring in 2:
		var cell := Vector2(x, z) / SIDE[ring]
		var local := cell.floor()
		var chunk: Variant = chunks[ring].get(Vector2i(local) + anchor * PER_STEP[ring])
		if chunk is Dictionary:
			var at := (cell - local) * (POINTS - 1)
			return [chunk, at.x, at.y]
	return []


## Sur le triangle dessiné et touché, pas entre quatre points.
func height(x: float, z: float) -> float:
	var found := _under(x, z)
	if found.is_empty():
		return 0.0
	var heights: PackedFloat32Array = found[0]["heights"]
	var x_in: float = found[1]
	var z_in: float = found[2]
	var i := mini(int(x_in), POINTS - 2)
	var j := mini(int(z_in), POINTS - 2)
	var u := x_in - i
	var v := z_in - j
	var at := j * POINTS + i
	var right := heights[at + 1]
	var down := heights[at + POINTS]
	if u + v <= 1.0:
		var near := heights[at]
		return near + (right - near) * u + (down - near) * v
	var far := heights[at + POINTS + 1]
	return far + (down - far) * (1.0 - u) + (right - far) * (1.0 - v)


## Hauteur, humidité, ruissellement, roche.
func sample(x: float, z: float) -> Vector4:
	return _read(x, z, "a", 16)


## Pente x, pente z, occlusion, taches.
func sample_extra(x: float, z: float) -> Vector4:
	return _read(x, z, "b", 8)


func _read(x: float, z: float, map: String, stride: int) -> Vector4:
	var found := _under(x, z)
	if found.is_empty():
		return Vector4.ZERO
	var chunk: Dictionary = found[0]
	if not chunk.has(map):
		return Vector4.ZERO
	var bytes: PackedByteArray = chunk[map]
	var x_in: float = found[1]
	var z_in: float = found[2]
	var i := mini(int(x_in), POINTS - 2)
	var j := mini(int(z_in), POINTS - 2)
	var u := x_in - i
	var v := z_in - j
	var out := Vector4.ZERO
	for k in 4:
		var weight := (u if k & 1 else 1.0 - u) * (v if k >> 1 else 1.0 - v)
		var at := ((j + (k >> 1)) * POINTS + i + (k & 1)) * stride
		for channel in 4:
			var value := (
				bytes.decode_float(at + channel * 4)
				if stride == 16
				else bytes.decode_half(at + channel * 2)
			)
			out[channel] += value * weight
	return out


func normal(x: float, z: float) -> Vector3:
	var slope := sample_extra(x, z)
	return Vector3(-slope.x, 1.0, -slope.y).normalized()


func height_range(center: Vector2, half: float) -> Vector2:
	var out := Vector2(INF, -INF)
	for j in 9:
		for i in 9:
			var h := height(center.x + (i / 4.0 - 1.0) * half, center.y + (j / 4.0 - 1.0) * half)
			out = Vector2(minf(out.x, h), maxf(out.y, h))
	return out


## La mer, partout au même niveau ; aucune rivière.
func water_y(_z: float) -> float:
	return SEA


func river_x(_z: float) -> float:
	return NEAR_SIZE


func river_half(_z: float) -> float:
	return 0.0


# --- Ce que le paysage de la rive demande à son sol ---


func bind(material: ShaderMaterial) -> void:
	Place.bind(material)
	var names := ["open_a_fine", "open_b_fine", "open_a_wide", "open_b_wide"]
	for i in names.size():
		material.set_shader_parameter(names[i], _maps[i])


## Une matière de plus lit les cartes du sol ouvert (l'herbe) : elle reçoit tout ce qui les situe.
func share(material: ShaderMaterial) -> void:
	_skins.append(material)
	for title: String in _told:
		material.set_shader_parameter(title, _told[title])


func _tell(title: String, value: Variant) -> void:
	_told[title] = value
	for skin in _skins:
		skin.set_shader_parameter(title, value)


func set_geometry(_far_cells: int, coarse_shadow: bool) -> void:
	_proxy = coarse_shadow
	_choose()


func show_distant(_on: bool) -> void:
	pass


## Grille plate avec jupe, comme `ground.gd` : la hauteur vient du shader.
func _grid(size: float, cells: int, skirt: float) -> ArrayMesh:
	var side := cells + 3
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var drops := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in side:
		for i in side:
			var rim := i == 0 or j == 0 or i == side - 1 or j == side - 1
			vertices.append(
				Vector3(clampi(i - 1, 0, cells), 0.0, clampi(j - 1, 0, cells)) * size / cells
			)
			normals.append(Vector3.UP)
			drops.append(Vector2(skirt if rim else 0.0, 0.0))
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = drops
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
