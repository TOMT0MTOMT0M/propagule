extends SceneTree
## La pose de l'herbe triée (`grass_beds.gd`) sans carte graphique ni fenêtre. Rend `GRASS-BEDS: PASS` ou
## `GRASS-BEDS: FAIL`.
##
## `godot --headless --path godot --script res://world/grass_beds_proof.gd -- [--grass-cook=off] [--new=<open_cover.gd>] [--old=<open_cover.gd>] [--csv=<fichier>] [--beds=<grass_beds.gd>] [--only=relay|refused]`
##
## Le vrai sol (`open_ground.gd`) et la vraie herbe (`open_cover.gd`), avec un terrain, des arbres et un tri feints
## (`FakeSource`, `FakeShade`, `FakeCook`) : le tri rend ses comptes deux images plus tard. À chaque image, et de force,
## tuile par tuile, sur la grille montrée de chaque famille :
## 1. toute tuile dont l'œil peut voir un brin est là, si son sol l'est ;
## 2. sa liste a été dressée pour elle, au bon endroit, avec un poids des arbres et un sol encore vrais, ou entière ;
## 3. chaque quart dessine au moins les touffes que l'œil peut voir de cette liste ;
## 4. une seule grille par famille, et toutes à la même portée.
## 5. un réglage ou un corps neuf finit par s'échanger, même en course à 17 images par seconde, et rien n'attend sans fin ;
## 6. quand une famille s'éteint ou s'allume, le centre garde toujours de l'herbe (`_check_centre`) ;
## 7. si la carte refuse un atlas, l'herbe d'avant le tri est là dans la même image ;
## 8. le temps de `follow`, par cas, sous `LIMIT` : l'envoi à la carte (0,3 à 1,3 ms) n'y est pas. Sur une machine
##    occupée, une image sur vingt perd 15 à 20 ms, prises par un autre programme : le seuil se juge à neuf images sur
##    dix. Pour les images rares, garder le plus petit de trois passages (`--csv`), image par image.
##
## `--grass-cook=off` avec `--old` : la pose sans tri, image par image, contre une version d'avant du fichier : mêmes
## quarts montrés, mêmes places, mêmes listes. Et le temps des deux. La file des tuiles hors de vue se vide selon le temps
## qu'il reste à l'image : pour comparer, donner deux copies au `BUDGET` sans fin, `--new` et `--old`.

const OpenCover := preload("res://world/open_cover.gd")
const OpenGround := preload("res://world/open_ground.gd")
const OpenShade := preload("res://world/open_shade.gd")
const SoilMaps := preload("res://world/soil_maps.gd")
const GrassBeds := preload("res://world/grass_beds.gd")
const GrassCook := preload("res://world/grass_cook.gd")
const DetailLayers := preload("res://landscape/detail_layers.gd")
const Trees := GrassCook.Trees
## Images d'un tri, de l'envoi au retour des comptes.
const FLIGHT := 2
## Le plus que `follow` puisse prendre (us) à neuf images sur dix, à 60 et à 17 images par seconde : ce que prenait
## l'herbe sans tri au plus lourd des mêmes cas, sur la même machine occupée (`--grass-cook=off --old`, 01/01/2027).
## Allongé quand le même petit calcul (`_yard`) prend plus de temps qu'à son meilleur : la machine est prise ailleurs. Un chargement, un
## voyage et une pause, faits d'un coup, n'y sont pas tenus.
const LIMIT := {60: 4500, 17: 12000}
## De même pour les images où une grille en remplace une autre, toutes ensemble (us) : neuf échanges sur dix. Avant, quand
## l'échange posait lui-même les dernières tuiles, c'était 22 400 et 50 400. Aucun ne passe le double.
const SWAP := {60: 9000, 17: 25000}
## Réglage « ultra ».
const DENSITY := 1.0
const REACH := 1.15


