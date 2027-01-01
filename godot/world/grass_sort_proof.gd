extends SceneTree
## Le tri de l'herbe (`grass_cook.gd`) ne perd-il aucune touffe ? Rend `GRASS-SORT: PASS` ou `GRASS-SORT: FAIL`.
##
## `godot --path godot --resolution 640x360 --script res://world/grass_sort_proof.gd -- --world=open --seed=1
##   --quality=2 --no-herds --at=24,23784 --ribbon=run --ribbon-speed=0.0001 --ribbon-length=1000
##   --ribbon-out=<jetable.csv> [--only=corners|address|grow|tufts|<lieu>,<x/z>,…] [--other=<shader>,<bouts>] [--dump=<dossier>]`
##
## 0. Le numéro que le shader trié relit pour un quart de tuile est celui que le noyau a écrit pour lui, où que soit le
##    joueur autour de l'origine de Godot et dans l'image même d'un recentrage.
## 1. Tous les coins des quatre bruits de la couverture (1,46 million), sortis du vrai `vertex()` : aucun ne dépasse
##    le majorant du noyau, et ce qu'il y ajoute reste petit.
## 2. Sur six lieux, des tuiles entières de chaque famille : toute touffe que le vrai `vertex()` garde est dans la
##    liste, et les comptes rendus sont ceux de la liste. L'excédent est dit.
## 3. `--other` : une seconde écriture du shader (deux fichiers) passe les mêmes touffes ; ses écarts de sort, de
##    sécheresse et de teinte sont comptés. Il faut une vraie carte graphique.

const Cook := preload("res://world/grass_cook.gd")
const Proof := preload("res://world/grass_cook_proof.gd")
const OpenShader := preload("res://world/open_shader.gd")
const HERE: Array[String] = ["res://landscape/shaders/grass.gdshader", "res://world/shaders/open_grass.gdshaderinc"]
## Pas et décalage de chaque bruit de la couverture, tels que le shader les écrit.
const NOISES := [
	["pre, large", 0.14, 5.0], ["pre, fin", 0.62, 41.0], ["roseaux, large", 0.11, 67.0],
	["roseaux, fin", 0.45, 23.0]
]
## Touffes regardées par famille et par lieu, au moins.
const ENOUGH := 2900

var _check: Node = load("res://world/grass_sort_check.gd").new()
var _counts := {}


func _initialize() -> void:
	_run.call_deferred()


func _option(name: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name):
			return argument.get_slice("=", 1)
	return ""


func _run() -> void:
	var world: Node3D = load("res://world/open_world.tscn").instantiate()
	root.add_child(world)
	root.add_child(_check)
	while not world.is_open:
		await process_frame
	var cover: Node3D = world.land._cover
	var texts := {"jeu": _text(HERE)}
	if _option("other") != "":
		texts["autre"] = _text(Array(_option("other").split(",")))
	var good := true
	var only := _option("only")
	if only in ["", "corners"]:
		for title: String in texts:
			good = await _corners(cover, title, texts[title]) and good
		good = await _corners(cover, "trie", _text(HERE, true)) and good
	var cook := Cook.new()
	if only == "grow":
		await _grow(world, cover)
	if only in ["corners", "grow"]:
		pass
	elif not cook.start(cover._beds[0].material):
		good = false
	else:
		cook.lay_out(cover._beds, cover._density)
		for index in cook.families.size():
			if cook.families[index].on:
				good = await _check.address(cover._beds[index], cook.families[index], _text(HERE, true)) and good
				if only == "address":
					# Témoin : le reste pris sur un nombre signé, la faute du 31/12. Dit ce qu'en fait cette carte.
					print("  temoin, reste signe :")
					await _check.address(cover._beds[index], cook.families[index], _signed(_text(HERE, true)))
		cook.counted.connect(func(f: int, c: int, n: PackedInt32Array) -> void: _counts[Vector2i(f, c)] = n)
		var all: Dictionary = Proof.spots(world)
		good = good and all.size() == 6
		# Un lieu de plus : `--only=16896/30000`, en mètres.
		for token in only.split(","):
			if "/" in token:
				all[token] = Vector2(float(token.get_slice("/", 0)), float(token.get_slice("/", 1)))
		var sums := {}
		for title: String in all:
			if not only in ["", "tufts"] and not title in only.split(","):
				continue
			print("  lieu %s %s, %d s" % [title, all[title], Time.get_ticks_msec() / 1000])
			world.process_mode = Node.PROCESS_MODE_INHERIT
			await world.travel(all[title], 0.0)
			good = await _place(world, cover, cook, title, texts, sums) and good
		print("  en tout : ", sums)
		cook.close()
	print("GRASS-SORT: %s" % ("PASS" if good else "FAIL"))
	quit(0 if good else 1)


