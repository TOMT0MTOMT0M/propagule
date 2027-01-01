extends RefCounted
## Ce que le satellite sait du monde : la carte (48 m), le sol vrai à 24 m pour le monde entier, et six
## étages plus fins autour du point visé, de 12 m à 0,375 m. Tout vient de `PlanetMap` (pont Rust).
##
## Un étage est une image de 1 280 points qui boucle, faite de 5 × 5 carrés. Un carré absent laisse voir
## l'étage du dessus ; un carré arrivé fond en `MELT` secondes, sans bord : son poids est porté par ses
## coins, et un coin vaut le plus faible des quatre carrés qui le touchent.

const WIDTH := 64512.0
const DEPTH := 32256.0
const CELLS := Vector2i(1344, 672)
const FINEST_MM := 375
const TIERS := 6
const TILE := 256
const KEPT := 5
const MELT := 0.5
## Relais d'envoi : trois images d'avance à quatre carrés par image.
const RELAYS := 16
## Le monde à 24 m : 14 × 7 carrés de 192 points.
const WIDE := Vector2i(2688, 1344)
const WIDE_TILE := 192
const WIDE_ID := 1000
const CACHE := "user://satellite/"
const NOISE_SIZE := 512
## Tours de chaque échelle de bruit autour du monde, comme `TURNS` dans `planet_air.gdshaderinc`.
const TURNS: Array[float] = [3.0, 11.0, 47.0, 211.0, 953.0, 4219.0, 18701.0]

## Rotation de chaque échelle, comme `LEAN` ; matières : rotation puis motifs par mètre, comme `MATTER`.
const LEAN: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.921, 0.390), Vector2(0.697, -0.717),
	Vector2(0.454, 0.891), Vector2(0.878, -0.479), Vector2(0.326, 0.945)
]
const MATTER: Array[Vector3] = [Vector3(0.878, 0.479, 0.302), Vector3(0.324, -0.946, 0.073)]

const GpuBake := preload("res://landscape/gpu_bake.gd")
const Place := preload("res://landscape/place.gd")
const Tints := preload("res://satellite/tints.gd")


class Slot:
	var tile := Vector2i.MAX
	var present := false
	var fade := 0.0


var map: Object
## La carte est lue : on peut dessiner.
var ready := false
## Textures à donner aux matières, par nom d'uniforme.
var textures := {}
var world_ready := 0.0
var tier_first := TIERS

var _seed := 1
var _lakes := PackedFloat32Array()
var _slots: Array = []
var _weights: Texture2DArray
var _heights := RID()
var _relays: Array[RID] = []
var _relay := 0
var _device: RenderingDevice
## Le monde à 24 m : son image, sa texture une fois faite, son fichier, et les carrés qui manquent.
var _wide: Image
var _wide_shown: ImageTexture
var _wide_path := ""
var _wide_left := 0
var _wide_task := -1
var _wide_done := false
var _weights_stale := true
## Lecture de la carte, une étape par image : le numéro de la suivante, et les calculs en fil en cours.
var _stage := 0
var _tasks: Array[int] = []
var _altitude: PackedByteArray
var climate: PackedByteArray
var ground_kind: PackedByteArray
## Ce que les fils ont fait, une place par fil : le bruit et les matières, puis ce qui vient de la carte.
var _early := {}
var _drawn := {}


func open(world_seed: int) -> bool:
	if not ClassDB.class_exists("PlanetMap"):
		push_error("SATELLITE: PlanetMap is missing from the bridge")
		return false
	_seed = world_seed
	map = ClassDB.instantiate("PlanetMap")
	map.call("configure", world_seed)
	_make_tiers()
	if _device != null:
		# Lu ici d'abord : son premier appel écrit, et `gpu_bake.gd` le relit dans le fil.
		Place.get_value("ground_kit")
		_tasks.append(WorkerThreadPool.add_task(_draw_early))
	return true