## Un terrain ondulé, le même tous les 192 m. `wait` : images entre la demande d'un morceau et son arrivée.
class FakeSource:
	extends RefCounted
	var wait := 20
	var clock := 0
	var asked: Array[Vector4i] = []
	var shapes: Array[PackedFloat32Array] = []
	var blank: Array[PackedByteArray] = []

	func _init() -> void:
		for ring in 2:
			var out := PackedFloat32Array()
			for y in OpenGround.POINTS:
				var v := 6.0 * cos(y * OpenGround.PITCH[ring] * TAU / 96.0)
				for x in OpenGround.POINTS:
					# Le sol moyen n'est pas le fin : une hauteur lue sur l'un ne vaut pas pour l'autre.
					out.append(20.0 + 0.9 * ring + v + 9.0 * sin(x * OpenGround.PITCH[ring] * TAU / 192.0))
			shapes.append(out)
		for size in [16, 8]:
			var bytes := PackedByteArray()
			bytes.resize(OpenGround.POINTS * OpenGround.POINTS * size)
			blank.append(bytes)

	func request(ring: int, x: int, y: int, _rank: int) -> void:
		for one in asked:
			if one.x == ring and one.y == x and one.z == y:
				return
		asked.append(Vector4i(ring, x, y, clock + wait))

	func forget(ring: int, x: int, y: int) -> void:
		asked = asked.filter(func(one: Vector4i) -> bool: return one.x != ring or one.y != x or one.z != y)

	func poll(_most: int) -> Array:
		for n in asked.size():
			if asked[n].w <= clock:
				var one := asked[n]
				asked.remove_at(n)
				return [{"ring": one.x, "cx": one.y, "cy": one.z, "low": 5.0, "high": 35.0}]
		return []

	func heights(ring: int, _x: int, _y: int) -> PackedFloat32Array:
		return shapes[ring]

	func map(_ring: int, _x: int, _y: int, which: int) -> PackedByteArray:
		return blank[which]

	func plants(_x: int, _y: int) -> PackedFloat32Array:
		return PackedFloat32Array()

	func slab(_heights: PackedFloat32Array, _x: int, _y: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(OpenGround.SLAB_POINTS * OpenGround.SLAB_POINTS)
		return out

	func release(_ring: int, _x: int, _y: int) -> void:
		pass

	func leave(_x: int, _y: int) -> void:
		pass


class FakeTrail:
	extends Node

	func bind(_material: ShaderMaterial) -> void:
		pass


## Des bois partout ; seuls leurs carrés de couvert comptent ici.
class FakeWoods:
	extends Node3D

	func lay(_x: int, _y: int, _plants: PackedFloat32Array) -> void:
		pass

	func drop(_x: int, _y: int) -> void:
		pass


## Une rangée de carrés de couvert, `wait` images après l'entrée du joueur dans un carré.
class FakeShade:
	extends "res://world/open_shade.gd"
	var wait := 6
	var _due := 0
	var _aim := NOWHERE

	func follow(at: Vector2, anchor: Vector2i, _woods: Node3D) -> bool:
		eye = at
		var middle := Vector2i((eye / SQUARE).floor()) + anchor * 48
		if middle == _full:
			return true
		if middle != _aim:
			_aim = middle
			_due = wait
		_due -= 1
		if _due > 0:
			return false
		var count := 0
		for y in range(-AROUND, AROUND + 1):
			for x in range(-AROUND, AROUND + 1):
				var key := middle + Vector2i(x, y)
				if _held[_place(key)] != key and count < LOT:
					_held[_place(key)] = key
					count += 1
		if count == 0:
			_full = middle
		return true


class FakeMaps:
	extends "res://world/soil_maps.gd"

	func open(_world_seed: int) -> void:
		var field := FastNoiseLite.new()
		field.frequency = 0.06
		var image := Image.create_empty(CELLS.x, CELLS.y, false, Image.FORMAT_RGBAH)
		for y in 128:
			for x in 128:
				var share := clampf(0.55 + field.get_noise_2d(x, y), 0.0, 1.0)
				var wood := clampf(field.get_noise_2d(x + 500, y) * 2.0, -1.0, 1.0)
				image.set_pixel(x, y, Color(share, 1.0, 0.4, wood))
		_images.resize(MAPS)
		_images[2] = image

	func poll() -> bool:
		return false

	func is_waiting() -> bool:
		return false


## Le tri sans carte graphique : garde ce que chaque case tiendrait, et rend des comptes inventés mais toujours les
## mêmes pour une même tuile.
class FakeCook:
	extends "res://world/grass_cook.gd"
	## Par atlas et par place : [coin, poids des arbres, touffes par classe et par quart, carrés de sol et de couvert lus].
	var atlas := {}
	var clock := 0
	var air: Array[Array] = []
	var proof: Object
	var sent := 0
	## Temps que prend la feinte elle-même (us) : à ôter.
	var own := 0

	func _make(_family: Dictionary, _size: Vector2i) -> void:
		pass

	func _drop(_family: Dictionary) -> void:
		pass

	func _drop_all() -> void:
		pass

	func open(index: int, bed: Dictionary, cells: int, shown: PackedFloat32Array) -> Dictionary:
		atlas[index] = {}
		var family := super(index, bed, cells, shown)
		family.bed = bed
		return family

	func flush() -> void:
		var start := Time.get_ticks_usec()
		clock += 1
		for index: int in _waiting:
			for place: int in _waiting[index]:
				var job: Vector4 = _waiting[index][place]
				var counts := _counts(families[index], job)
				var home: Vector3 = proof.cover.position
				var corner := Vector2(job.x - home.x, job.y - home.z)
				atlas[index][place] = [corner, int(job.w) / 4, counts, proof.maps_under(index, corner, int(job.w) / 4)]
				air.append([clock + FLIGHT, index, families[index], place, families[index].ages[place], counts])
				_flying += 1
				sent += 1
		_waiting.clear()
		own = Time.get_ticks_usec() - start

	func deliver() -> void:
		while not air.is_empty() and air[0][0] <= clock:
			var one: Array = air.pop_front()
			_flying -= 1
			if is_same(families[one[1]], one[2]) and one[2].ages[one[3]] == one[4]:
				counted.emit(one[1], one[3], one[5])

	func _counts(family: Dictionary, job: Vector4) -> PackedInt32Array:
		var out := PackedInt32Array()
		var rank := int(job.w) % 4
		var lists: Array = family.bed.lists[rank]
		var trees := int(job.w) / 4
		for quarter in QUARTERS:
			var part := 1.0
			var most := (lists[quarter].picks as PackedInt32Array).bsearch(int(family.shown[rank]))
			if trees != Trees.RAW:
				# Moins de touffes sous un poids connu que sous un poids inconnu.
				var draw := absi(hash(Vector3i(posmod(roundi(job.x * 4.0), 6144), posmod(roundi(job.y * 4.0), 6144), quarter))) % 100 / 100.0
				part = draw * (1.0 if trees == Trees.ANY else 0.6)
			for k in CLASSES:
				out.append(int(most * part * (k + 1) / CLASSES))
		return out


var ground: Node3D
var cover: Node3D
var cook: FakeCook
var source := FakeSource.new()
var world: Node3D
var walker: Node3D
var eye := Vector3(700.0, 25.0, 700.0)
## Une autre version de `open_cover.gd`, qui suit le même œil : `--old`.
var old: Node3D
var faults := {}
var times := {}
var tolds := {}
## Une ligne par image, pour `--csv` : le plus petit de plusieurs passages écarte ce que la machine a pris.
var _lines := PackedStringArray()
var _title := ""
var _speed := Vector3.ZERO
var _good := true
## Images par seconde de chaque cas tenu à `LIMIT`, et les échanges de grilles qu'il a vus.
var _rates := {}
var _swaps := {}
var _yards := {}
## Par échange, la part de `SWAP` qu'il a prise, lenteur de la machine ôtée ; la plus longue attente d'un échange (s), et
## depuis combien d'images celui en cours se prépare.
var _shares := PackedFloat32Array()
var _longest := 0.0
var _since := 0
var _built := 0
var _best := 1 << 30
## Images où le centre a été regardé.
var _centres := 0
## Quarts comparés d'une version à l'autre.
var _compared := 0


func _initialize() -> void:
	_run.call_deferred()


func _option(title: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % title):
			return argument.substr(title.length() + 3)
	return ""


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	var layers := Texture2DArray.new()
	var blank: Array[Image] = [Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)]
	layers.create_from_images(blank)
	ground = OpenGround.new()
	world.add_child(ground)
	ground.soil_maps = FakeMaps.new()
	ground.shade = FakeShade.new()
	if not ground.build(1, layers, layers):
		print("GRASS-BEDS: FAIL (no ground)")
		quit(1)
		return
	ground.source = source
	ground.woods = FakeWoods.new()
	world.add_child(ground.woods)
	var off := _option("grass-cook") == "off"
	cover = _cover_of(OpenCover if _option("new") == "" else load(_option("new")), layers)
	if not off:
		_sort()
	elif _option("old") != "":
		old = _cover_of(load(_option("old")), layers)
	await _cases()
	_tell(off)


