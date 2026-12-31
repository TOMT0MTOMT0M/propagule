extends RefCounted
## Décale d'un pas de recentrage tout ce qu'un objet garde comme place dans le monde : le squelette,
## les appuis, les voiles, la caméra. Aucun d'eux n'a été écrit pour changer d'origine.
##
## Une place se reconnaît à sa valeur : au moment d'un recentrage, le joueur est à plus de 768 m de
## l'origine sur l'axe décalé, et tout ce qui le suit est à moins de `NEAR` de lui ; une direction,
## une vitesse ou une place dans le corps sont petites. Un nœud enfant n'est pas parcouru : il suit
## son parent.

const NEAR := 60.0
## Types déclarés qui ne portent jamais de place : inutile de les lire.
const PLAIN: Array[int] = [
	TYPE_BOOL,
	TYPE_INT,
	TYPE_FLOAT,
	TYPE_STRING,
	TYPE_STRING_NAME,
	TYPE_NODE_PATH,
	TYPE_COLOR,
	TYPE_CALLABLE,
	TYPE_PACKED_BYTE_ARRAY,
	TYPE_PACKED_INT32_ARRAY,
	TYPE_PACKED_FLOAT32_ARRAY,
	TYPE_PACKED_STRING_ARRAY,
]
## Ce qui ne porte jamais de place du monde, script par script : le plan et ses mesures au repos,
## des directions, des vitesses, et la toile d'une aile, comptée depuis `origin`. Lus un à un dans
## leur script, jamais devinés : un nom de trop laisserait un membre 1 536 m derrière. Dans le
## doute, ne pas nommer : une propriété absente d'ici est lue, comme avant. Contrôle :
## `rebase_proof.gd`.
const LOCAL := {
	"res://locomotion/creature.gd": [&"plan", &"_look"],
	"res://locomotion/rig.gd": [&"plan", &"_turned", &"_idle_turned"],
	"res://locomotion/flesh.gd": [&"axis", &"_rest_axis"],
	"res://locomotion/soft_flesh.gd":
	[&"_plan", &"lag", &"near", &"far", &"_mass", &"_pace", &"_went"],
	"res://locomotion/wing_pose.gd": [&"_plan"],
	"res://locomotion/veil_rig.gd": [&"_plan"],
	"res://locomotion/veil_cloth.gd":
	[
		&"_plan",
		&"sheet",
		&"ray",
		&"pins",
		&"_aim",
		&"_pull",
		&"_speed",
		&"_at",
		&"_flow",
		&"_rim",
		&"_pin_local",
		&"_seen",
	],
}

## Ce que la piste garde de chaque corps inscrit (`landscape/trail.gd`) : son squelette, que `carry`
## décale déjà, corps par corps ; et des masques d'empreinte, sans aucune place. La lire refaisait
## tout le chemin de chaque bête, une seconde fois.
const CARRIED := {
	"res://landscape/trail.gd": [&"_bodies"],
	"res://landscape/footprints.gd": [&"_known", &"_kinds", &"_drawing"],
}

## Script -> noms des propriétés à lire. Les demander au moteur coûte plus que les lire.
static var _names := {}

var _shift := Vector3.ZERO
var _around := Vector3.ZERO
var _seen := {}


## `shift` est retiré à chaque place proche de `around` (le joueur, avant le décalage).
func _init(shift: Vector3, around: Vector3) -> void:
	_shift = shift
	_around = around


## Un corps entier, posé sur son squelette du pont ou d'ici : seul endroit où il change d'origine.
## Rend le décalage, pour ce qui suit ce corps.
static func carry(body: Node3D, shift: Vector3) -> RefCounted:
	var at: Vector2 = body.motor.position
	var moved := new(shift, Vector3(at.x, 0.0, at.y))
	moved.apply(body)
	# Le pont garde ses propres places (appuis, queue, bouche) et leur ajoute ce qu'on lui donne :
	# signe moins, sinon le corps part à deux pas d'ici.
	body.rig.shift_origin(-shift)
	body.shift_carcass(-shift)
	body.position -= shift
	body.body.shift_to(body.motor.position)
	return moved


func apply(root: Object) -> void:
	if root == null or _seen.has(root.get_instance_id()):
		return
	_seen[root.get_instance_id()] = true
	for title: StringName in _names_of(root):
		var old: Variant = root.get(title)
		var kind := typeof(old)
		if kind == TYPE_OBJECT:
			if _is_open(old):
				apply(old)
		elif kind == TYPE_ARRAY or kind == TYPE_DICTIONARY:
			_walk(old)
		elif kind >= TYPE_VECTOR2:
			var new: Variant = _moved(old)
			if new != old:
				root.set(title, new)


func _names_of(root: Object) -> Array:
	var script: Variant = root.get_script()
	if not _names.has(script):
		var found := []
		var local := left_alone(script)
		for property: Dictionary in root.get_property_list():
			var title := StringName(property.name)
			var ours := int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE
			if ours and not property.type in PLAIN and not title in local:
				found.append(title)
		_names[script] = found
	return _names[script]


## Ce qu'on ne lit pas dans ce script, ni dans ceux dont il hérite.
static func left_alone(script: Script) -> Array:
	var found := []
	while script != null:
		found += LOCAL.get(script.resource_path, [])
		found += CARRIED.get(script.resource_path, [])
		script = script.get_base_script()
	return found


## Un objet de données à nous : ni nœud, ni ressource du moteur.
func _is_open(value: Variant) -> bool:
	return value is RefCounted and not value is Resource and value.get_script() != null


func _walk(list: Variant) -> void:
	if list.is_read_only():
		return
	var keys: Variant = range(list.size()) if list is Array else list.keys()
	for key: Variant in keys:
		var old: Variant = list[key]
		var kind := typeof(old)
		if kind == TYPE_ARRAY or kind == TYPE_DICTIONARY:
			_walk(old)
		elif kind == TYPE_OBJECT:
			if _is_open(old):
				apply(old)
		elif kind >= TYPE_VECTOR2:
			var new: Variant = _moved(old)
			if new != old:
				list[key] = new


func _moved(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2:
			var flat: Vector2 = value
			var there := _is_place(flat.x, flat.y)
			return flat - Vector2(_shift.x, _shift.z) if there else flat
		TYPE_VECTOR3:
			var at: Vector3 = value
			return at - _shift if _is_place(at.x, at.z) else at
		TYPE_VECTOR4:
			var wide: Vector4 = value
			var gone := Vector4(_shift.x, 0.0, _shift.z, 0.0)
			return wide - gone if _is_place(wide.x, wide.z) else wide
		TYPE_TRANSFORM3D:
			var frame: Transform3D = value
			if _is_place(frame.origin.x, frame.origin.z):
				frame.origin -= _shift
			return frame
		TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			for i in value.size():
				value[i] = _moved(value[i])
	return value


func _is_place(x: float, z: float) -> bool:
	return absf(x - _around.x) < NEAR and absf(z - _around.z) < NEAR
