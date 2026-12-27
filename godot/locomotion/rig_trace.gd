extends RefCounted
## Enregistreur de la pose : tout ce que `rig.gd` lit du monde (mouvement, rayons au sol, regard,
## tirages) et la pose qu'il rend, image par image, dans un fichier binaire. Sert de référence pour
## porter la pose en Rust sans changer un mouvement : le portage rejoue les entrées et doit rendre
## les mêmes os. Éteint sauf `--trace=dossier` sur les bancs.
##
## Format, petit-boutiste : une suite d'enregistrements `[u8 genre][u32 nombre][valeurs]`. Les
## valeurs sont des `f64`, sauf pour le genre `S` (pose rendue) où ce sont des `f32`.
##   R  octets de la recette (un par valeur)
##   H  capacités et réglages du mouvement, dans l'ordre de `HEADER`
##   B  par os : parent, puis repos (origine, puis base x, y, z), 13 valeurs
##   K  chairs : nombre d'os, puis par os `square`, `thick`, `taper`, axe au repos (6 valeurs)
##   Z  pose remise à zéro (`setup` ou `move_to`) : même contenu que M, pas de temps nul
##   M  début d'image : pas de temps, mouvement dans l'ordre de `MOTION`, cible du regard (xyz),
##      bouche : place au repos (xyz), os (-1 : la tête), cible (xyz), poids, écarte les pattes
##      avant (0 ou 1), pas du repas (x, z, m/s) ; cou relevé du nageur (rad)
##   C  rayon au sol : départ, arrivée, touché (0 ou 1), point, normale (13 valeurs)
##   W  tirage du regard : pause, coup d'œil x, y (3 valeurs)
##   S  fin d'image : par os, pose rendue (origine, puis base x, y, z), 12 valeurs

const Motor := preload("motor.gd")
const Plan := preload("body_plan.gd")
const Flesh := preload("flesh.gd")
const HEADER: Array[StringName] = [
	&"walk_speed",
	&"run_from",
	&"gallop_from",
	&"cruise_speed",
	&"top_speed",
	&"jump_speed",
	&"mass",
	&"dive_speed",
	&"draft",
]
const MOTION: Array[StringName] = [
	&"heading",
	&"speed",
	&"turn_rate",
	&"acceleration",
	&"air",
	&"height",
	&"rise",
	&"floor_height",
	&"coil",
	&"breath",
	&"winded",
	&"swimming",
	&"flying",
	&"bank",
	&"pitch",
	&"airspeed",
	&"stall",
	&"flap",
	&"beat",
	&"tuck",
	&"brake",
	&"load",
	&"altitude",
	&"under",
	&"lungs",
	&"stumble",
]
const FLIGHTS := ["None", "Glide", "Burst", "Flap", "Hover"]

var _file: FileAccess


func open(path: String) -> bool:
	_file = FileAccess.open(path, FileAccess.WRITE)
	return _file != null


func put(kind: String, values: PackedFloat64Array) -> void:
	_file.store_8(kind.unicode_at(0))
	_file.store_32(values.size())
	for value in values:
		_file.store_double(value)


func head(recipe: PackedByteArray, plan: Plan, motor: Motor, flesh: Flesh) -> void:
	var bytes := PackedFloat64Array()
	for byte in recipe:
		bytes.append(byte)
	put("R", bytes)
	var able := PackedFloat64Array()
	for field in HEADER:
		able.append(motor.get(field))
	able.append(FLIGHTS.find(motor.flight))
	able.append(1.0 if motor.swim_mode == "Paddle" else 0.0)
	put("H", able)
	var bones := PackedFloat64Array()
	for bone in plan.bones:
		bones.append(bone.parent)
		_add_frame(bones, bone.rest)
	put("B", bones)
	var soft := PackedFloat64Array([flesh.count])
	for i in flesh.count:
		soft.append_array([flesh.square[i], flesh.thick[i], flesh.taper[i]])
		_add_point(soft, flesh._rest_axis[i])
	put("K", soft)


func motion(
	kind: String, motor: Motor, delta: float, look: Vector3, mouth: PackedFloat64Array
) -> void:
	var values := PackedFloat64Array([delta, motor.position.x, motor.position.y])
	for field in MOTION:
		values.append(float(motor.get(field)))
	_add_point(values, look)
	values.append_array(mouth)
	values.append(motor.crest)
	put(kind, values)


func cast(from: Vector3, to: Vector3, hit: Dictionary) -> void:
	var values := PackedFloat64Array()
	_add_point(values, from)
	_add_point(values, to)
	values.append(0.0 if hit.is_empty() else 1.0)
	_add_point(values, hit.get("position", Vector3.ZERO))
	_add_point(values, hit.get("normal", Vector3.ZERO))
	put("C", values)


func shown(pose: Array[Transform3D]) -> void:
	_file.store_8("S".unicode_at(0))
	_file.store_32(pose.size() * 12)
	for bone in pose:
		for point: Vector3 in [bone.origin, bone.basis.x, bone.basis.y, bone.basis.z]:
			_file.store_float(point.x)
			_file.store_float(point.y)
			_file.store_float(point.z)


func _add_point(values: PackedFloat64Array, point: Vector3) -> void:
	values.append_array([point.x, point.y, point.z])


func _add_frame(values: PackedFloat64Array, frame: Transform3D) -> void:
	for point: Vector3 in [frame.origin, frame.basis.x, frame.basis.y, frame.basis.z]:
		_add_point(values, point)