func _cover_of(script: Script, layers: Texture2DArray) -> Node3D:
	var out: Node3D = script.new()
	world.add_child(out)
	out.build(ground, FakeTrail.new(), layers, layers, null)
	out.set_quality(DENSITY, REACH, true)
	out.set_geometry(false, false, 0.0, 17.0)
	return out


## Ce que fait `_start_cook` quand il y a une carte graphique.
func _sort() -> void:
	cover.sort_grass(false)
	for bed: Dictionary in cover._beds:
		for node: Node in bed.nodes:
			node.free()
		bed.nodes = [] as Array[MultiMeshInstance3D]
		bed.side = 0
	cook = FakeCook.new()
	cook.proof = self
	cover._cook = cook
	cover.GRASS = GrassCook.OpenShader.new().build_grass(OpenCover.LAND, OpenCover.PATCH, OpenCover.OURS, true)
	for bed: Dictionary in cover._beds:
		bed.material.shader = cover.GRASS
	cover.sorted = (GrassBeds if _option("beds") == "" else load(_option("beds"))).new(cover, cook, "")
	cover._apply()


func _cases() -> void:
	ground.budget = 10000
	await _walk("arrivee", 90, Vector3.ZERO)
	ground.budget = ground.BUDGET
	if _option("only") == "relay":
		await _relays()
		return
	if _option("only") == "refused":
		_refuse()
		return
	await _walk("marche 6 m/s", 900, Vector3(5.0, 0.0, 3.3))
	await _walk("course 25 m/s", 900, Vector3(-19.0, 0.0, 16.0))
	await _walk("tout droit 40 m/s", 700, Vector3(40.0, 0.0, 0.0))
	source.wait = 700
	await _walk("sol en retard, 40 m/s", 900, Vector3(0.0, 0.0, 40.0))
	source.wait = 20
	await _walk("il rattrape", 400, Vector3(12.0, 0.0, 0.0))
	ground.shade.wait = 200
	await _walk("arbres en retard, 25 m/s", 700, Vector3(25.0, 0.0, 0.0))
	ground.shade.wait = 6
	await _walk("repos", 200, Vector3.ZERO)
	for step: float in [1.05, 1.1, 1.2, 1.4, 1.9, 1.0]:
		_grow(step)
		await _walk("corps x%.2f, 12 m/s" % step, 420, Vector3(9.0, 0.0, -8.0))
		_must_swap()
	# Le corps grandit sans cesse.
	for n in 24:
		_grow(1.0 + 0.02 * n)
		await _walk("corps qui grandit peu a peu", 12, Vector3(9.0, 0.0, -8.0))
	await _walk("fini de grandir", 300, Vector3(9.0, 0.0, -8.0))
	_must_swap(false)
	# Une famille s'allume et s'éteint pendant que les autres se construisent.
	_grow(1.0)
	await _walk("une famille s'allume", 6, Vector3(9.0, 0.0, -8.0))
	for lit: bool in [false, true, false, true]:
		for one: Node3D in _both():
			one.set_quality(DENSITY, REACH, lit)
		await _walk("une famille s'allume", 9, Vector3(9.0, 0.0, -8.0))
	await _walk("une famille s'allume", 380, Vector3(9.0, 0.0, -8.0))
	_must_swap()
	await _relays()
	await _walk("course 25 m/s, 17 images/s", 260, Vector3(-19.0, 0.0, 16.0), 17)
	_grow(1.8)
	await _walk("corps x1.80, 25 m/s, 17 images/s", 260, Vector3(-19.0, 0.0, 16.0), 17)
	_must_swap()
	_grow(1.0)
	await _walk("corps x1.00, 40 m/s, 17 images/s", 260, Vector3(40.0, 0.0, 0.0), 17)
	_must_swap()
	for density: float in [0.6, 1.0]:
		for one: Node3D in _both():
			one.set_quality(density, REACH, true)
		await _walk("densite %.1f en marche" % density, 300, Vector3(9.0, 0.0, 8.0))
	for one: Node3D in _both():
		one.set_quality(0.7, 0.8, false)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	await _walk("reglage en pause", 1, Vector3.ZERO)
	world.process_mode = Node.PROCESS_MODE_INHERIT
	await _walk("apres la pause", 120, Vector3(6.0, 0.0, 0.0))
	source.wait = 60
	eye += Vector3(5000.0, 0.0, 3000.0)
	await _walk("voyage, sol a venir", 700, Vector3.ZERO)
	if cover.sorted != null:
		var waits: Dictionary = cover.sorted.waits()
		# Des milliers de nœuds cachés à rendre, sans hâte.
		waits.erase("trash")
		if waits.values().max() > 0:
			_fault("quelque chose attend encore, %s" % waits)
		# Là-bas, presque rien ne pousse : retour dans l'herbe.
		eye -= Vector3(5000.0, 0.0, 3000.0)
		# Le sol ne se colle qu'au temps libre de l'image : sur une machine chargée, il n'était pas encore là, rien ne
		# poussait, et `_refuse` prenait ce vide pour une faute.
		await _walk("retour", source.wait + 60, Vector3.ZERO)
		for n in 30:
			if ground.is_whole():
				break
			await _walk("retour", 30, Vector3.ZERO)
		if ground.is_whole():
			await _walk("retour", 60, Vector3.ZERO)
			_refuse()
		else:
			_fault("le sol n'est pas revenu en mille images")


