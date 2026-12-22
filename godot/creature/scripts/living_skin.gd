extends MeshInstance3D
## La peau d'une créature qui bouge : maillage pondéré de `creature_mesh`, matière de
## `skin.gdshader`, yeux portés par la tête, duvet qui suit les os. La position de repos reste
## dans CUSTOM0 : écailles et plis sont collés au corps.

const SKIN := preload("res://creature/shaders/skin.gdshader")
const EYE := preload("res://creature/shaders/eye.gdshader")
const DOWN := preload("res://creature/shaders/down.gdshader")
const Organs := preload("res://creature/scripts/organs.gd")
const STRAND_STEPS := 4

## Alerte de 0 à 1 : la voile se dresse, les yeux clignent plus vite ; elle retombe seule.
var alarm := 0.0

var _material := ShaderMaterial.new()
var _organs: Organs


## `data` : `CreatureBody.take_skin()`. `look` : une entrée de `SkinPresets.WALKERS`.
## `plan` (`body_plan.gd`) : sans lui, pas d'organes posés.
func dress(
	data: Dictionary, skeleton: Skeleton3D, look: Dictionary, plan: RefCounted = null
) -> void:
	if data.is_empty():
		push_error("LivingSkin: no surface")
		return
	mesh = _surface(data)
	var binds := skeleton.create_skin_from_rest_transforms()
	_bind(self, binds, skeleton)
	if plan != null:
		_material.set_shader_parameter("joint_reach", plan.hip_height * 0.19)
	_organs = Organs.new()
	skeleton.add_child(_organs)
	_organs.setup(data, skeleton, binds)
	_material.shader = SKIN
	for key: String in look["skin"]:
		_material.set_shader_parameter(key, look["skin"][key])
	_material.set_shader_parameter("mouth", data["mouth"])
	_material.set_shader_parameter("nostril", data["nostril"])
	var eyes: Array = data["eyes"]
	if not eyes.is_empty():
		_material.set_shader_parameter("eye_rest", eyes[0]["center"])
		_material.set_shader_parameter("eye_radius", eyes[0]["radius"])
		_add_eyes(eyes, int(data["head"]), skeleton, look)
	material_override = _material
	if plan != null and look.has("organs"):
		_organs.grow(look["organs"], data, plan)
	elif plan != null and look.has("heritage"):
		_organs.grow_heritage(look["heritage"], data, plan)
	if look["down"] > 0:
		var down := MeshInstance3D.new()
		down.mesh = _down(data, look["down"], look["down_length"])
		down.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fluff := ShaderMaterial.new()
		fluff.shader = DOWN
		fluff.set_shader_parameter("root_color", look["down_root"])
		fluff.set_shader_parameter("tip_color", look["down_tip"])
		down.material_override = fluff
		skeleton.add_child(down)
		_bind(down, binds, skeleton)


## Souffle en mètres, tonus de 0 à 1 par os.
func live(breath: float, tone: PackedFloat32Array) -> void:
	_material.set_shader_parameter("breath", breath)
	_material.set_shader_parameter("tone", tone)


## Retard des chairs et flexion des articulations, os par os (`locomotion/soft_flesh.gd`).
func wobble(lag: PackedVector4Array, near: PackedVector4Array, far: PackedVector4Array) -> void:
	_material.set_shader_parameter("lag", lag)
	_material.set_shader_parameter("joint_near", near)
	_material.set_shader_parameter("joint_far", far)


## Les organes vivent à part : effort de 0 à 1, phase du souffle, vitesse du corps.
## `nape` : vitesse vraie de la tête, avec ses secousses ; `wind` : le vent.
func stir(
	delta: float, effort: float, phase: float, drift: Vector3, nape := Vector3.ZERO,
	wind := Vector3.ZERO
) -> void:
	alarm = move_toward(alarm, 0.0, delta * 0.35)
	_organs.live(delta, effort, phase, alarm, drift, nape, wind)


## Force des lueurs du corps, de 0 à 1.
func vigor(value: float) -> void:
	_organs.vigor(value)


func call_out() -> void:
	alarm = 1.0
	_organs.call_out()


func startle(amount: float) -> void:
	alarm = maxf(alarm, amount)


func _bind(node: MeshInstance3D, binds: Skin, skeleton: Skeleton3D) -> void:
	node.skin = binds
	node.skeleton = node.get_path_to(skeleton)
	node.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))


