extends RefCounted
## Le calcul des voûtes qui avancent, sur la carte graphique (spec 036) : trois paires de textures, la lumière
## et la distance des nuages. En jeu, une petite part par image, sur l'appareil qui dessine : rien n'attend et
## rien n'est relu. Au chargement, des voûtes entières, sur un appareil à part, par envois courts.
##
## Un envoi porte le début de ses groupes et la suite de ceux des envois d'avant (`Plan.PARTS`), côte à côte : la carte
## y passe le temps de son paquet de points le plus lent, qui n'a plus qu'une part de rayon à faire.
##
## Dans un envoi, rien n'attend rien : deux morceaux n'y écrivent jamais la même case. Seules les parts avant la dernière
## gardent leurs rayons (`keep`, dans `open_clouds_glsl.gd`), et elles tiennent dans le tampon.

const CloudGlsl := preload("open_clouds_glsl.gd")
const Plan := preload("open_clouds_plan.gd")
const SIDE := Plan.ROW * 8
const SLOTS := 3
## Au chargement : groupes par envoi (une demi-bande) ; temps (ms) et envois avant de rendre la main au rideau. Fenêtre
## réduite, rien ne part : on attend qu'elle se rouvre, tant de secondes au plus, puis la voûte fixe reste.
const LOAD_RUN := Plan.ROW / 2
const LOAD_SLICE := 40
const LOAD_MOST := 24
const LOAD_WAIT := 30
## Un envoi plus long que cela sur la carte (ms) arrête tout, au chargement comme en jeu : la voûte fixe revient.
const STOP := 20.0
const PUSH_SIZE := 48
## Rayons arrêtés : 256 groupes (`RING`) de 64 points, 32 octets chacun.
const HELD_SIZE := 256 * 64 * 32
## `leg` : le rayon reprend, il va jusqu'au bout.
const RESUMES := 1
const ENDS := 2

## Lumière et transmission, puis distance (km), une par place.
var domes: Array[Texture2DRD] = []
var reaches: Array[Texture2DRD] = []
## La durée de l'envoi qui a tout arrêté (ms), 0 sinon.
var halted := 0.0
## Envois faits en jeu, et combien d'objets comme celui-ci ont été créés : pour la preuve et l'essai.
var sent := 0
static var made := 0

var _rd: RenderingDevice
var _spirv: RDShaderSPIRV
var _shader: RID
var _pipeline: RID
var _maps: Array[RID] = []
## Deux par place : les deux tampons de rayons arrêtés y échangent leurs rôles.
var _sets: Array[RID] = []
var _held: Array[RID] = []
## Morceaux commencés et pas finis : [travail, premier groupe, combien, part à faire]. Puis les envois comptés.
var _line: Array[Array] = []
var _turn := 0
## Le plus long envoi du chargement, vu du processeur (ms).
var _slowest := 0.0
## Le dernier relevé de la carte déjà lu.
var _read_frame := -1
## Au chargement : l'appareil à part et ce qu'il porte, à rendre même si le jeu se ferme en cours de route.
var _load_rd: RenderingDevice
var _load_rids: Array[RID] = []


func _init() -> void:
	made += 1
	for i in SLOTS:
		domes.append(Texture2DRD.new())
		reaches.append(Texture2DRD.new())
	RenderingServer.call_on_render_thread(_create)


## Faux sans affichage ou si le calcul ne se compile pas : le ciel garde alors sa voûte fixe.
func is_ready() -> bool:
	return _sets.size() == SLOTS * 2


## `job` : place (`slot`), œil dans le champ en km (`place`), direction qui éclaire (`way`), direction dont
## vient la couleur (`tone`). Commence `count` groupes à partir du groupe `from` et avance les précédents d'une part.
## À appeler à chaque image, même sans groupe neuf.
func run(job: Dictionary, from: int, count: int) -> void:
	if not is_ready():
		return
	var send := book(job, from, count)
	if send.is_empty():
		return
	RenderingServer.call_on_render_thread(_run.bind(send, _turn, from, count))
	_turn += 1
	sent += 1


## Vrai si un envoi récent a dépassé `STOP` sur la carte ; `halted` dit sa durée.
func halts() -> bool:
	for one in costs():
		if one.z > STOP:
			halted = one.z
	return halted > 0.0