## La carte refuse un atlas.
func _refuse() -> void:
	_title = "atlas refuse"
	var before := _drawn()
	cook.broken = true
	Engine.print_error_messages = _option("only") == "refused"
	cover.follow(eye)
	Engine.print_error_messages = true
	var after := _drawn()
	if cover.sorted != null or cover._cook != null or not cook.families.is_empty() or after < before * 0.8 or before == 0:
		_fault("l'herbe d'avant ne revient pas, %d quarts, %d avant" % [after, before])


func _drawn() -> int:
	var out := 0
	for bed: Dictionary in cover._beds:
		for node: Node3D in bed.nodes:
			out += int(node.visible)
	return out


## Une famille s'éteint pendant que la suivante la remplace au centre, puis l'inverse : `near` et `mid`, puis `mid` et
## `far`, aux tailles où le jeu le fait.
func _relays() -> void:
	var layers := DetailLayers.new()
	for scale: float in [0.70, 0.78, 0.70, 0.90, 0.98, 0.90, 0.47]:
		layers.set_scale(scale)
		for one: Node3D in _both():
			one.set_scale_factor(layers)
		var title := "taille %.2f, relais" % scale
		await _walk(title, 360, Vector3(5.0, 0.0, 3.3))
		_must_swap(false)


func _both() -> Array:
	return [cover] if old == null else [cover, old]


