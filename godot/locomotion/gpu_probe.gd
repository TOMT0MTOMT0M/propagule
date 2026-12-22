extends "res://locomotion/locomotion_proof.gd"
## Sonde du coût d'un corps sur la carte graphique, famille par famille. Outil de mesure seulement :
## aucune coupe d'ici n'est un réglage du jeu. Le corps choisi (`--creature=N`) attend sur place,
## caméra fixe à `--away=mètres` ; la sonde mesure l'image entière, puis la même en retirant une
## famille à la fois (yeux, paupières, duvet, organes, voiles, ombres portées, matière de la peau,
## corps entier). Une ligne `GPU_PROBE` par coupe : temps de la carte et écart à la référence,
## triangles et appels de dessin de l'image. Les temps ne valent que si aucune autre fenêtre Godot
## ne tourne (voir `docs/studio/perf.md`) ; les nombres de triangles et d'appels valent toujours.
## Lancer sans synchronisation verticale, aucune autre fenêtre Godot ouverte :
##   godot --path godot res://locomotion/gpu_probe.tscn --disable-vsync -- --creature=0 --away=4
## `--shot=fichier.png` : écrit l'image de référence et s'arrête (avec `--fixed-fps 60`, deux
## lancements donnent la même image). `--fine-eyes` : globes des yeux toujours au plus fin.

const WARM := 40
const TAKEN := 160
const CUTS: Array[String] = [
	"reference",
	"eyes",
	"lids",
	"down",
	"organs",
	"veils",
	"shadows",
	"flat skin",
	"body",
	"reference again",
]

var _away := 4.0
## Image de la référence à écrire ; la sonde s'arrête alors après elle.
var _shot := ""
var _cut := -1
var _count := 0
var _sum_gpu := 0.0
var _sum_cpu := 0.0
var _reference := 0.0
var _plain := StandardMaterial3D.new()
var _undo: Array[Callable] = []


func _ready() -> void:
	_demo = true
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--away="):
			_away = float(argument.get_slice("=", 1))
		elif argument.begins_with("--shot="):
			_shot = argument.get_slice("=", 1)
		elif argument == "--fine-eyes":
			Creature.LivingSkin.fine_globes = true
	await super._ready()
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_plain.albedo_color = Color(0.3, 0.25, 0.2)
	for other in _creatures:
		other.visible = other == _creatures[_current]


func _process(delta: float) -> void:
	super._process(delta)
	if _creatures.is_empty():
		return
	_count += 1
	if _count > WARM:
		var port := get_viewport().get_viewport_rid()
		_sum_gpu += RenderingServer.viewport_get_measured_render_time_gpu(port)
		_sum_cpu += RenderingServer.viewport_get_measured_render_time_cpu(port)
	if _cut >= 0 and _count < WARM + TAKEN:
		return
	if _cut >= 0:
		var gpu := _sum_gpu / TAKEN
		if _cut == 0:
			_reference = gpu
		var line := "GPU_PROBE %-16s carte %6.3f ms  ecart %+6.3f ms  rendu processeur %5.3f ms"
		line += "  triangles %d  appels %d"
		var drawn := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
		)
		var calls := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		print(line % [CUTS[_cut], gpu, gpu - _reference, _sum_cpu / TAKEN, drawn, calls])
		if not _shot.is_empty():
			get_viewport().get_texture().get_image().save_png(_shot)
			get_tree().quit()
			return
	for back in _undo:
		back.call()
	_undo.clear()
	_cut += 1
	_count = 0
	_sum_gpu = 0.0
	_sum_cpu = 0.0
	if _cut >= CUTS.size():
		get_tree().quit()
		return
	_apply(CUTS[_cut])


func _drive(creature: Creature, _delta: float) -> void:
	creature.wish = Vector2.ZERO


func _roam(index: int, _delta: float) -> void:
	_creatures[index].wish = Vector2.ZERO


func _look_around(_index: int, _delta: float) -> void:
	pass


func _move_camera(_delta: float) -> void:
	var creature := _creatures[_current]
	var middle := (creature.rig.pose[0].origin + creature.eye_point()) * 0.5
	var way := creature.motor.forward().rotated(0.75)
	var from := middle + Vector3(way.x, 0.25, way.y).normalized() * _away
	_camera.look_at_from_position(from, middle)


func _apply(cut: String) -> void:
	var creature := _creatures[_current]
	if cut == "body":
		creature.visible = false
		_undo.append(func() -> void: creature.visible = true)
		return
	for node: Node in creature.find_children("*", "GeometryInstance3D", true, false):
		var piece := node as GeometryInstance3D
		var kind := _kind(piece)
		if cut == "shadows":
			var cast := piece.cast_shadow
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_undo.append(func() -> void: piece.cast_shadow = cast)
		elif cut == "flat skin" and kind == "skin":
			var worn := piece.material_override
			piece.material_override = _plain
			_undo.append(func() -> void: piece.material_override = worn)
		elif cut == kind and piece.visible:
			piece.visible = false
			_undo.append(func() -> void: piece.visible = true)


## La famille d'un morceau du corps, lue sur son shader.
func _kind(piece: GeometryInstance3D) -> String:
	var material := piece.material_override as ShaderMaterial
	if material == null or material.shader == null:
		return "organs"
	var path := material.shader.resource_path.get_file().get_basename()
	if path == "eye":
		return "lids" if float(material.get_shader_parameter("shell")) > 0.5 else "eyes"
	if path in ["wing", "veil"]:
		return "veils"
	if path in ["skin", "down"]:
		return path
	return "organs"
