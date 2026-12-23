extends Node
## Sonde de mesure du vrai jeu (dir-technique). Inactive sans l'argument `--perf=fichier` : aucun
## coût. Active, elle note chaque image (durée, scripts, physique, carte graphique, appels de
## dessin, triangles) et écrit à la sortie un résumé par étape du jeu, un fil par tranche de 10 s
## et la liste des pics. « scripts » = temps passé dans tous les `_process` de l'image, mesuré
## entre cette sonde (première appelée) et sa sentinelle (dernière appelée).

const SPIKE := 33.3
## Au-delà de cette opacité, ce qui couvre l'écran cache l'image du jeu.
const HIDING := 0.95

var _path := ""
var _last := 0
var _stages := {}
var _spikes: Array[String] = []
var _started := 0
var _begin := 0
var _scripts := 0.0
var _slices := {}
var _counts := PackedFloat64Array()
var _curtains: Array[BakeCurtain] = []
var _covered := ""
## Nés depuis la dernière image : ce qui peut avoir demandé une compilation.
var _born: Array[Node] = []
var _kinds := PackedInt64Array()


class Sentinel:
	extends Node
	var probe: Node

	func _process(_delta: float) -> void:
		probe.close()


func close() -> void:
	_scripts = (Time.get_ticks_usec() - _begin) / 1000.0


func _ready() -> void:
	set_process(false)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--perf="):
			_path = argument.trim_prefix("--perf=")
	if _path.is_empty():
		return
	process_priority = -100
	# Toujours la même image mesurée : 1920×1080, comme le parcours à captures.
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = DisplayServer.screen_get_position()
	_started = Time.get_ticks_msec()
	get_tree().node_added.connect(_watch)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	set_process(true)
	var sentinel := Sentinel.new()
	sentinel.probe = self
	sentinel.process_priority = 1000000
	add_child(sentinel)


func _watch(node: Node) -> void:
	if node is BakeCurtain:
		_curtains.append(node)
	if node is VisualInstance3D or node is CanvasItem:
		_born.append(node)


## Ce qui cache le jeu à l'écran : « veil » (rideau de chargement), « black » (fondu au noir),
## « passage » (eau du passage d'âge) ; vide si le jeu se voit. Lit des champs privés de
## `game.gd` : absents, ils comptent comme rien.
func _cover() -> String:
	for i in range(_curtains.size() - 1, -1, -1):
		if not is_instance_valid(_curtains[i]):
			_curtains.remove_at(i)
		elif _curtains[i].visible and _curtains[i]._root.modulate.a >= HIDING:
			return "veil"
	var scene := get_tree().current_scene
	if scene == null:
		return ""
	var black: Variant = scene.get("_curtain")
	if black is ColorRect and black.color.a >= HIDING:
		return "black"
	var passage: Variant = scene.get("_passage")
	if passage is CanvasItem and passage.visible and passage.modulate.a >= HIDING:
		return "passage"
	return ""


func _kind_counts() -> PackedInt64Array:
	return PackedInt64Array(
		[
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION),
		]
	)


func _kind_delta() -> String:
	var now := _kind_counts()
	var parts := PackedStringArray()
	for i in now.size():
		parts.append(str(now[i] - (_kinds[i] if _kinds.size() == now.size() else 0)))
	return "/".join(parts)


## « script:classe×n » des nœuds dessinables nés, les plus nombreux d'abord.
func _named(nodes: Array[Node]) -> String:
	var tally := {}
	for node in nodes:
		if not is_instance_valid(node):
			continue
		var owner_node: Node = node
		while owner_node != null and owner_node.get_script() == null:
			owner_node = owner_node.get_parent()
		var from := "?"
		if owner_node != null:
			from = owner_node.get_script().resource_path.get_file()
		var key := "%s:%s" % [from, node.get_class()]
		tally[key] = tally.get(key, 0) + 1
	var keys := tally.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return tally[a] > tally[b])
	var out := PackedStringArray()
	for key: String in keys.slice(0, 8):
		out.append("%sx%d" % [key, tally[key]])
	return ", ".join(out)