func _grow(stretch: float) -> void:
	for one: Node3D in _both():
		for bed: Dictionary in one._beds:
			bed.stretch = stretch
		one._apply()


## Le réglage du cas en cours a pris sa place, et rien ne se construit plus.
func _must_swap(once := true) -> void:
	if cover.sorted == null:
		return
	if cover.sorted._pending:
		_fault("la grille neuve n'est jamais venue")
	if once and _swaps.get(_title, 0) == 0:
		_fault("aucun echange")


## Marche `frames` images à `speed`, à `rate` images par seconde.
func _walk(title: String, frames: int, speed: Vector3, rate := 60) -> void:
	_title = title
	if cover.sorted != null:
		cover.sorted.tempo = 1000000 / rate
	if frames > 1 and speed != Vector3.ZERO:
		_rates[title] = rate
	for n in frames:
		source.clock += 1
		eye += speed / rate
		var at := Vector2(eye.x, eye.z)
		var by := Vector2i((at / OpenGround.STEP + Vector2.ONE * 0.5).floor())
		if by != Vector2i.ZERO and absf(at.x) + absf(at.y) > 1000.0:
			eye -= Vector3(by.x, 0.0, by.y) * OpenGround.STEP
			at = Vector2(eye.x, eye.z)
			ground.recentre(by)
		ground.follow(at, Vector2(speed.x, speed.z), 1.0 / rate)
		if cook != null:
			cook.deliver()
		cover.follow(eye)
		if not _yards.has(title):
			_yards[title] = PackedInt32Array()
		_yards[title].append(_yard())
		_best = mini(_best, _yards[title][-1])
		var spent: int = cover.spent - (cook.own if cook != null else 0)
		_log(title, spent)
		if cook != null and cover.sorted.done.has(&"commit"):
			_swaps[title] = _swaps.get(title, 0) + 1
			if frames > 1:
				_longest = maxf(_longest, float(_since) / rate)
				_shares.append(spent / (SWAP[rate] * maxf(float(_yards[title][-1]) / _best, 1.0)))
		if cook != null and (cover.sorted.done.has(&"commit") or spent > 1500 and tolds.get(title, 0) < 6):
			tolds[title] = tolds.get(title, 0) + 1
			print("     image %d : %d us, tuiles, presse, partage, envoi %s, %s, construction %d images, posee depuis %d" % [n, spent, cover.sorted.parts, cover.sorted.done, _since, _built])
		if cook != null:
			if cover.sorted.done.has(&"forced"):
				_fault("echange force, la grille neuve n'etait pas a jour")
			_since = _since + 1 if cover.sorted._pending else 0
			_built = _built + 1 if cover.sorted._is_built() else 0
		if old != null:
			var start := Time.get_ticks_usec()
			old.follow(eye)
			_log(title + ", avant", Time.get_ticks_usec() - start)
			_compare()
		elif cook != null and (n % 7 == 0 or n < 40 or spent > 2500):
			_check()
		await process_frame
	print("  .. %s, %d ms" % [title, Time.get_ticks_msec()])