func _signed(code: String) -> String:
	var out := code
	for change: Array in [
		["uvec2 part = uvec2(ivec2(round(o.xz / cook_part)) + cook_shift * 2);", "ivec2 part = ivec2(round(o.xz / cook_part));"],
		["uvec2 tile = part >> 1u;", "ivec2 tile = part >> 1;"],
		[
			"ivec2 slot = ivec2(tile % uint(cook_grid.z));",
			"ivec2 slot = ((tile + cook_shift - cook_grid.z * 4096) % cook_grid.z + cook_grid.z) % cook_grid.z;"
		],
		["int((part.y & 1u) * 2u + (part.x & 1u))", "(part.y & 1) * 2 + (part.x & 1)"],
		["vec2((ivec2(tile) - cook_shift) * 2)", "vec2(tile * 2)"],
	]:
		if not out.contains(change[0]):
			push_error("GRASS-SORT: the signed witness no longer matches the shader")
		out = out.replace(change[0], change[1])
	return out


func _text(files: Array, cooked := false) -> String:
	return OpenShader.new().build_grass(files[0], Cook.PATCH, files[1], cooked).code


# --- La taille du corps ---


## Ce que coûte, sur le processeur, un corps qui grandit : la taille change d'un coup, sans tri puis avec. À lancer avec
## `--grass-cook=on`, sinon il n'y a rien à rallumer. La même chose sans carte graphique : `grass_beds_proof.gd`.
func _grow(world: Node3D, cover: Node3D) -> void:
	while not world.land.ground.is_whole():
		await process_frame
	var base: float = cover._beds[0].stretch
	for on: bool in [false, true]:
		cover.sort_grass(on)
		for i in 240:
			await process_frame
		for step: float in [1.05, 1.1, 1.2, 1.4, 1.0]:
			for bed: Dictionary in cover._beds:
				bed.stretch = base * step
			var start := Time.get_ticks_usec()
			cover._apply()
			var set_up := Time.get_ticks_usec() - start
			var worst := 0
			var frames := 0
			while frames < 600:
				await process_frame
				worst = maxi(worst, cover.spent + (set_up if frames == 0 else 0))
				frames += 1
				if frames > 30 and (not on or cover.sorted.is_settled()):
					break
			print("  taille x%.2f, %s : pire image %.1f ms, %d images" % [step, "tri" if on else "sans tri", worst / 1000.0, frames])


# --- Les coins ---


func _corners(cover: Node3D, title: String, code: String) -> bool:
	var good := true
	for noise: Array in NOISES:
		var n := roundi(noise[1] * 1536.0)
		var probe := (
			"\tvec2 probe_at = vec2(float(INSTANCE_ID %% %d), float(INSTANCE_ID / %d));\n" % [n, n]
			+ (
				"\tprobe.x = open_noise((probe_at - %.1f) * (OPEN_STEP / %d.0), vec2(%s), vec2(%.1f), OPEN_STEP);\n"
				% [noise[2], n, str(noise[1]), noise[2]]
			)
		)
		var seen := (await _check.shown(cover._beds[0].material, _check.probed(code, probe), n * n, [])) as PackedFloat32Array
		var most := await _hashes(n)
		if seen.size() != n * n or most.size() != n * n:
			print("  FAUX coins %s : rien de dessine (%d, %d)" % [noise[0], seen.size(), most.size()])
			good = false
			continue
		if _option("dump") != "":
			var file := FileAccess.open("%s/coins-%s-%d.f32" % [_option("dump"), title, n], FileAccess.WRITE)
			file.store_buffer(seen.to_byte_array())
		var over := 0
		var worst := 0.0
		var added := 0.0
		for i in seen.size():
			var gap := seen[i] - most[i]
			over += int(gap > 0.0)
			worst = maxf(worst, gap)
			added -= gap
		good = good and over == 0
		print(
			"  %s coins %s, %s : %d, %d au-dessus du majorant (de %.4f), majoration moyenne %.4f"
			% ["ok  " if over == 0 else "FAUX", title, noise[0], seen.size(), over, worst, added / seen.size()]
		)
	return good