## Lit la carte dès qu'elle est prête, une étape par appel : l'image ne se fige pas. `true` une fois faite.
func read_map() -> bool:
	if ready:
		return true
	if not map.call("is_ready"):
		return false
	# Les couches de la carte se lisent pendant que le bruit et les matières se préparent ; à la fin, tout
	# doit être là.
	if _stage == 4:
		if not _tasks.all(func(task: int) -> bool: return WorkerThreadPool.is_task_completed(task)):
			return false
		_wait_tasks()
	match _stage:
		0:
			_altitude = map.call("overview", 0)
			_lakes = map.call("overview", 3).to_float32_array()
		1:
			climate = map.call("overview", 1)
			# Sans carte graphique, rien ne se dessine : la carte et ses lieux suffisent.
			ready = _device == null
		2:
			ground_kind = map.call("overview", 2)
		3:
			_tasks.append(WorkerThreadPool.add_task(_draw_maps.bind(map.call("overview", 4))))
			_tasks.append(WorkerThreadPool.add_task(_find_wide))
		4:
			for made: Dictionary in [_early, _drawn]:
				textures.merge(made)
				made.clear()
			_show_wide()
			ready = true
	_stage += 1
	return ready


## Dans un fil, dès l'ouverture : le bruit et les matières ne doivent rien à la planète. Chaque calcul
## graphique a son propre périphérique, créé et rendu dans son fil.
func _draw_early() -> void:
	_early["noise_map"] = _noise()
	var bake := GpuBake.new()
	_early["layers"] = bake.texture_arrays(0, 9, 1024, "mat", [0, 2, 3, 4, 5, 7])[0]
	bake.dispose()


## Dans un fil, une fois la carte lue : ses images, le tracé des rivières et les teintes.
func _draw_maps(relief: PackedByteArray) -> void:
	_drawn["map_relief"] = _picture(relief, Image.FORMAT_RGBA8)
	_drawn["map_height"] = _picture(_altitude, Image.FORMAT_RF)
	_drawn["map_climate"] = _picture(climate, Image.FORMAT_RGBA8)
	_drawn["map_ground"] = _picture(ground_kind, Image.FORMAT_RGBA8)
	_drawn["map_lake"] = _picture(_lakes.to_byte_array(), Image.FORMAT_RF)
	_trace_streams(_altitude.to_float32_array(), ground_kind)
	_drawn.merge(Tints.make(climate, ground_kind))


## Climat et nature du sol sont lus.
func has_climate() -> bool:
	return _stage > 2


## Aucun calcul en cours : fermer n'attendra pas.
func is_idle() -> bool:
	var tasks := _tasks.duplicate()
	if _wide_task >= 0:
		tasks.append(_wide_task)
	var ended := func(task: int) -> bool: return WorkerThreadPool.is_task_completed(task)
	return (map == null or map.call("is_ready")) and tasks.all(ended)


func _wait_tasks() -> void:
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()


## Température moyenne d'un lieu, en degrés. La carte la garde de 0 à 100, étirée sur un octet.
func celsius(x: float, y: float) -> float:
	return climate[_cell_at(x, y) * 4] / 2.55 * 0.8 - 20.0


## Niveau de l'eau (mer ou lac) sous un point, -10 000 à sec.
func water_level(x: float, y: float) -> float:
	return _lakes[_cell_at(x, y)]


func _cell_at(x: float, y: float) -> int:
	var column := posmod(int(floor(x / 48.0)), CELLS.x)
	var row := clampi(int(floor(y / 48.0)), 0, CELLS.y - 1)
	return row * CELLS.x + column


## Ce que l'œil touche : le sol, ou l'eau qui le couvre.
func surface(x: float, y: float) -> float:
	var h: float = map.call("height_mm", roundi(x * 1000.0), roundi(y * 1000.0)) / 1000.0
	return maxf(h, maxf(0.0, water_level(x, y)))


