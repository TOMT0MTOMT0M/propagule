extends SceneTree
## Preuve en mouvement de l'herbe du monde ouvert : les mêmes images numérotées, au même instant du vent,
## d'un lancement à l'autre. À lancer avec `--fixed-fps 30` (le pire cas réel), une fois par variante, puis à comparer :
## `godot --path godot --resolution 1920x1080 --fixed-fps 30 --script res://landscape/tools/open_grass_film.gd --
##   --world=open --seed=1 --quality=2 --no-herds --at=24,23784 --ribbon=run --ribbon-speed=0.0001
##   --ribbon-length=1000 --ribbon-out=<jetable.csv> --film=<dossier> [--hour=0|2] [--frames=24] [--settle=240] [--rate=30]
##   [--scenes=fixe-moyen,fixe-fort,tourne-moyen,tourne-fort,marche-moyen,marche-fort] [--heading=<degrés>]
##   [--turn=<degrés/s>] [--pace=<m/s>] (`vire-moyen`, `vire-fort` : les deux à la fois) [--whole] (l'image entière, bords compris)
##   [--look] [--vectors] [--passes=a,b,c:avant+sans] (un dossier par passe ; après les deux-points, l'herbe
##   de cette passe : `_wear`) [--places=<nom>/<x>,<y>/<cap>[/<passes>[/<scènes>]];… (un seul lancement pour
##   plusieurs lieux ; `?` pour la place : celle que `grass_cook_proof.gd` trouve)] [--cook] (sa preuve, à
##   chaque lieu)`
##
## Le corps est caché, les bêtes absentes. L'heure des shaders (`TIME`) est amenée au même point avant
## chaque scène : vent, nuages et trame temporelle sont donc les mêmes. L'œil est à 1,6 m du sol.
## Une vue `<scene>-plein.png` en 1080p, puis `frames` recadrages de 1280×720.

const WINDS := {"moyen": [Vector3(2.6, 0.0, -1.5), 0.0], "fort": [Vector3(8.5, 0.0, -4.8), 1.0]}
## Tours de caméra (degrés/s) et marche (m/s).
const TURN := 45.0
const PACE := 3.0
const TALL := 1.6
## Images laissées au lissage temporel avant la première prise.
const LEAD := 45
const FIRST := 400.0
const APART := 20.0
const CROP := Rect2i(320, 320, 1280, 720)
## Le mot `cuit` : le premier arrondi du hachage fait de l'autre façon, celle qu'un noyau de calcul peut choisir.
const HASH: Array[String] = [
	"vec3 q = fract(vec3(p.xyx) * 0.1031);",
	"vec3 q = vec3(fma(p, vec2(0.1031), -floor(p * 0.1031)), 0.0).xyx;"
]

var _options := {}
var _world: Node3D
var _wind: Array = WINDS.moyen
## Texte du shader par variante.
var _codes := {}
var _tris := {}


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	_world = load("res://world/open_world.tscn").instantiate()
	root.add_child(_world)
	while not _world.is_open:
		await process_frame
	RenderingServer.frame_pre_draw.connect(_blow)
	var folder: String = _options.film
	DirAccess.make_dir_recursive_absolute(folder)
	var scenes: String = _options.get("scenes", "fixe-fort,tourne-moyen,tourne-fort,marche-fort")
	var passes: String = _options.get("passes", "temoin")
	if not _options.has("places"):
		await _place(str(_options.at), folder, float(_options.get("heading", "0")), passes, scenes)
	else:
		var finder := "res://world/grass_cook_proof.gd"
		var checker: Variant = load(finder) if _options.has("cook") else null
		var wanted: bool = checker != null or "?" in str(_options.places)
		var spots: Dictionary = load(finder).spots(_world) if wanted else {}
		var good := checker != null and spots.size() == 6
		for place in str(_options.places).split(";"):
			var told := place.split("/")
			var at := told[1]
			if at == "?":
				if not spots.has(told[0]):
					print("GRASS FILM: %s introuvable" % told[0])
					continue
				at = "%d,%d" % [spots[told[0]].x, spots[told[0]].y]
			_world.process_mode = Node.PROCESS_MODE_INHERIT
			await _world.travel(Vector2(float(at.get_slice(",", 0)), float(at.get_slice(",", 1))), 0.0)
			await _place(
				at, folder.path_join(told[0]), float(told[2]),
				told[3] if told.size() > 3 else passes, told[4] if told.size() > 4 else scenes
			)
			if checker != null:
				good = await checker.Check.new().at(self, _world, told[0]) and good
		if checker != null:
			print("GRASS-COOK: %s (%d lieux)" % ["PASS" if good else "FAIL", spots.size()])
	print("GRASS FILM: done")
	quit()