## Les envois d'une image, rendus par la carte deux ou trois images plus tard : premier groupe, combien, durée (ms).
## Lire n'attend rien. Vide tant que rien de neuf n'est arrivé.
func costs() -> Array[Vector3]:
	var told: Array[Vector3] = []
	if _rd == null or _rd.get_captured_timestamps_frame() == _read_frame:
		return told
	_read_frame = _rd.get_captured_timestamps_frame()
	for i in _rd.get_captured_timestamps_count() - 1:
		var title := _rd.get_captured_timestamp_name(i)
		if title.begins_with("open clouds ") and _rd.get_captured_timestamp_name(i + 1) == "open clouds end":
			var took := _rd.get_captured_timestamp_gpu_time(i + 1) - _rd.get_captured_timestamp_gpu_time(i)
			told.append(Vector3(int(title.get_slice(" ", 3)), int(title.get_slice(" ", 2)), took / 1_000_000.0))
	return told


## Le carnet, sans la carte : inscrit les groupes neufs, rend l'envoi à faire et prépare la part suivante.
func book(job: Dictionary, from: int, count: int) -> Array[Array]:
	if count > 0:
		# Une voûte neuve quand la précédente n'a pas tout commencé : celle-là est abandonnée.
		if from == 0 and not _line.is_empty() and _line[-1][1] + _line[-1][2] < Plan.GROUPS:
			_line.clear()
		_line.append([job, from, count, 0])
	var send := _line
	_line = _later(send)
	return send


## Au chargement seulement : ces voûtes en entier. Rend la main au rideau entre deux tranches ; vrai si elles
## sont prêtes. Au moindre manque, faux : la voûte fixe reste.
func whole(jobs: Array[Dictionary]) -> bool:
	if not is_ready():
		return false
	halted = 0.0
	_line.clear()
	var began := Time.get_ticks_msec()
	# Un appareil neuf : `landscape/gpu_bake.gd` a rendu le sien.
	_load_rd = RenderingServer.create_local_rendering_device()
	var bad := "no local device" if _load_rd == null else await _load(jobs)
	_drop_load()
	_line.clear()
	if not bad.is_empty():
		print("CLOUDS: %s, the fixed dome stays" % bad)
		return false
	print("CLOUDS: %d domes in %d ms, longest send %.1f ms" % [jobs.size(), Time.get_ticks_msec() - began, _slowest])
	return true


## Le travail de `whole` ; rend ce qui a manqué, vide si tout est là.
func _load(jobs: Array[Dictionary]) -> String:
	var rd := _load_rd
	var shader := _keep(rd.shader_create_from_spirv(_spirv))
	if not shader.is_valid():
		return "shader refused"
	var pipeline := _keep(rd.compute_pipeline_create(shader))
	var usage := RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var maps: Array[RID] = [_keep(_map(rd, true, usage)), _keep(_map(rd, false, usage))]
	var held := _hold(rd)
	for one in held:
		_keep(one)
	if not _all_valid(_load_rids):
		return "pipeline, texture or buffer refused"
	var sets: Array[RID] = []
	for turn in 2:
		sets.append(_keep(_uniforms(rd, shader, maps, held, turn)))
	if not _all_valid(sets):
		return "uniform set refused"
	var turn := 0
	var sends := LOAD_MOST
	var slice := 0
	_slowest = 0.0
	for job: Dictionary in jobs:
		for from in range(0, Plan.GROUPS + (Plan.PARTS - 1) * LOAD_RUN, LOAD_RUN):
			if sends >= LOAD_MOST or Time.get_ticks_msec() - slice > LOAD_SLICE:
				if not await _drawn_again():
					return "window hidden for %d s" % LOAD_WAIT
				sends = 0
				slice = Time.get_ticks_msec()
			# Le même carnet qu'en jeu.
			var send := book(job, from, LOAD_RUN if from < Plan.GROUPS else 0)
			var asked := Time.get_ticks_usec()
			rd.capture_timestamp("load")
			_wipe(rd, held, turn, send)
			_dispatch(rd, pipeline, sets[turn % 2], send)
			rd.capture_timestamp("load end")
			rd.submit()
			rd.sync()
			turn += 1
			sends += 1
			var took := (Time.get_ticks_usec() - asked) / 1000.0
			_slowest = maxf(_slowest, took)
			if took > STOP:
				# Vu d'ici, un processeur occupé compte aussi : la carte tranche, si elle a rendu ses repères.
				var card := _card_ms(rd)
				if card < 0.0 or card > STOP:
					halted = card if card > 0.0 else took
					return "stopped, a send took %.1f ms on the card" % halted
		var light := rd.texture_get_data(maps[0], 0)
		var reach := rd.texture_get_data(maps[1], 0)
		if light.size() != SIDE * SIDE * 8 or reach.size() != SIDE * SIDE * 2:
			return "dome not read back"
		RenderingServer.call_on_render_thread(_fill.bind(int(job.slot), light, reach))
	return ""