## Tient les étages autour de (x, y), assez fins pour un pixel de `pixel` mètres au sol.
func follow(x: float, y: float, pixel: float) -> void:
	if _device == null:
		return
	tier_first = clampi(floori(log(maxf(pixel, 0.01) / 0.375) / log(2.0) + 0.35), 0, TIERS)
	for tier in TIERS:
		var side := FINEST_MM / 1000.0 * (1 << tier) * TILE
		var middle := Vector2i(floori(x / side), floori(y / side))
		for j in range(-2, 3):
			for i in range(-2, 3):
				var tile := middle + Vector2i(i, j)
				var number := posmod(tile.y, KEPT) * KEPT + posmod(tile.x, KEPT)
				var slot: Slot = _slots[tier][number]
				# Un étage trop fin pour la vue garde ce qu'il a, et ne demande rien.
				if slot.tile == tile:
					continue
				if tier < tier_first and slot.tile == Vector2i.MAX:
					continue
				var id := tier * KEPT * KEPT + number
				map.call("forget", id)
				slot.present = false
				slot.fade = 0.0
				slot.tile = Vector2i.MAX
				_weights_stale = true
				if tier < tier_first:
					continue
				slot.tile = tile
				var step := FINEST_MM << tier
				map.call(
					"request_patch", id, tile.x * TILE * step, tile.y * TILE * step, step, TILE,
					1000 + (TIERS - 1 - tier) * 100 + maxi(absi(i), absi(j)) * 10 + absi(i) + absi(j)
				)


## Reçoit les carrés finis et avance les fondus. À appeler à chaque image.
func step(delta: float, most := 4) -> void:
	if _device == null:
		return
	for made: Dictionary in map.call("poll", most):
		var id: int = made["id"]
		if id >= WIDE_ID:
			var tile := id - WIDE_ID
			var part := Image.create_from_data(
				WIDE_TILE, WIDE_TILE, false, Image.FORMAT_RF, made["heights"]
			)
			var spot := Vector2i(tile % 14, tile / 14) * WIDE_TILE
			_wide.blit_rect(part, Rect2i(0, 0, WIDE_TILE, WIDE_TILE), spot)
			_wide_left -= 1
			if _wide_left == 0:
				_wide_task = WorkerThreadPool.add_task(_finish_wide)
			continue
		var tier := id / (KEPT * KEPT)
		var number := id % (KEPT * KEPT)
		var slot: Slot = _slots[tier][number]
		if slot.tile == Vector2i.MAX or slot.present:
			continue
		_upload(tier, number, made["heights"])
		slot.present = true
	if _wide_task >= 0 and WorkerThreadPool.is_task_completed(_wide_task):
		WorkerThreadPool.wait_for_task_completion(_wide_task)
		_wide_task = -1
		_show_wide()
	if _wide_done:
		world_ready = minf(world_ready + delta / MELT, 1.0)
	for tier in TIERS:
		for slot: Slot in _slots[tier]:
			if slot.present and slot.fade < 1.0:
				slot.fade = minf(slot.fade + delta / MELT, 1.0)
				_weights_stale = true
	if _weights_stale:
		_weigh()


## Plus rien en attente, plus aucun fondu.
func settled() -> bool:
	if ready and _device == null:
		return true
	if not ready or world_ready < 1.0:
		return false
	for tier in range(tier_first, TIERS):
		for slot: Slot in _slots[tier]:
			if slot.fade < 1.0:
				return false
	return true


func close() -> void:
	_wait_tasks()
	if _wide_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_wide_task)
		_wide_task = -1
	map = null
	var shown: Texture2DArrayRD = textures.get("tier_height")
	textures.clear()
	if shown != null:
		shown.texture_rd_rid = RID()
	for part in _relays:
		_device.free_rid(part)
	_relays.clear()
	if _heights.is_valid():
		_device.free_rid(_heights)
		_heights = RID()