## Le majorant du noyau, pour chaque coin d'un bruit de `n` cases de côté.
func _hashes(n: int) -> PackedFloat32Array:
	var code := (
		"#version 450\nlayout(local_size_x = 64) in;\n"
		+ "layout(set = 0, binding = 0, std430) restrict writeonly buffer Out { float told[]; };\n"
		+ Cook.HASH
		+ "void main() {\n\tint i = int(gl_GlobalInvocationID.y) * 8192 + int(gl_GlobalInvocationID.x);\n"
		+ "\tif (i < %d) {\n\t\ttold[i] = cook_hash(vec2(float(i %% %d), float(i / %d)));\n\t}\n}\n" % [n * n, n, n]
	)
	return (await _check.ask(_hash_job.bind(code, n * n))).to_float32_array()


func _hash_job(code: String, count: int) -> void:
	var device := RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_compute = code
	var spirv := device.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("GRASS-SORT: " + spirv.compile_error_compute)
		_check._done = true
		return
	var shader := device.shader_create_from_spirv(spirv)
	var out := device.storage_buffer_create(count * 4)
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform.add_id(out)
	var bound := device.uniform_set_create([uniform], shader, 0)
	var line := device.compute_pipeline_create(shader)
	var list := device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(list, line)
	device.compute_list_bind_uniform_set(list, bound, 0)
	device.compute_list_dispatch(list, 128, ceili(count / 8192.0), 1)
	device.compute_list_end()
	_check._bytes = device.buffer_get_data(out)
	device.free_rid(out)
	device.free_rid(shader)
	_check._done = true


# --- Les touffes ---


func _place(world: Node3D, cover: Node3D, cook: RefCounted, title: String, texts: Dictionary, sums: Dictionary) -> bool:
	var land: Node3D = world.land
	while not land.ground.is_whole() or not (land.woods == null or land.woods.is_settled()):
		await process_frame
	for i in 60:
		await process_frame
	world.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	cook.lay_out(cover._beds, cover._density)
	_counts.clear()
	var good := true
	var tested: Array[Dictionary] = []
	for index in cook.families.size():
		if not cook.families[index].on:
			continue
		var some: Dictionary = _check.gather(cover, cook, index, ENOUGH)
		tested.append(some)
		for n in some.tiles.size():
			cook.cook(index, some.tiles[n], some.corners[n], some.ranks[n], some.trees[n])
	cook.flush()
	# Le même tri, bruit sans majorant : la différence est ce que le majorant ajoute.
	var plain := Cook.new()
	var bare := [0]
	plain.counted.connect(func(_f: int, _c: int, n: PackedInt32Array) -> void: bare[0] += n[7] + n[15] + n[23] + n[31])
	if plain.start(cover._beds[0].material, true):
		plain.lay_out(cover._beds, cover._density)
		for some in tested:
			for n in some.tiles.size():
				plain.cook(some.index, some.tiles[n], some.corners[n], some.ranks[n], some.trees[n])
		plain.flush()
	for i in 6:
		await process_frame
	var all := 0
	for counts: PackedInt32Array in _counts.values():
		all += counts[7] + counts[15] + counts[23] + counts[31]
	print("  excedent %s : %d dans la liste, %d sans le majorant du bruit, %.1f Mo d'atlas" % [title, all, bare[0], cook.held / 1e6])
	plain.close()
	for some in tested:
		good = await _check.judge(cook, title, some, texts, sums, _counts) and good
	return good