func _label() -> String:
	var scene := get_tree().current_scene
	if scene == null:
		return "(aucune)"
	var node: Node = scene
	for key: String in ["_shore", "_stage"]:
		var stage: Variant = scene.get(key)
		if stage is Node and is_instance_valid(stage) and stage.is_inside_tree():
			node = stage
			break
	var script: Script = node.get_script()
	return script.resource_path.get_file().get_basename() if script else String(node.name)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		var frame := (now - _last) / 1000.0
		var label := _label()
		if not _stages.has(label):
			_stages[label] = {
				"frames": PackedFloat32Array(),
				"scripts": 0.0,
				"script": 0.0,
				"physics": 0.0,
				"gpu": 0.0,
				"cpu": 0.0,
				"draws": 0,
				"tris": 0
			}
		var row: Dictionary = _stages[label]
		var script := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(
			get_viewport().get_viewport_rid()
		)
		row.frames.append(frame)
		row.script += script
		row.scripts += _scripts
		var slice := "%s %04d" % [label, int((Time.get_ticks_msec() - _started) / 10000.0) * 10]
		if not _slices.has(slice):
			_slices[slice] = [0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0]
		var cell: Array = _slices[slice]
		cell[0] += 1
		cell[1] += frame
		cell[2] = maxf(cell[2], frame)
		cell[3] += _scripts
		cell[4] += gpu
		cell[5] += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		cell[6] += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
		)
		if frame > SPIKE:
			cell[7] += 1
		row.physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		row.gpu += gpu
		row.cpu += RenderingServer.viewport_get_measured_render_time_cpu(
			get_viewport().get_viewport_rid()
		)
		row.draws += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		row.tris += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
		)
		# Ce qui a changé pendant l'image : pipelines compilés (shader vu pour la première fois),
		# nœuds et objets nés (instanciation), mémoire vidéo (textures et maillages envoyés).
		var counts := PackedFloat64Array(
			[
				(
					Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)
					+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
					+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
					+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
					+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
				),
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.OBJECT_COUNT),
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			]
		)
		# Couverte du début à la fin de l'image : sinon le joueur a pu voir le gel.
		var cover := _cover()
		var hidden := cover if not _covered.is_empty() else ""
		_covered = cover
		if frame > 50.0 and _spikes.size() < 400 and _counts.size() == 4:
			var line := (
				(
					"%7.1f s  %-16s %7.1f ms (scripts %.1f, gpu %.1f)"
					+ " pipelines +%d, nodes %+d, objects %+d, vram %+d MB, %s"
				)
				% [
					(Time.get_ticks_msec() - _started) / 1000.0,
					label,
					frame,
					_scripts,
					gpu,
					counts[0] - _counts[0],
					counts[1] - _counts[1],
					counts[2] - _counts[2],
					counts[3] - _counts[3],
					"visible" if hidden.is_empty() else "hidden (%s)" % hidden,
				]
			)
			if counts[0] > _counts[0]:
				line += " [c/m/s/d/sp %s] born %s" % [_kind_delta(), _named(_born)]
			_spikes.append(line)
			print("PERF spike ", line)
		_counts = counts
		_kinds = _kind_counts()
		_born.clear()
	_last = now
	_begin = Time.get_ticks_usec()


func _exit_tree() -> void:
	if _path.is_empty():
		return
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(
		(
			"preset %d, 3D scale %.2f, window %s"
			% [VideoSettings.preset_index(), get_viewport().scaling_3d_scale, get_window().size]
		)
	)
	file.store_line(
		(
			"stage | frames | mean ms | median | p99 | max | over 33.3 | scripts ms"
			+ " | process ms | physics ms | render cpu ms | gpu ms | draws | M tris"
		)
	)
	for label: String in _stages:
		var row: Dictionary = _stages[label]
		var sorted: PackedFloat32Array = row.frames.duplicate()
		sorted.sort()
		var count := sorted.size()
		var sum := 0.0
		var late := 0
		for value in sorted:
			sum += value
			if value > SPIKE:
				late += 1
		(
			file
			. store_line(
				(
					"%s | %d | %.2f | %.2f | %.2f | %.1f | %d | %.2f | %.2f | %.2f | %.2f | %.2f | %d | %.2f"
					% [
						label,
						count,
						sum / count,
						sorted[count / 2],
						sorted[int(count * 0.99)],
						sorted[count - 1],
						late,
						row.scripts / count,
						row.script / count,
						row.physics / count,
						row.cpu / count,
						row.gpu / count,
						row.draws / count,
						row.tris / 1e6 / count,
					]
				)
			)
		)
	file.store_line("")
	file.store_line(
		(
			"TIMELINE stage, second | frames | mean ms | max | scripts ms"
			+ " | gpu ms | draws | M tris | over 33.3"
		)
	)
	for slice: String in _slices:
		var cell: Array = _slices[slice]
		var n: int = cell[0]
		file.store_line(
			(
				"%s | %d | %.2f | %.1f | %.2f | %.2f | %d | %.2f | %d"
				% [
					slice,
					n,
					cell[1] / n,
					cell[2],
					cell[3] / n,
					cell[4] / n,
					cell[5] / n,
					cell[6] / 1e6 / n,
					cell[7]
				]
			)
		)
	file.store_line("")
	file.store_line("SPIKES (> 50 ms)")
	for line in _spikes:
		file.store_line(line)