func _picture(data: PackedByteArray, format: Image.Format) -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(CELLS.x, CELLS.y, false, format, data)
	)


func _make_tiers() -> void:
	_device = RenderingServer.get_rendering_device()
	if _device == null:
		return
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	format.width = TILE * KEPT
	format.height = TILE * KEPT
	format.array_layers = TIERS
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	_heights = _device.texture_create(format, RDTextureView.new())
	_device.texture_clear(_heights, Color.BLACK, 0, 1, 0, TIERS)
	var small := RDTextureFormat.new()
	small.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	small.width = TILE
	small.height = TILE
	small.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	for _k in RELAYS:
		_relays.append(_device.texture_create(small, RDTextureView.new()))
	var shown := Texture2DArrayRD.new()
	shown.texture_rd_rid = _heights
	textures["tier_height"] = shown
	var blanks: Array[Image] = []
	for tier in TIERS:
		var slots: Array[Slot] = []
		for _k in KEPT * KEPT:
			slots.append(Slot.new())
		_slots.append(slots)
		blanks.append(Image.create_empty(KEPT, KEPT, false, Image.FORMAT_RF))
	_weights = Texture2DArray.new()
	_weights.create_from_images(blanks)
	textures["tier_weight"] = _weights


## L'envoi passe par des relais gardés, plutôt que par une texture créée et lâchée à chaque carré.
func _upload(tier: int, number: int, heights: PackedByteArray) -> void:
	var part := _relays[_relay]
	_relay = (_relay + 1) % _relays.size()
	_device.texture_update(part, 0, heights)
	var spot := Vector3(number % KEPT * TILE, number / KEPT * TILE, 0)
	_device.texture_copy(part, _heights, Vector3.ZERO, spot, Vector3(TILE, TILE, 1), 0, 0, 0, tier)


## Poids des coins : le plus faible des quatre carrés voisins, vus dans la fenêtre et non dans la boucle.
func _weigh() -> void:
	_weights_stale = false
	for tier in TIERS:
		var picture := Image.create_empty(KEPT, KEPT, false, Image.FORMAT_RF)
		for j in KEPT:
			for i in KEPT:
				var least := 1.0
				var tiles: Array[Vector2i] = []
				for k in 4:
					var number := posmod(j - (k >> 1), KEPT) * KEPT + posmod(i - (k & 1), KEPT)
					var slot: Slot = _slots[tier][number]
					least = minf(least, slot.fade)
					tiles.append(slot.tile + Vector2i(k & 1, k >> 1))
				# Au bord de la fenêtre, les voisins de la boucle ne sont pas voisins dans le monde.
				if tiles[1] != tiles[0] or tiles[2] != tiles[0] or tiles[3] != tiles[0]:
					least = 0.0
				picture.set_pixel(i, j, Color(least, 0.0, 0.0))
		_weights.update_layer(picture, tier)


## Le monde à 24 m, gardé sur disque : son calcul prend une dizaine de secondes. La clé porte la carte
## et le pont lui-même : un changement de l'un ou de l'autre le refait. Dans un fil : l'empreinte du pont
## et la lecture figeaient l'image où la planète apparaît.
func _find_wide() -> void:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(_altitude)
	var bridge := FileAccess.get_md5("res://addons/propagule/bin/godot_bridge.dll")
	var key := "%s%s" % [context.finish().hex_encode().left(12), bridge.left(8)]
	_wide_path = CACHE + "wide_%s.bin" % key
	DirAccess.make_dir_recursive_absolute(CACHE)
	var kept := PackedByteArray()
	if FileAccess.file_exists(_wide_path):
		kept = FileAccess.get_file_as_bytes(_wide_path)
	if kept.size() == WIDE.x * WIDE.y * 4:
		_wide = Image.create_from_data(WIDE.x, WIDE.y, false, Image.FORMAT_RF, kept)
		_dress_wide()
	else:
		_wide = Image.create_empty(WIDE.x, WIDE.y, false, Image.FORMAT_RF)