## Laisse passer une image. Fenêtre réduite : attend qu'elle se rouvre ; faux au bout de `LOAD_WAIT` secondes.
func _drawn_again() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var until := Time.get_ticks_msec() + LOAD_WAIT * 1000
	await tree.process_frame
	while not DisplayServer.window_can_draw():
		if Time.get_ticks_msec() > until:
			return false
		await tree.process_frame
	return true


func _keep(rid: RID) -> RID:
	_load_rids.append(rid)
	return rid


static func _all_valid(rids: Array[RID]) -> bool:
	return rids.all(func(rid: RID) -> bool: return rid.is_valid())


func _drop_load() -> void:
	_free_load(_load_rd, _load_rids)
	_load_rids.clear()
	_load_rd = null


static func _free_load(rd: RenderingDevice, rids: Array[RID]) -> void:
	if rd == null:
		return
	rids.reverse()
	for rid in rids:
		if rid.is_valid():
			rd.free_rid(rid)
	rd.free()


## Durée du dernier envoi d'un appareil à part, sur la carte (ms) ; négative si elle n'a rien rendu.
func _card_ms(rd: RenderingDevice) -> float:
	var last := rd.get_captured_timestamps_count() - 1
	if last < 1:
		return -1.0
	return (rd.get_captured_timestamp_gpu_time(last) - rd.get_captured_timestamp_gpu_time(0)) / 1_000_000.0