## Un calcul toujours pareil : ce que vaut la machine à cette image (us).
func _yard() -> int:
	var start := Time.get_ticks_usec()
	var sum := Vector2.ZERO
	for n in 1500:
		sum = (sum + Vector2(n, -n)).max(Vector2.ONE * -0.5)
	return Time.get_ticks_usec() - start


func _log(title: String, spent: int) -> void:
	_lines.append("%s;%d" % [title, spent])
	if not times.has(title):
		times[title] = PackedInt32Array()
	times[title].append(spent)


func _fault(what: String) -> void:
	_good = false
	var key := "%s : %s" % [_title, what]
	faults[key] = faults.get(key, 0) + 1


## Ce que la carte graphique lirait sous une tuile : morceaux de sol et carrés de couvert, à cette image.
func maps_under(index: int, corner: Vector2, trees: int) -> Array:
	var size: float = cover._beds[index % cover._beds.size()].size
	var out := []
	var table: PackedInt32Array = cover._beds[0].material.get_shader_parameter("open_fine_at")
	var wide: PackedInt32Array = cover._beds[0].material.get_shader_parameter("open_wide_at")
	var at: Vector4 = cover._beds[0].material.get_shader_parameter("open_corner")
	var home := Vector2(cover.position.x, cover.position.z)
	for spot: Vector2 in [Vector2(0.01, 0.01), Vector2(0.99, 0.01), Vector2(0.01, 0.99), Vector2(0.99, 0.99)]:
		var here := corner + spot * size + home
		var cell := Vector2i(((here - Vector2(at.x, at.y)) / 192.0).floor())
		if Rect2i(0, 0, 5, 5).has_point(cell) and table[cell.y * 5 + cell.x] >= 0:
			out.append("fin")
			continue
		cell = Vector2i(((here - Vector2(at.z, at.w)) / 768.0).floor())
		out.append("moyen" if Rect2i(0, 0, 3, 3).has_point(cell) and wide[cell.y * 3 + cell.x] >= 0 else "rien")
	if trees == Trees.NONE:
		return out
	for key in _squares(corner, size):
		out.append(ground.shade._held[OpenShade._place(key)] == key)
	return out


