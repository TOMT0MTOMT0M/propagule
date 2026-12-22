extends Node3D
## Une créature à l'écran : la simulation tenue par `motor.gd`, la pose calculée par `rig.gd`,
## écrite dans un vrai `Skeleton3D` et portée par une peau pondérée.

const Plan := preload("body_plan.gd")
const Motor := preload("motor.gd")
const Rig := preload("rig.gd")
const Hide := preload("skin.gd")
const HIDE := preload("shaders/hide.gdshader")

var plan: Plan
var motor := Motor.new()
var rig := Rig.new()
var wish := Vector2.ZERO
var wish_speed := 0.0

var _skeleton := Skeleton3D.new()
var _body := MeshInstance3D.new()
var _breath := 0.0
var _hide_material := ShaderMaterial.new()
var _tone := PackedFloat32Array()


func setup(body: Plan, at: Vector2, heading: float) -> void:
	plan = body
	motor.position = at
	motor.heading = heading
	motor.agility = 1.0 / pow(plan.hip_height, 0.5)
	rig.setup(plan, motor, get_world_3d().direct_space_state)
	motor.top_speed = rig.gait.speed_at([2.0, 3.0, 1.6][mini(plan.girdles.size(), 3) - 1])
	motor.jump_speed = sqrt(2.0 * 9.81 * 0.75 * plan.hip_height)
	motor.coil_time = 0.24 * sqrt(plan.hip_height)
	_build_skeleton()
	_build_skin()
	_write_pose()


func walk_speed() -> float:
	return rig.gait.speed_at(0.16)


func advance(delta: float) -> void:
	motor.floor_height = _floor_under(motor.position)
	motor.advance(wish, wish_speed, delta)
	rig.advance(motor, delta)
	# Le souffle s'accélère avec l'effort.
	_breath += delta * lerpf(1.6, 7.0, clampf(motor.speed / motor.top_speed, 0.0, 1.0))
	_body.set_instance_shader_parameter("breath", sin(_breath) * 0.010 * plan.hip_height)
	for i in mini(rig.drive.tone.size(), 64):
		_tone[i] = rig.drive.tone[i]
	_hide_material.set_shader_parameter("tone", _tone)
	_write_pose()


## Le sol que la simulation connaît sous le corps ; elle en a besoin pour finir un saut.
func _floor_under(at: Vector2) -> float:
	var top := rig.pose[0].origin.y + plan.hip_height
	var from := Vector3(at.x, top, at.y)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else motor.floor_height


func eye_point() -> Vector3:
	return rig.pose[plan.head].origin


func _build_skeleton() -> void:
	add_child(_skeleton)
	for i in plan.bones.size():
		var bone := plan.bones[i]
		_skeleton.add_bone("os_%d" % i)
		var local := bone.rest
		if bone.parent >= 0:
			_skeleton.set_bone_parent(i, bone.parent)
			local = plan.bones[bone.parent].rest.affine_inverse() * bone.rest
		_skeleton.set_bone_rest(i, local)


func _build_skin() -> void:
	_body.mesh = Hide.build(plan)
	_body.skin = _skeleton.create_skin_from_rest_transforms()
	_tone.resize(64)
	_hide_material.shader = HIDE
	_hide_material.set_shader_parameter("back", plan.tint_back)
	_hide_material.set_shader_parameter("belly", plan.tint_belly)
	_hide_material.set_shader_parameter("mark", plan.tint_mark)
	_body.mesh.surface_set_material(0, _hide_material)
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.015, 0.011, 0.008)
	eye.roughness = 0.08
	_body.mesh.surface_set_material(1, eye)
	_body.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	_skeleton.add_child(_body)
	_body.skeleton = _body.get_path_to(_skeleton)


func _write_pose() -> void:
	var at := Vector3(motor.position.x, rig.pose[0].origin.y - 1.0, motor.position.y)
	position = at
	var inverses: Array[Transform3D] = []
	for i in plan.bones.size():
		var whole := rig.shown[i]
		whole.origin -= at
		inverses.append(whole.affine_inverse())
		var parent := plan.bones[i].parent
		var local := whole if parent < 0 else inverses[parent] * whole
		_skeleton.set_bone_pose_position(i, local.origin)
		_skeleton.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