## Montre le monde à 24 m s'il est fait ; sinon demande ses carrés au pont, qui ne répond qu'au fil
## principal.
func _show_wide() -> void:
	if _wide_shown != null:
		textures["world_height"] = _wide_shown
		_wide_done = true
		return
	_wide_left = 14 * 7
	var side := WIDE_TILE * 24000
	for tile in _wide_left:
		map.call(
			"request_patch", WIDE_ID + tile, tile % 14 * side, tile / 14 * side, 24000, WIDE_TILE, tile
		)


## Dans un fil, une fois le dernier carré reçu.
func _finish_wide() -> void:
	var old := Array(DirAccess.get_files_at(CACHE)).filter(
		func(name: String) -> bool: return name.begins_with("wide_")
	)
	# Quatre mondes gardés au plus, 14 Mo chacun.
	while old.size() > 3:
		DirAccess.remove_absolute(CACHE + str(old.pop_front()))
	var file := FileAccess.open(_wide_path, FileAccess.WRITE)
	if is_instance_valid(file):
		file.store_buffer(_wide.get_data())
		file.close()
	_dress_wide()


func _dress_wide() -> void:
	_wide.generate_mipmaps()
	_wide_shown = ImageTexture.create_from_image(_wide)


## Quatre bruits indépendants, répartis également de 0 à 1 : leur moyenne est 0,5 à tous les mips.
func _noise() -> ImageTexture:
	var path := CACHE + "noise_1.bin"
	DirAccess.make_dir_recursive_absolute(CACHE)
	var data := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if data.size() != NOISE_SIZE * NOISE_SIZE * 4:
		data.resize(NOISE_SIZE * NOISE_SIZE * 4)
		for k in 4:
			var noise := FastNoiseLite.new()
			noise.seed = 71 + k * 13
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 8.0 / NOISE_SIZE
			noise.fractal_octaves = 6
			noise.fractal_gain = 0.55
			var one := noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()
			var count := PackedInt32Array()
			count.resize(256)
			for value in one:
				count[value] += 1
			var rank := PackedByteArray()
			rank.resize(256)
			var below := 0
			for value in 256:
				rank[value] = clampi(roundi((below + count[value] * 0.5) * 255.0 / one.size()), 0, 255)
				below += count[value]
			for i in one.size():
				data[i * 4 + k] = rank[one[i]]
		var file := FileAccess.open(path, FileAccess.WRITE)
		if is_instance_valid(file):
			file.store_buffer(data)
	var picture := Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RGBA8, data)
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)


