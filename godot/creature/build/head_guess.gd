extends RefCounted
## Yeux et bouche d'un corps dont la peau n'est pas calculée : mêmes règles que
## `creature_mesh::coat` (`placed_eyes`, `mouth`), la peau étant remplacée par les capsules des os.
## Sert au crâne des os seuls ; les valeurs exactes arrivent avec la peau. Peut tourner dans un fil.
## Vaut pour un corps sans tête de `heads.rs`, comme tous ceux du joueur : une telle tête a sa propre
## place pour l'œil et la bouche, que cette ébauche ne suit pas.

const Plan := preload("res://locomotion/body_plan.gd")

const MOUTH := 1
const EYE := 2
const UNDER := 128
## Pièces d'office : `creature_core::part::implied`.
const EYE_ALONG := 0.4
const EYE_ANGLE := 48
const MOUTH_LONG := 0.62
## Regard qui s'ouvre vers l'avant : `GAZE_TILT_PM`. Fente sous la tête : `LOW_MOUTH_PM`.
const GAZE_TILT := Vector3(0.25, 2.5, 7.0)
const LOW_MOUTH := 0.25
const STEPS := 40


## Où une pièce tombe sur son os.
class Seat:
	var bone := 0
	var from := Vector3.ZERO
	var axis := Vector3.BACK
	var up := Vector3.UP
	var way := Vector3.UP
	var radius := 0.01
	## Part de l'os qui reste devant la pièce.
	var ahead := 0.0
	var length := 0.1


## Les pièces de `TrameSim.compose()["parts"]`, ou celles d'office si `parts` n'en dit rien.
static func worn(plan: Plan, parts: Array) -> Array:
	var out := parts.duplicate()
	var said := {}
	for part: Dictionary in parts:
		said[int(part["kind"])] = true
	var head := plan.bones[plan.head]
	if not said.has(MOUTH):
		var size := head.length() * MOUTH_LONG
		out.append({"kind": MOUTH, "place": {"attach": 255, "angle": UNDER}, "size": size})
	if not said.has(EYE):
		var r := lerpf(head.radius_head, head.radius_tail, EYE_ALONG)
		var attach := roundi(head.length() * EYE_ALONG / (head.length() + head.radius_tail) * 255.0)
		(
			out
			. append(
				{
					"kind": EYE,
					"place": {"attach": attach, "angle": EYE_ANGLE},
					"size": r * 0.5,
					"mirrored": true,
				}
			)
		)
	return out


## Comme `take_skin()["eyes"]`, sans `up` ni `forward`.
static func eyes(plan: Plan, parts: Array) -> Array:
	var out: Array = []
	for part: Dictionary in parts:
		if int(part["kind"]) != EYE:
			continue
		var seat := _seat(plan, part)
		var radius := float(part["size"]) * 0.5
		var hit := _surface(plan, seat, radius * 9.6)
		var tilt := pow(float(part["place"]["attach"]) / 255.0, 3.0)
		tilt = GAZE_TILT.x + GAZE_TILT.y * tilt + GAZE_TILT.z * tilt * tilt
		var ahead := Vector3(seat.axis.x, 0.0, seat.axis.z)
		ahead = ahead.normalized() if ahead.length() > 0.001 else Vector3.BACK
		var gaze := (hit[1] + ahead * tilt).normalized()
		var centre := hit[0] - gaze * radius * 0.35
		out.append({"bone": seat.bone, "center": centre, "out": gaze, "radius": radius})
		if part.get("mirrored", false):
			var flip := Vector3(-1.0, 1.0, 1.0)
			out.append(
				{"bone": seat.bone, "center": centre * flip, "out": gaze * flip, "radius": radius}
			)
	return out


## Comme `take_skin()["mouth"]` : z du museau, y de la fente, longueur, pente.
static func mouth(plan: Plan, parts: Array) -> Vector4:
	for part: Dictionary in parts:
		if int(part["kind"]) != MOUTH:
			continue
		var seat := _seat(plan, part)
		var bone := plan.bones[seat.bone]
		var flat := maxf(seat.axis.z, 0.3)
		var slope := -seat.axis.y / flat
		var snout := maxf(bone.tail.z + bone.radius_tail, bone.head.z + bone.radius_head)
		var under := minf(seat.ahead / LOW_MOUTH, 1.0)
		var way := -seat.up if int(part["place"]["angle"]) == UNDER else seat.up
		var lip := seat.from + way * (0.22 + 0.6 * under) * seat.radius
		var front := snout - seat.ahead * seat.length * flat
		return Vector4(front, lip.y - slope * (front - lip.z), float(part["size"]) * flat, slope)
	return Vector4.ZERO


## La pièce dit un segment de recette, pas un os : on prend l'os de l'axe où ses règles retombent
## sur la position donnée.
static func _seat(plan: Plan, part: Dictionary) -> Seat:
	var place: Dictionary = part["place"]
	var positions: PackedVector3Array = part.get("positions", PackedVector3Array())
	if positions.is_empty():
		return _seat_on(plan, plan.head, place)
	var best: Seat
	var least := INF
	for i in plan.bones.size():
		if plan.bones[i].kind != Plan.Kind.AXIS:
			continue
		var seat := _seat_on(plan, i, place)
		var off := positions[0].distance_to(seat.from + seat.way * seat.radius)
		if off < least:
			least = off
			best = seat
	return best


static func _seat_on(plan: Plan, i: int, place: Dictionary) -> Seat:
	var bone := plan.bones[i]
	var seat := Seat.new()
	seat.bone = i
	seat.axis = bone.direction()
	seat.up = Vector3.UP - seat.axis * seat.axis.y
	if seat.up.length() > 0.001:
		seat.up = seat.up.normalized()
	else:
		seat.up = Vector3.FORWARD * signf(seat.axis.y)
	var tip := true
	for other in plan.bones:
		if other.parent == i and other.kind == Plan.Kind.AXIS:
			tip = false
	seat.length = bone.length()
	var reach := seat.length + (bone.radius_tail if tip else 0.0)
	var along := reach * float(place["attach"]) / 255.0
	var s := minf(along / maxf(seat.length, 0.001), 1.0)
	seat.from = bone.head.lerp(bone.tail, s)
	seat.radius = lerpf(bone.radius_head, bone.radius_tail, s)
	seat.ahead = 1.0 - along / maxf(reach, 0.001)
	var over := clampf((along - seat.length) / maxf(bone.radius_tail, 0.001), 0.0, 1.0)
	var angle := float(place["angle"]) / 256.0 * TAU
	var side := seat.up.cross(seat.axis)
	seat.way = (side * sin(angle) + seat.up * cos(angle)) * sqrt(1.0 - over * over)
	seat.way += seat.axis * over
	return seat


## Point et normale de la surface des capsules le plus loin sur le rayon de la pièce.
static func _surface(plan: Plan, seat: Seat, far: float) -> PackedVector3Array:
	var hit := seat.from + seat.way * seat.radius
	var normal := seat.way
	for k in range(STEPS, 0, -1):
		var at := seat.from + seat.way * far * k / STEPS
		for bone in plan.bones:
			if bone.veil != 0:
				continue
			var line := bone.tail - bone.head
			var s := clampf(
				(at - bone.head).dot(line) / maxf(line.length_squared(), 1e-6), 0.0, 1.0
			)
			var off := at - bone.head - line * s
			if off.length() < lerpf(bone.radius_head, bone.radius_tail, s):
				normal = off.normalized() if off.length() > 0.001 else seat.way
				return PackedVector3Array([at, normal])
	return PackedVector3Array([hit, normal])