## Les deux cartes d'une place, relues : pour l'essai seulement, la carte graphique attend.
func read(slot: int) -> Array[PackedByteArray]:
	return [_rd.texture_get_data(_maps[slot * 2], 0), _rd.texture_get_data(_maps[slot * 2 + 1], 0)]


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return # sans affichage
	var text := RDShaderSource.new()
	text.source_compute = CloudGlsl.source(true)
	_spirv = _rd.shader_compile_spirv_from_source(text)
	if _spirv == null or not _spirv.compile_error_compute.is_empty():
		push_error("open clouds: " + ("no compiler" if _spirv == null else _spirv.compile_error_compute))
		_spirv = null
		return
	_shader = _rd.shader_create_from_spirv(_spirv)
	_pipeline = _rd.compute_pipeline_create(_shader) if _shader.is_valid() else RID()
	if not _pipeline.is_valid():
		push_error("open clouds: shader or pipeline refused")
		return
	var usage := (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	_held = _hold(_rd)
	for slot in SLOTS:
		var pair: Array[RID] = [_map(_rd, true, usage), _map(_rd, false, usage)]
		_maps.append_array(pair)
		if not _all_valid(_held + pair):
			break
		for turn in 2:
			_sets.append(_uniforms(_rd, _shader, pair, _held, turn))
		domes[slot].texture_rd_rid = pair[0]
		reaches[slot].texture_rd_rid = pair[1]
	if _sets.size() != SLOTS * 2 or not _all_valid(_sets):
		push_error("open clouds: textures, buffers or uniform sets refused")
		for one in _sets:
			if one.is_valid():
				_rd.free_rid(one)
		_sets.clear() # `is_ready` reste faux : la voûte fixe


## Les deux tampons de rayons arrêtés, à zéro : zéro, c'est « rien à reprendre ».
func _hold(rd: RenderingDevice) -> Array[RID]:
	var blank := PackedByteArray()
	blank.resize(HELD_SIZE)
	blank.fill(0)
	return [rd.storage_buffer_create(HELD_SIZE, blank), rd.storage_buffer_create(HELD_SIZE, blank)]


## Avant chaque envoi : à zéro le tampon qu'il va écrire, dont tout a déjà servi ; et celui qu'il lirait, s'il n'y a rien
## à reprendre (départ, voûte abandonnée). Après deux envois, plus une case d'un autre lieu.
func _wipe(rd: RenderingDevice, held: Array[RID], turn: int, line: Array[Array]) -> void:
	rd.buffer_clear(held[(turn + 1) % 2], 0, HELD_SIZE)
	for bit: Array in line:
		if bit[3] > 0:
			return
	rd.buffer_clear(held[turn % 2], 0, HELD_SIZE)


## Ce qui reste à faire après un envoi, une part plus loin.
static func _later(line: Array[Array]) -> Array[Array]:
	var left: Array[Array] = []
	for bit: Array in line:
		if bit[3] < Plan.PARTS - 1:
			left.append([bit[0], bit[1], bit[2], bit[3] + 1])
	return left


func _run(line: Array[Array], turn: int, from: int, count: int) -> void:
	_rd.capture_timestamp("open clouds %d %d" % [count, from])
	_wipe(_rd, _held, turn, line)
	_dispatch(_rd, _pipeline, RID(), line, turn)
	_rd.capture_timestamp("open clouds end")


func _fill(slot: int, light: PackedByteArray, reach: PackedByteArray) -> void:
	_rd.texture_update(_maps[slot * 2], 0, light)
	_rd.texture_update(_maps[slot * 2 + 1], 0, reach)


func _map(rd: RenderingDevice, light: bool, usage: int) -> RID:
	var info := RDTextureFormat.new()
	info.width = SIDE
	info.height = SIDE
	info.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT if light else RenderingDevice.DATA_FORMAT_R16_SFLOAT
	info.usage_bits = usage
	return rd.texture_create(info, RDTextureView.new())


## `turn` : le tampon lu, l'autre est écrit. Le moteur voit chacun passer d'écrit à lu d'un envoi au suivant, et pose la
## barrière (`rendering_device_graph.cpp`, `_add_command_to_graph` : `different_usage`).
func _uniforms(rd: RenderingDevice, shader: RID, maps: Array[RID], held: Array[RID], turn: int) -> RID:
	var uniforms: Array[RDUniform] = []
	for index in 2:
		var entry := RDUniform.new()
		entry.binding = index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		entry.add_id(maps[index])
		uniforms.append(entry)
	for index in 2:
		var entry := RDUniform.new()
		entry.binding = 2 + index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		entry.add_id(held[(turn + index) % 2])
		uniforms.append(entry)
	return rd.uniform_set_create(uniforms, shader, 0)


## Des morceaux côte à côte, sans attente de l'un à l'autre. Chacun : des groupes de suite, coupés aux bouts de ligne.
## `uniforms` : le jeu de textures à prendre pour tous ; vide, celui de la place de chacun, au tour `turn`.
func _dispatch(rd: RenderingDevice, pipeline: RID, uniforms: RID, line: Array[Array], turn := 0) -> void:
	var push := PackedByteArray()
	push.resize(PUSH_SIZE)
	push.encode_s32(12, SIDE)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipeline)
	for bit: Array in line:
		var job: Dictionary = bit[0]
		var from: int = bit[1]
		var count: int = bit[2]
		var part: int = bit[3]
		var set_here := uniforms if uniforms.is_valid() else _sets[int(job.slot) * 2 + turn % 2]
		rd.compute_list_bind_uniform_set(list, set_here, 0)
		var place: Vector2 = job.place
		var way: Vector3 = job.way
		var tone: Vector3 = job.tone
		push.encode_float(0, way.x)
		push.encode_float(4, way.y)
		push.encode_float(8, way.z)
		push.encode_float(24, place.x)
		push.encode_float(28, place.y)
		push.encode_float(32, tone.x)
		push.encode_float(36, tone.y)
		push.encode_float(40, tone.z)
		push.encode_s32(44, (RESUMES if part > 0 else 0) | (ENDS if part == Plan.PARTS - 1 else 0))
		while count > 0:
			var column := from % Plan.ROW
			var width := mini(count, Plan.ROW - column)
			push.encode_s32(16, column * 8)
			push.encode_s32(20, from / Plan.ROW * 8)
			rd.compute_list_set_push_constant(list, push, push.size())
			rd.compute_list_dispatch(list, width, 1, 1)
			from += width
			count -= width
	rd.compute_list_end()


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	# L'objet s'en va : ses fonctions ne répondent plus, sauf les statiques.
	_free_load(_load_rd, _load_rids)
	if _rd == null:
		return
	for slot in SLOTS:
		domes[slot].texture_rd_rid = RID()
		reaches[slot].texture_rd_rid = RID()
	for list: Array in [_sets, [_pipeline, _shader], _maps, _held]:
		for rid: RID in list:
			if rid.is_valid():
				_rd.free_rid(rid)