## Les carrés de couvert lus sous une tuile, là où il pèse.
func _squares(corner: Vector2, size: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var middle := Vector2(eye.x - cover.position.x, eye.z - cover.position.z)
	var low := Vector2i((corner / OpenShade.SQUARE).floor())
	var high := Vector2i(((corner + Vector2.ONE * (size - 0.01)) / OpenShade.SQUARE).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var from := (Vector2(x, y) * OpenShade.SQUARE).max(corner)
			var to := (Vector2(x + 1, y + 1) * OpenShade.SQUARE).min(corner + Vector2.ONE * size)
			if middle.distance_to(middle.clamp(from, to)) < GrassBeds.BELT.y:
				out.append(Vector2i(x, y))
	return out


## Autour de l'œil, les familles qui vont jusqu'au centre y dessinent quelque chose, sauf là où rien ne pousse.
func _check_centre(flat: Vector2) -> void:
	var drawn := 0
	var tiles := 0
	for grid: RefCounted in cover.sorted.grids:
		# Ses listes vont alors se vider une à une, sans que la voisine soit déjà là.
		if grid != null and Array(grid.shown).max() <= 0.0:
			_fault("videe avant l'echange, %s" % grid.bed.name)
		if grid == null or grid.reeds or (grid.material.get_shader_parameter("reach") as Vector4).x > 0.0:
			continue
		# `shade` et `carpet` ne sont pas l'herbe que l'œil voit au centre.
		if not grid.bed.name in ["micro", "near", "mid", "far"]:
			continue
		var at := Vector2i((flat / grid.size).floor())
		for n in 9:
			var place: int = grid.place_of(at + Vector2i(n % 3 - 1, n / 3 - 1))
			if grid.ranks[place] == GrassBeds.BARE:
				continue
			tiles += 1
			for quarter in 4:
				var node: MultiMeshInstance3D = grid.nodes[place * 4 + quarter]
				drawn += node.multimesh.instance_count if node.visible else 0
	if tiles > 0 and drawn == 0:
		_fault("centre vide")
	_centres += int(tiles > 0)


func _check() -> void:
	var flat := Vector2(eye.x - cover.position.x, eye.z - cover.position.z)
	_check_centre(flat)
	var reach_of := []
	for index: int in cover._beds.size():
		var bed: Dictionary = cover._beds[index]
		var grid: RefCounted = cover.sorted.grids[index]
		if grid == null:
			if bed.live > 0.0 and (cover._shadows or bed.shade != cover.Shade.ONLY) and not cover.sorted._pending:
				_fault("famille absente")
			continue
		var rise: RefCounted = cover.sorted._rises[index]
		if not grid.holder.visible or (rise != null and rise.holder.visible):
			_fault("deux grilles, ou aucune")
		var reach: Vector4 = grid.material.get_shader_parameter("reach")
		reach_of.append(reach.w / bed.fade.w if bed.name != "shade" else reach_of[0])
		var shift: Vector2i = grid.material.get_shader_parameter("cook_shift")
		var size: float = grid.size
		var part := size / 2.0
		# Le plus loin qu'un brin se dessine.
		var far := reach.w / 0.88
		var near := reach.x * 0.89
		# La grille s'arrête là, avec ou sans tri : quelques brins isolés, au-delà, n'ont jamais été dessinés.
		# Celle du dernier échange : une portée qui grandit n'est pas encore montrée.
		var half := ceili(bed.span / size)
		var at := Vector2i((flat / size).floor())
		var seen := {}
		for y in range(at.y - half, at.y + half + 1):
			for x in range(at.x - half, at.x + half + 1):
				var tile := Vector2i(x, y)
				var corner := Vector2(tile) * size
				if flat.distance_to(flat.clamp(corner, corner + Vector2.ONE * size)) >= far:
					continue
				var place: int = grid.place_of(tile)
				if seen.has(place):
					_fault("grille trop petite, %s" % bed.name)
				seen[place] = true
				if grid.tiles[place] != tile:
					_fault("tuile absente, %s" % bed.name)
					continue
				var local := Vector2i(((corner + Vector2(cover.position.x, cover.position.z)) / size).round()) + shift
				if posmod(local.x, grid.side) + posmod(local.y, grid.side) * grid.side != place:
					_fault("adresse fausse, %s" % bed.name)
				if grid.ranks[place] == GrassBeds.BARE:
					var span: Vector2 = cover._span(corner, size)
					var most: float = cover._reeds_most(corner, size) if grid.reeds else cover._share_most(corner, size)
					if span.x <= span.y and span.y > 0.1 and most > 0.004 and not _is_waiting(grid, place):
						_fault("tuile nue a tort, %s" % bed.name)
					continue
				_check_list(bed, grid, place, corner, flat)
				var list: Array = cook.atlas[grid.slot].get(place, [])
				if list.is_empty():
					continue
				for quarter in 4:
					var low := corner + Vector2(quarter % 2, quarter / 2) * part
					var high := low + Vector2.ONE * part
					var away := flat.distance_to(flat.clamp(low, high))
					var most := (low - flat).abs().max((high - flat).abs()).length()
					if away >= far or most <= near:
						continue
					# La plus proche touffe du quart : son tirage de portée laisse vivre les classes jusqu'à `draw`.
					var draw := clampf((reach.w / maxf(away, 0.01) - 0.88) / 0.24, 0.0, 1.0)
					var need: int = list[2][quarter * 8 + clampi(ceili(draw * 8.0), 1, 8) - 1]
					var node: MultiMeshInstance3D = grid.nodes[place * 4 + quarter]
					var shown: int = node.multimesh.instance_count if node.visible else 0
					if shown < need:
						_fault("touffes manquantes, %s" % bed.name)
	for share: float in reach_of:
		if absf(share - reach_of[0]) > 0.001:
			_fault("portees differentes")


## Une tuile dont le sol vient d'arriver a droit à quelques images.
func _is_waiting(grid: RefCounted, place: int) -> bool:
	if cover.sorted._early.has(Vector2i(grid.slot, place)):
		return true
	for packed: int in cover.sorted._found:
		if GrassBeds._unpack(packed) == Vector2i(grid.slot, place):
			return true
	return false


func _check_list(bed: Dictionary, grid: RefCounted, place: int, corner: Vector2, flat: Vector2) -> void:
	var list: Array = cook.atlas[grid.slot].get(place, [])
	if list.is_empty() or not (list[0] as Vector2).is_equal_approx(corner):
		_fault("liste d'une autre tuile, %s" % bed.name)
		return
	var trees: int = list[1]
	if trees == Trees.RAW:
		var middle := Vector2i((flat / OpenShade.SQUARE).floor())
		if cover.sorted.is_settled() and ground.is_whole() and ground.shade._full == middle and not _just_told():
			_fault("liste entiere oubliee, %s" % bed.name)
		return
	var size: float = grid.size
	if not grid.reeds:
		if trees == Trees.NONE and flat.distance_to(flat.clamp(corner, corner + Vector2.ONE * size)) < GrassBeds.BELT.y:
			_fault("arbres oublies, %s" % bed.name)
		var most := (corner - flat).abs().max((corner + Vector2.ONE * size - flat).abs()).length()
		if trees == Trees.WHOLE and most > GrassBeds.BELT.x:
			_fault("arbres de trop, %s" % bed.name)
	if list[3].has("rien") or list[3].has(false):
		_fault("liste dressee sur une carte vide, %s" % bed.name)
	if list[3].slice(0, 4) != maps_under(grid.index, corner, Trees.NONE):
		_fault("sol change sous la liste, %s" % bed.name)


## La table du sol n'est dite qu'une image après la pose.
func _just_told() -> bool:
	return ground._corners_stale or ground._moved_now


## Sans tri : la version d'avant et celle d'aujourd'hui montrent-elles la même chose ?
func _compare() -> void:
	if cover.position != old.position:
		_fault("autre origine")
	for index: int in cover._beds.size():
		var a: Dictionary = cover._beds[index]
		var b: Dictionary = old._beds[index]
		if a.nodes.size() != b.nodes.size() or a.side != b.side:
			_fault("autre grille, %s" % a.name)
			continue
		if a.material.get_shader_parameter("reach") != b.material.get_shader_parameter("reach"):
			_fault("autre portee, %s" % a.name)
		for n: int in a.nodes.size():
			_compared += 1
			var one: MultiMeshInstance3D = a.nodes[n]
			var two: MultiMeshInstance3D = b.nodes[n]
			if one.visible != two.visible:
				_fault("quart montre d'un seul cote, %s" % a.name)
			elif one.visible and (
				one.position != two.position or one.custom_aabb != two.custom_aabb
				or one.multimesh.visible_instance_count != two.multimesh.visible_instance_count
				or one.multimesh.instance_count != two.multimesh.instance_count
				or one.cast_shadow != two.cast_shadow
			):
				_fault("quart different, %s" % a.name)


func _tell(off: bool) -> void:
	print("  %-38s %7s %8s %8s %8s %8s   (us, sans l'envoi)" % ["follow", "images", "mediane", "90 %", "99 %", "pire"])
	for title: String in times:
		var all: PackedInt32Array = times[title]
		all.sort()
		var last := all.size() - 1
		print("  %-38s %7d %8d %8d %8d %8d" % [title, all.size(), all[last / 2], all[last * 9 / 10], all[last * 99 / 100], all[last]])
		if not off and _rates.has(title):
			var yards: PackedInt32Array = _yards[title]
			yards.sort()
			var most := int(LIMIT[_rates[title]] * yards[yards.size() * 9 / 10] / maxf(_best, 1.0))
			if all[last * 9 / 10] > most:
				_good = false
				print("  FAUTE %s : trop long, %d us au plus" % [title, most])
	if _option("csv") != "":
		FileAccess.open(_option("csv"), FileAccess.WRITE).store_string("\n".join(_lines))
	if not _shares.is_empty():
		_shares.sort()
		var worst := _shares[(_shares.size() - 1) * 9 / 10]
		print("  %d echanges, %d %% du temps admis a neuf sur dix, %d %% au pire" % [_shares.size(), worst * 100.0, _shares[-1] * 100.0])
		print("  attente la plus longue avant un echange : %.1f s" % _longest)
		if worst > 1.0 or _shares[-1] > 2.0:
			_good = false
			print("  FAUTE echanges trop longs")
	if not off:
		print("  centre regarde %d fois" % _centres)
	if _compared > 0:
		print("  %d quarts compares" % _compared)
	for what: String in faults:
		print("  FAUTE %s : %d" % [what, faults[what]])
	# Le même calcul (`_yard`), à neuf images sur dix, contre son meilleur temps : les seuils en sont allongés d'autant.
	var all_yards := PackedInt32Array()
	for title: String in _yards:
		all_yards.append_array(_yards[title])
	all_yards.sort()
	var slow := all_yards[(all_yards.size() - 1) * 9 / 10] / maxf(_best, 1.0)
	print("GRASS-BEDS: %s (%s, machine %.2f fois plus lente qu'au mieux)" % ["PASS" if _good else "FAIL", "sans tri" if off else "%d tuiles triees" % cook.sent, slow])
	quit(0 if _good else 1)