## Toutes les passes d'un lieu, dans le même monde et aux mêmes instants : `TIME` fait un tour entre deux.
func _place(where: String, folder: String, turn: float, passes: String, scenes: String) -> void:
	var land: Node3D = _world.land
	var start := Vector2(float(where.get_slice(",", 0)), float(where.get_slice(",", 1)))
	start -= Vector2(land.ground.anchor) * 1536.0
	while not land.ground.is_whole() or not land.woods.is_settled():
		await process_frame
	for i in 120:
		await process_frame
	_world.is_open = false
	_world.player.visible = false
	for i in 60:
		_world._light.apply(float(_options.get("hour", "0")))
		await process_frame
	var heading := deg_to_rad(turn)
	var rate := float(_options.get("rate", "30"))
	var frames := int(_options.get("frames", "24"))
	DirAccess.make_dir_recursive_absolute(folder)
	if _options.has("look"):
		for k in 8:
			_stand(start, TAU * k / 8.0)
			for i in 90:
				await process_frame
			await RenderingServer.frame_post_draw
			var seen := root.get_texture().get_image()
			seen.resize(960, 540)
			seen.save_png(folder.path_join("cap-%03d.png" % (k * 45)))
		return
	var names := scenes.split(",")
	for entry in passes.split(","):
		print("GRASS FILM: pass %s" % folder.path_join(entry.get_slice(":", 0)))
		_wear(entry.get_slice(":", 1).split("+") if ":" in entry else PackedStringArray())
		var into := folder.path_join(entry.get_slice(":", 0))
		DirAccess.make_dir_recursive_absolute(into)
		_stand(start, heading)
		for i in int(_options.get("settle", "240")):
			await process_frame
		for n in names.size():
			await _film(names[n], start, heading, rate, frames, FIRST + APART * n, into)
		_census(folder.get_file())
		if _options.has("vectors"):
			# Qui écrit un vecteur de mouvement : en couleur inversée, les pixels au vecteur déduit de la caméra.
			_stand(start, heading)
			root.debug_draw = Viewport.DEBUG_DRAW_MOTION_VECTORS
			for i in 30:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(into.path_join("vecteurs.png"))
			root.debug_draw = Viewport.DEBUG_DRAW_DISABLED
	_wear(PackedStringArray())


## Ce que l'herbe envoie à la carte de cet œil : touffes et millions de triangles par lit, tout autour puis dans le
## champ. Une passe ; prépasse, mouvement et ombres les refont.
func _census(title: String) -> void:
	var planes := root.get_camera_3d().get_frustum()
	var line := PackedStringArray()
	var all := [0, 0.0, 0, 0.0]
	for bed: Dictionary in _world.land._cover._beds:
		var sent := [0, 0]
		var faces := [0.0, 0.0]
		for node: MultiMeshInstance3D in bed.nodes:
			if not node.visible:
				continue
			var list := node.multimesh
			var count := list.visible_instance_count if list.visible_instance_count >= 0 else list.instance_count
			var made := count * _faces(list.mesh) / 1e6
			sent[0] += count
			faces[0] += made
			if _in_view(planes, node.global_transform * node.custom_aabb):
				sent[1] += count
				faces[1] += made
		if sent[0] > 0:
			line.append("%s %d %.2f / %d %.2f" % [bed.name, sent[0], faces[0], sent[1], faces[1]])
		all = [all[0] + sent[0], all[1] + faces[0], all[2] + sent[1], all[3] + faces[1]]
	line.append("all %d %.2f / %d %.2f" % all)
	print("GRASS FILM: census %s: %s" % [title, "; ".join(line)])


