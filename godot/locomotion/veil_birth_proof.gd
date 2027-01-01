extends Node3D
## Naissances d'une même espèce ailée, l'une après l'autre : durée de chaque étape de
## `Creature.setup`, et preuve que la mémoire par espèce rend les mêmes octets que le calcul
## d'origine, recopié ici. Sans affichage :
##   godot --headless --path godot res://locomotion/veil_birth_proof.tscn --fixed-fps 60
## Options (après `--`) : `--seed=1`, `--species=<n>` (faune du monde ; sans elle, la première ailée tirée), `--births=4`.
## Rend « VEIL-BIRTH: PASS » ou « FAIL ». Les durées comparent deux codes, pas deux machines.

const Creature := preload("creature.gd")
const Plan := preload("body_plan.gd")
const Clock := preload("clock.gd")
const Cloth := preload("veil_cloth.gd")
const VeilRig := preload("veil_rig.gd")
const VeilSheet := preload("res://creature/scripts/veil_sheet.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const FAN := 3
## Le joueur et le lieu de naissance d'`open_world.gd` : la taille des espèces en dépend.
const HERO := 4
## Faune sans ailée pour lui : celles des autres corps de départ, plus légers.
const OTHERS: Array[int] = [3, 5, 6]
const HOME := "meltwater_pool"
const ACROSS := VeilSheet.ACROSS
const ALONG := VeilSheet.ALONG

var _seed := 1
var _species := -1
var _births := 4
var _faults := 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var value := int(argument.get_slice("=", 1))
		if argument.begins_with("--seed="):
			_seed = value
		elif argument.begins_with("--species="):
			_species = value
		elif argument.begins_with("--births="):
			_births = value
	# Sans caméra, aucun corps n'est vu : les toiles ne seraient pas résolues.
	Creature.skip_unseen = false
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	var slab := StaticBody3D.new()
	slab.add_child(floor_shape)
	add_child(slab)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var entry := await _entry()
	if entry.is_empty():
		_check(false, "seed %d has a winged species with a body (asked: %d)" % [_seed, _species])
	else:
		print(
			(
				"VEIL-BIRTH: species %d, %s, %.0f kg"
				% [_species, entry["stature"], entry["mass_g"] / 1000.0]
			)
		)
		await _prove("species %d" % _species, entry["recipe"], Looks.species(entry, 0.85))
	await _prove("fan", CreatureBody.sample(FAN), Looks.walker(FAN))
	print("VEIL-BIRTH: %s" % ("PASS" if _faults == 0 else "FAIL (%d)" % _faults))
	get_tree().quit()


## L'espèce telle que le monde ouvert la fait (`open_herds.gd`).
func _entry() -> Dictionary:
	var ground: Object = ClassDB.instantiate("WorldGround")
	ground.call("configure", _seed)
	while not ground.call("is_ready"):
		await get_tree().process_frame
	if _species >= 0:
		return _fauna(ground, HERO).call("body", _species)
	# Le numéro d'une ailée change avec chaque tirage de la faune, et un joueur lourd n'en croise pas : on cherche.
	for hero: int in [HERO] + OTHERS:
		var sim := _fauna(ground, hero)
		var found := {}
		var winged := 0
		var count: int = sim.call("species_count")
		for n in count:
			var entry: Dictionary = sim.call("body", n)
			if entry.is_empty() or not _has_wing(entry["recipe"]):
				continue
			winged += 1
			if found.is_empty():
				found = entry
				_species = n
		print("VEIL-BIRTH: body %d, %d winged species of %d in seed %d" % [hero, winged, count, _seed])
		if not found.is_empty():
			return found
	return {}


func _fauna(ground: Object, hero: int) -> Object:
	var country: Object = ClassDB.instantiate("CountrySim")
	country.call("open", _seed, PackedByteArray(), 1, false)
	var sim: Object = ClassDB.instantiate("HerdSim")
	var recipe := CreatureBody.sample(hero)
	if not sim.call("open", ground, country, HOME, recipe, false, PackedByteArray()):
		print("VEIL-BIRTH: no fauna for body %d" % hero)
	return sim


## Un corps qui porte une membrane (os de voile), lu sur sa recette.
func _has_wing(recipe: PackedByteArray) -> bool:
	var body := CreatureBody.new()
	if not body.load(recipe):
		return false
	var plan: RefCounted = Plan.read(body)
	return plan != null and plan.bones.any(func(bone: Variant) -> bool: return bone.veil != 0)


func _prove(title: String, recipe: PackedByteArray, look: Dictionary) -> void:
	var bodies: Array[Creature] = []
	for n in _births:
		var made := Creature.new()
		made.grow(recipe, look)
		while not made.is_grown():
			await get_tree().process_frame
		Clock.sums.clear()
		Clock.timed = true
		add_child(made)
		var from := Time.get_ticks_usec()
		made.setup(Vector2(n * 6.0, 0.0), 0.0)
		var took := (Time.get_ticks_usec() - from) * 0.001
		Clock.timed = false
		var said := PackedStringArray()
		for stage: StringName in Clock.sums:
			if stage.begins_with("setup."):
				said.append("%s %.1f" % [stage.trim_prefix("setup."), Clock.sums[stage].x * 0.001])
		print("VEIL-BIRTH: %s, birth %d: %.1f ms (%s)" % [title, n + 1, took, ", ".join(said)])
		bodies.append(made)
		await get_tree().process_frame
	# La toile, rayons au sol compris : même empreinte d'un code à l'autre.
	for turn in 40:
		for body in bodies:
			body.advance(1.0 / 60.0)
	print("VEIL-BIRTH: %s, cloth %d" % [title, hash(bodies.map(_texels))])
	for draft: bool in [false, true]:
		_compare("%s, %s" % [title, "draft" if draft else "baked"], recipe, look, draft, bodies[0])
	for body in bodies:
		_same_wing(title, body)
	for body in bodies:
		body.queue_free()
	await get_tree().process_frame


func _texels(body: Creature) -> PackedVector4Array:
	return body._veils.texels()


## Une peau neuve passée au calcul d'origine, puis à `add_bones`, mémoire vide puis pleine.
func _compare(
	title: String, recipe: PackedByteArray, look: Dictionary, draft: bool, body: Creature
) -> void:
	var source := CreatureBody.new()
	source.load(recipe)
	var pattern: Dictionary = look["pattern"].duplicate()
	pattern["draft"] = draft
	source.grow_skin(pattern)
	var skin: Dictionary = source.take_skin()
	var first: int = body.plan.bones.size()
	var wanted := _seated(body, skin, first)
	var before: PackedInt32Array = skin["bones"].duplicate()
	_check(wanted != before, "%s: the wing bones change the skin" % title)
	_bridge(title, body, skin, wanted)
	_shader_bones("%s, before add_bones" % title, skin["bones"], skin["weights"])
	_shader_bones("%s, after add_bones" % title, wanted, skin["weights"])
	_rooms("%s, skin" % title, skin["vertices"], wanted, skin["weights"], skin["muscle"])
	var veils := body.body.veils()
	var bare := PackedVector2Array()
	_rooms("%s, veil" % title, veils["vertices"], veils["bones"], veils["weights"], bare)
	var kept: Variant = (VeilRig as GDScript).get("_kept")
	if kept is Dictionary:
		kept.clear()
	for turn in 3:
		var skeleton := Skeleton3D.new()
		for i in first:
			skeleton.add_bone("os_%d" % i)
		var mine := skin.duplicate()
		mine["bones"] = before.duplicate()
		var from := Time.get_ticks_usec()
		body._veils.add_bones(skeleton, mine)
		var took := (Time.get_ticks_usec() - from) * 0.001
		_check(mine["bones"] == wanted, "%s: pass %d, same bones" % [title, turn + 1])
		print(
			(
				"VEIL-BIRTH: %s, add_bones pass %d: %.1f ms, %d vertices"
				% [title, turn + 1, took, skin["vertices"].size()]
			)
		)
		# Un lecteur qui écrirait dans sa peau ne doit pas toucher la mémoire.
		mine["bones"].fill(0)
		skeleton.free()
	_check(skin["bones"] == before, "%s: the source skin is left alone" % title)


## Le pont appelé directement : un repli ne peut pas passer pour lui. En cas d'écart, dit où.
func _bridge(title: String, body: Creature, skin: Dictionary, wanted: PackedInt32Array) -> void:
	if not ClassDB.class_has_method("CreatureBody", "wing_bones"):
		print("VEIL-BIRTH: %s, path GDSCRIPT (the bridge has no wing_bones)" % title)
		return
	var heads := PackedVector3Array()
	var tails := PackedVector3Array()
	for bone in body.plan.bones:
		heads.append(bone.head)
		tails.append(bone.tail)
	var rays: Array[PackedInt32Array] = []
	var firsts := PackedInt32Array()
	var lengths := PackedFloat32Array()
	for cloth in body._veils.cloths:
		for r in cloth.fold.wing.rays.size():
			firsts.append(heads.size() + rays.size() * (VeilRig.JOINTS.size() - 1))
			rays.append(cloth.fold.wing.rays[r])
			lengths.append(cloth.fold.length[r])
	var from := Time.get_ticks_usec()
	var made: PackedInt32Array = ClassDB.class_call_static(
		"CreatureBody",
		"wing_bones",
		skin["vertices"],
		skin["bones"],
		skin["weights"],
		heads,
		tails,
		rays,
		firsts,
		lengths,
		PackedInt32Array(VeilRig.JOINTS)
	)
	var took := (Time.get_ticks_usec() - from) * 0.001
	_check(made.size() == wanted.size(), "%s: RUST answers, %d values" % [title, made.size()])
	if made.size() != wanted.size():
		return
	var apart := 0
	for slot in wanted.size():
		if made[slot] == wanted[slot]:
			continue
		apart += 1
		if apart <= 40:
			_tell_apart(title, body, skin, slot, wanted[slot], made[slot])
	_check(apart == 0, "%s: RUST differs on %d values" % [title, apart])
	print(
		(
			"VEIL-BIRTH: %s, path RUST, %.2f ms, %d values, %d differ"
			% [title, took, wanted.size(), apart]
		)
	)


## Os et poids donnés au shader de peau : le pont contre la boucle de `living_skin.gd` (`_surface`,
## 26/12/2026), mot pour mot. Comparés à l'octet : `==` confondrait 0 et -0.
func _shader_bones(title: String, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	if not ClassDB.class_has_method("CreatureBody", "shader_bones"):
		_check(false, "%s: shader_bones missing from the bridge" % title)
		return
	var from := Time.get_ticks_usec()
	var held := PackedFloat32Array(Array(bones))
	var pull: PackedFloat32Array = weights.duplicate()
	for k in held.size():
		if held[k] >= 80.0:
			held[k] = 0.0
			pull[k] = 0.0
	var here := (Time.get_ticks_usec() - from) * 0.001
	from = Time.get_ticks_usec()
	var made: Dictionary = ClassDB.class_call_static(
		"CreatureBody", "shader_bones", bones, weights, 80
	)
	var there := (Time.get_ticks_usec() - from) * 0.001
	var same: bool = (
		made["held"].to_byte_array() == held.to_byte_array()
		and made["pull"].to_byte_array() == pull.to_byte_array()
	)
	_check(same, "%s: shader_bones differs" % title)
	print(
		(
			"VEIL-BIRTH: %s, shader_bones RUST %s, %d values, %.1f ms here, %.2f ms there"
			% [title, "same bytes" if same else "DIFFERS", held.size(), here, there]
		)
	)


## Ce que porte chaque os, d'où vient la boîte de tri : le pont contre la boucle de repli, à l'octet.
func _rooms(
	title: String,
	points: PackedVector3Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	muscle: PackedVector2Array
) -> void:
	if not ClassDB.class_has_method("CreatureBody", "bone_room"):
		_check(false, "%s: bone_room missing from the bridge" % title)
		return
	var from := Time.get_ticks_usec()
	var here: Dictionary = LivingSkin._met_here(points, bones, weights, muscle)
	var middle := Time.get_ticks_usec()
	var there: Dictionary = ClassDB.class_call_static(
		"CreatureBody", "bone_room", points, bones, weights, muscle
	)
	var end := Time.get_ticks_usec()
	var same := var_to_bytes(here) == var_to_bytes(there)
	_check(same, "%s: bone_room differs" % title)
	print(
		(
			"VEIL-BIRTH: %s, bone_room RUST %s, %.1f ms here, %.2f ms there"
			% [
				title,
				"same bytes" if same else "DIFFERS",
				(middle - from) * 0.001,
				(end - middle) * 0.001
			]
		)
	)


func _tell_apart(
	title: String, body: Creature, skin: Dictionary, slot: int, wanted: int, made: int
) -> void:
	var bone: int = skin["bones"][slot]
	for cloth in body._veils.cloths:
		for r in cloth.fold.wing.rays.size():
			var chain: PackedInt32Array = cloth.fold.wing.rays[r]
			if bone in chain:
				var point: Vector3 = skin["vertices"][slot / 4]
				var seat := _seat(body, chain, point, cloth.fold.length[r]) * (Cloth.ROWS - 1)
				print(
					(
						"VEIL-BIRTH: %s, vertex %d slot %d bone %d: GDScript %d, Rust %d, seat %.12f"
						% [title, slot / 4, slot % 4, bone, wanted, made, seat]
					)
				)


## Le calcul d'avant la mémoire (`VeilRig.add_bones`, 26/12/2026), mot pour mot.
func _seated(body: Creature, skin: Dictionary, first: int) -> PackedInt32Array:
	var chains := {}
	var base := first
	for cloth in body._veils.cloths:
		for r in cloth.fold.wing.rays.size():
			for i in cloth.fold.wing.rays[r]:
				chains[i] = [base, cloth.fold.wing.rays[r], cloth.fold.length[r]]
			base += VeilRig.JOINTS.size() - 1
	var points: PackedVector3Array = skin["vertices"]
	var bones: PackedInt32Array = skin["bones"].duplicate()
	var weights: PackedFloat32Array = skin["weights"]
	for v in points.size():
		for slot in range(v * 4, v * 4 + 4):
			if weights[slot] <= 0.0 or not chains.has(bones[slot]):
				continue
			var data: Array = chains[bones[slot]]
			var seat := _seat(body, data[1], points[v], data[2]) * (Cloth.ROWS - 1)
			var k := 0
			while k < VeilRig.JOINTS.size() - 2 and seat > VeilRig.JOINTS[k + 1]:
				k += 1
			bones[slot] = data[0] + k
	return bones


func _seat(body: Creature, chain: PackedInt32Array, point: Vector3, length: float) -> float:
	var best := 0.0
	var gap := INF
	var before := 0.0
	for i in chain:
		var bone := body.plan.bones[i]
		var t := clampf((point - bone.head).dot(bone.direction()), 0.0, bone.length())
		var away := point.distance_squared_to(bone.head + bone.direction() * t)
		if away < gap:
			gap = away
			best = before + t
		before += bone.length()
	return best / length


## La grille d'avant la mémoire (`VeilSheet._dress_wings`), comparée à celle que porte la bête.
func _same_wing(title: String, body: Creature) -> void:
	var places := PackedVector3Array()
	var uv := PackedVector2Array()
	var panel := PackedVector2Array()
	var indices := PackedInt32Array()
	var panels := 0
	for cloth in body._veils.cloths:
		for p in cloth.panels:
			var first := places.size()
			var width: float = cloth._width[p * Cloth.ROWS + Cloth.ROWS - 1]
			for r in ALONG + 1:
				for c in ACROSS + 1:
					places.append(Vector3.ZERO)
					uv.append(Vector2(float(c) / ACROSS, float(r) / ALONG))
					panel.append(Vector2(width, panels))
			for r in ALONG:
				for c in ACROSS:
					var at := first + r * (ACROSS + 1) + c
					var under := at + ACROSS + 1
					indices.append_array([at, at + 1, under, at + 1, under + 1, under])
			panels += 1
	var mesh: ArrayMesh = body._sheet._wing.mesh
	_check(mesh.get_surface_count() == 1, "%s: one wing surface" % title)
	var held := mesh.surface_get_arrays(0)
	_check(held[Mesh.ARRAY_VERTEX] == places, "%s: wing places" % title)
	_check(held[Mesh.ARRAY_TEX_UV] == uv, "%s: wing uv" % title)
	_check(held[Mesh.ARRAY_TEX_UV2] == panel, "%s: wing panels" % title)
	_check(held[Mesh.ARRAY_INDEX] == indices, "%s: wing indices" % title)


func _check(good: bool, what: String) -> void:
	if not good:
		_faults += 1
		print("VEIL-BIRTH: WRONG, %s" % what)