func _surface(data: Dictionary) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = data["life"]
	arrays[Mesh.ARRAY_TEX_UV2] = data["muscle"]
	arrays[Mesh.ARRAY_CUSTOM0] = data["rest"]
	arrays[Mesh.ARRAY_CUSTOM1] = data["coat"]
	# Les os et leurs poids, lisibles par le shader ; les os de rendu des voiles ne tremblent pas.
	var held := PackedFloat32Array(Array(data["bones"]))
	var pull: PackedFloat32Array = data["weights"].duplicate()
	for k in held.size():
		if held[k] >= 80.0:
			held[k] = 0.0
			pull[k] = 0.0
	arrays[Mesh.ARRAY_CUSTOM2] = held
	arrays[Mesh.ARRAY_CUSTOM3] = pull
	arrays[Mesh.ARRAY_BONES] = data["bones"]
	arrays[Mesh.ARRAY_WEIGHTS] = data["weights"]
	arrays[Mesh.ARRAY_INDEX] = data["indices"]
	var format := (
		(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
	)
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return surface


func _add_eyes(eyes: Array, head: int, _skeleton: Skeleton3D, look: Dictionary) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 32
	ball.rings = 16
	for eye: Dictionary in eyes:
		# Le regard part un peu vers l'avant.
		var out: Vector3 = (eye["out"] + eye["forward"] * 0.18).normalized()
		var r := float(eye["radius"])
		_eyeball(
			ball,
			head,
			eye["center"],
			out,
			eye["up"],
			r * look.get("eye_scale", 1.0),
			look,
			look["eye"]
		)
		# Yeux en plus : [vers l'arrière, vers le haut, taille], en rayons de l'œil principal.
		for more: Array in look.get("more_eyes", []):
			var guess: Vector3 = (
				eye["center"] - eye["forward"] * r * more[0] + eye["up"] * r * more[1]
			)
			var i := _organs.nearest(guess + out * r * 0.5)
			var size: float = r * more[2]
			var normal := _organs.normal(i)
			_eyeball(
				ball,
				head,
				_organs.point(i) - normal * size * 0.45,
				normal,
				eye["up"],
				size,
				look,
				look.get("more_eye", look["eye"])
			)


func _eyeball(
	ball: Mesh,
	head: int,
	center: Vector3,
	out: Vector3,
	up: Vector3,
	radius: float,
	look: Dictionary,
	colors: Dictionary
) -> void:
	var iris := ShaderMaterial.new()
	iris.shader = EYE
	for key: String in colors:
		iris.set_shader_parameter(key, colors[key])
	var lid: Color = look["skin"].get("color_base", Color(0.12, 0.09, 0.07))
	iris.set_shader_parameter("lid_color", lid)
	var side := up.cross(out).normalized()
	var turn := Basis(side, out.cross(side), out).scaled(Vector3.ONE * radius)
	var node := MeshInstance3D.new()
	node.mesh = ball
	node.material_override = iris
	_organs.pin(node, head, Transform3D(turn, center))
	_organs.eye(iris)


## Duvet clairsemé, plus dense sur le dos et la nuque. Chaque brin est un ruban sans largeur,
## pondéré comme la peau où il pousse ; `down.gdshader` l'ouvre face à la caméra.
func _down(data: Dictionary, count: int, longest: float) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var points: PackedVector3Array = data["vertices"]
	var normals: PackedVector3Array = data["normals"]
	var coat: PackedFloat32Array = data["coat"]
	var skin_bones: PackedInt32Array = data["bones"]
	var skin_weights: PackedFloat32Array = data["weights"]
	var triangles: PackedInt32Array = data["indices"]
	var place := PackedVector3Array()
	var along := PackedVector3Array()
	var uv := PackedVector2Array()
	var tint := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var sweep := Vector3(0.0, -0.35, -1.0)
	var grown := 0
	for attempt in count * 8:
		if grown >= count:
			break
		var t := random.randi_range(0, triangles.size() / 3 - 1) * 3
		var a := triangles[t]
		var dorsal := coat[a * 4 + 1]
		# Ni sous le ventre, ni sur les pieds et le museau, trop minces.
		var bare := smoothstep(0.45, 0.62, coat[a * 4 + 2])
		if random.randf() > (0.03 + 0.97 * smoothstep(0.62, 1.0, dorsal)) * (1.0 - bare):
			continue
		var root := points[a].lerp(points[triangles[t + 1]], random.randf())
		root = root.lerp(points[triangles[t + 2]], random.randf() * 0.5)
		var jitter := Vector3(random.randfn(), random.randfn(), random.randfn()) * 0.28
		var up := (normals[a] + sweep * 0.35 + jitter).normalized()
		var lean := sweep - up * sweep.dot(up)
		if lean.length() < 0.01:
			continue
		lean = lean.normalized()
		var length := longest * lerpf(0.25, 1.0, pow(random.randf(), 2.0)) * lerpf(0.5, 1.1, dorsal)
		root -= normals[a] * 0.004
		var first := place.size()
		var tone := random.randf()
		for k in STRAND_STEPS + 1:
			var s := float(k) / STRAND_STEPS
			for side in 2:
				place.append(root + (up * s + lean * s * s * 0.55) * length)
				along.append((up + lean * s * 1.1).normalized())
				uv.append(Vector2(side, s))
				tint.append(Vector2(tone, 0.0))
				bones.append_array(skin_bones.slice(a * 4, a * 4 + 4))
				weights.append_array(skin_weights.slice(a * 4, a * 4 + 4))
			if k < STRAND_STEPS:
				var at := first + k * 2
				indices.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2])
		grown += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = place
	arrays[Mesh.ARRAY_NORMAL] = along
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = tint
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var fluff := ArrayMesh.new()
	fluff.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return fluff