func _faces(mesh: Mesh) -> int:
	if not _tris.has(mesh):
		var arrays := mesh.surface_get_arrays(0)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		_tris[mesh] = (index.size() if index != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return _tris[mesh]


static func _in_view(planes: Array[Plane], box: AABB) -> bool:
	for plane in planes:
		if plane.distance_to(box.get_support(-plane.normal)) > 0.0:
			return false
	return true


## L'herbe d'une passe. `sans` : le tri de la carte graphique éteint (`open_cover.gd`). `tout` : le maillage arrondi
## jusqu'à 60 m, donc aucun échange sous les yeux. `net` : sans flou de mouvement. Tout autre mot nomme une
## copie jetable (sauf `cuit`, voir `HASH`) des deux fichiers du shader, que seule l'herbe non triée lit : `landscape/shaders/zz_<mot>.gdshader`
## et `world/shaders/zz_<mot>.gdshaderinc`. Rien : l'herbe du jeu.
func _wear(words: PackedStringArray) -> void:
	var cover: Node3D = _world.land._cover
	var plain: Shader = cover._plain_grass
	if not _codes.has(""):
		_codes[""] = plain.code
	var name := ""
	for word in words:
		if not word in ["", "sans", "tout", "net"]:
			name = word
	if name == "cuit":
		_codes[name] = (_codes[""] as String).replace(HASH[0], HASH[1])
	if not _codes.has(name):
		_codes[name] = (
			cover
			. OpenShader
			. new()
			. build_grass(
				"res://landscape/shaders/zz_%s.gdshader" % name,
				cover.PATCH,
				"res://world/shaders/zz_%s.gdshaderinc" % name
			)
			. code
		)
	if plain.code != _codes[name]:
		plain.code = _codes[name]
	cover.sort_grass(not "sans" in words)
	cover.round_more = 60.0 if "tout" in words else 0.0
	var grade: Node = _world.land._grade
	if grade != null:
		grade.motion_blur = not "net" in words
		grade.refresh()
	print(
		"GRASS FILM: shader %s, text %s, %s"
		% [
			"grass.gdshader" if name in ["", "cuit"] else "zz_%s.gdshader" % name,
			(cover.GRASS.code as String).md5_text().left(8),
			("sorted" if cover._cook != null else "unsorted") + ("" if words.is_empty() else ", " + "+".join(words))
		]
	)


func _film(title: String, start: Vector2, heading: float, rate: float, frames: int, when: float, folder: String) -> void:
	var kind := title.get_slice("-", 0)
	_wind = WINDS[title.get_slice("-", 1)]
	_stand(start, heading)
	await _reach(when)
	var turning := float(_options.get("turn", str(TURN)))
	var pace := float(_options.get("pace", str(PACE)))
	var kept: Array[Image] = []
	for i in LEAD + frames:
		var t := maxf(i - 15, 0) / rate
		if kind == "tourne":
			_stand(start, heading + deg_to_rad(turning) * (t - 1.0))
		elif kind == "vire":
			_stand(start + Vector2(cos(heading), sin(heading)) * pace * t, heading + deg_to_rad(turning) * (t - 1.0))
		elif kind == "marche":
			_stand(start + Vector2(cos(heading), sin(heading)) * pace * t, heading)
		await RenderingServer.frame_post_draw
		if i >= LEAD:
			kept.append(root.get_texture().get_image())
		await process_frame
	kept[0].save_png(folder.path_join(title + "-plein.png"))
	for i in kept.size():
		var seen := kept[i] if _options.has("whole") else kept[i].get_region(CROP)
		seen.save_png(folder.path_join("%s-%02d.png" % [title, i]))
	print("GRASS FILM: %s %s from %.4f" % [folder.get_file(), title, when])


func _blow() -> void:
	RenderingServer.global_shader_parameter_set("wx_wind", _wind[0])
	RenderingServer.global_shader_parameter_set("wx_gust", _wind[1])


## `heading` : depuis l'est vers le sud.
func _stand(at: Vector2, heading: float) -> void:
	var camera: Camera3D = _world.land.walker.camera
	var eye := Vector3(at.x, _world.land.ground.height(at.x, at.y) + TALL, at.y)
	camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(
		eye + Vector3(cos(heading), -0.16, sin(heading))
	)
	camera.fov = 60.0


## Amène `TIME` à `when`, en une seule longue image.
func _reach(when: float) -> void:
	Engine.time_scale = 0.0
	await process_frame
	await process_frame
	var now := await shader_time(root)
	if now >= when:
		when += float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 3600.0))
	await process_frame
	Engine.time_scale = maxf(when - now, 0.0) * float(_options.get("rate", "30"))
	await process_frame
	Engine.time_scale = 0.0
	print("GRASS FILM: clock %.4f, wanted %.4f" % [await shader_time(root), fmod(when, 3600.0)])
	# Le décalage du lissage temporel suit le numéro de l'image : même rang d'un lancement à l'autre.
	while Engine.get_frames_drawn() % 64 != 0:
		await process_frame
	Engine.time_scale = 1.0


## L'heure des shaders à la fin de l'image en cours (s).
static func shader_time(host: Node) -> float:
	var view := SubViewport.new()
	view.size = Vector2i(2, 2)
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var spot := ColorRect.new()
	spot.size = Vector2(2, 2)
	var skin := ShaderMaterial.new()
	skin.shader = Shader.new()
	# Trois parts : les demi-flottants de l'image n'ont que onze bits.
	skin.shader.code = """shader_type canvas_item;
render_mode unshaded, blend_disabled;
void fragment() {
	float part = fract(TIME) * 256.0;
	COLOR = vec4(floor(TIME) + 1.0, floor(part), fract(part), 1.0);
}
"""
	spot.material = skin
	view.add_child(spot)
	host.add_child(view)
	var out := 0.0
	# Le programme peut n'être prêt qu'après quelques images.
	for i in 300:
		await RenderingServer.frame_post_draw
		var told := view.get_texture().get_image().get_pixel(0, 0)
		if told.r >= 1.0:
			out = told.r - 1.0 + (told.g + told.b) / 256.0
			break
	view.queue_free()
	return out