## Le tracé des rivières : chaque case de rivière reçoit une courbe, du milieu vers l'amont principal au
## milieu vers l'aval. Un affluent finit sur la courbe de la case où il se jette.
func _trace_streams(altitude: PackedFloat32Array, ground: PackedByteArray) -> void:
	var rivers := PackedInt32Array()
	for cell in CELLS.x * CELLS.y:
		if ground[cell * 4] == 3:
			rivers.append(cell)
	var down := {}
	var feeder := {}
	for cell in rivers:
		var best := -1.0
		var flow := ground[cell * 4 + 1]
		for side in 9:
			var step := Vector2i(side % 3 - 1, side / 3 - 1)
			var other := _neighbour(cell, step)
			if step == Vector2i.ZERO or other < 0 or ground[other * 4] == 0:
				continue
			if ground[other * 4] == 3 and ground[other * 4 + 1] < flow:
				continue
			# Un lac compte pour son niveau, pas pour son fond : sinon son émissaire y retournerait.
			var low := _lakes[other] if ground[other * 4] == 2 else altitude[other]
			var drop := (altitude[cell] - low) / Vector2(step).length() + 1000.0
			if drop > best:
				best = drop
				down[cell] = step
	for cell: int in down:
		var other := _neighbour(cell, down[cell])
		if ground[other * 4] == 3:
			if not feeder.has(other) or ground[feeder[other] * 4 + 1] < ground[cell * 4 + 1]:
				feeder[other] = cell
	var shape := PackedByteArray()
	shape.resize(CELLS.x * CELLS.y * 4)
	var width := PackedByteArray()
	width.resize(CELLS.x * CELLS.y * 4)
	# Un numéro par cours d'eau, de la source à son confluent : le shader arrondit la rencontre de deux numéros.
	var number := {}
	for cell in rivers:
		var path: Array[int] = []
		var here := cell
		while not number.has(here) and not path.has(here):
			path.append(here)
			if not down.has(here):
				break
			var next := _neighbour(here, down[here])
			if ground[next * 4] != 3 or feeder.get(next) != here:
				break
			here = next
		var own: int = number.get(here, 1 + cell * 97 % 254)
		for one in path:
			number[one] = own
	for cell in rivers:
		var own := _stream_width(ground, cell)
		var from := Vector2.ZERO
		if feeder.has(cell):
			from = -Vector2(down[feeder[cell]]) * 0.5
		else:
			# Un émissaire part du lac, pas du milieu de sa première case.
			for side in 9:
				var step := Vector2i(side % 3 - 1, side / 3 - 1)
				var other := _neighbour(cell, step)
				if other >= 0 and ground[other * 4] == 2 and step != down.get(cell, step):
					from = Vector2(step)
		var to := Vector2.ZERO
		if down.has(cell):
			var step := Vector2(down[cell])
			var other := _neighbour(cell, down[cell])
			if ground[other * 4] != 3:
				to = step
			elif feeder.get(other) == cell:
				to = step * 0.5
			else:
				var head := -Vector2(down[feeder[other]]) * 0.5
				var tail := Vector2(down.get(other, Vector2i.ZERO)) * 0.5
				to = step + head * 0.25 + tail * 0.25
				# Un affluent large s'arrête avant le milieu : son bout rond ressortirait sur la rive d'en face.
				to -= to.normalized() * 0.45 * minf(_stream_width(ground, other), own) / 48.0
		# Une case sans amont ni aval ne serait qu'un rond d'eau au milieu des arbres.
		if from == to:
			continue
		for k in 4:
			var value: float = [from.x, from.y, to.x, to.y][k]
			shape[cell * 4 + k] = clampi(roundi(value * 84.0 + 127.0), 0, 255)
		# Largeur d'un bout à l'autre de la case : une source naît d'un filet, une embouchure s'ouvre.
		var above := own * 0.35
		if feeder.has(cell):
			above = (own + _stream_width(ground, feeder[cell])) * 0.5
		elif from != Vector2.ZERO:
			above = own
		var below := own * 1.3
		if down.has(cell):
			var other := _neighbour(cell, down[cell])
			if feeder.get(other) == cell:
				below = (own + _stream_width(ground, other)) * 0.5
			elif ground[other * 4] == 3:
				below = own * 0.85
		width[cell * 4] = clampi(roundi(above * 255.0 / 64.0), 1, 255)
		width[cell * 4 + 1] = clampi(roundi(below * 255.0 / 64.0), 1, 255)
		width[cell * 4 + 2] = number[cell]
	_drawn["map_stream"] = _picture(shape, Image.FORMAT_RGBA8)
	_drawn["map_width"] = _picture(width, Image.FORMAT_RGBA8)


func _stream_width(ground: PackedByteArray, cell: int) -> float:
	return 3.2 * pow(pow(2.0, ground[cell * 4 + 1] / 15.0) / 220.0, 0.55)


func _neighbour(cell: int, step: Vector2i) -> int:
	var row := cell / CELLS.x + step.y
	if row < 0 or row >= CELLS.y:
		return -1
	return row * CELLS.x + posmod(cell % CELLS.x + step.x, CELLS.x)
