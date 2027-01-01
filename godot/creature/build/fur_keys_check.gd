extends SceneTree
## Contrôle du semis du poil, sans fenêtre et sans le pont :
## `godot --headless --path godot --script res://creature/build/fur_keys_check.gd`
## Le semis se fait dans un fil, sur une copie : une donnée que `Fur.sow` lit et que la peau ne lui
## transmet pas se perd, et deux corps qui n'en diffèrent que par elle se partagent le même poil.
## Rend `FURKEYS: PASS` quand :
## - `Fur.SOWN` est exactement ce que le semis lit, et qu'il ne le lit que par `data["clé"]` ;
## - chaque donnée de `Fur.SOWN` (sauf `life`) sépare deux corps, et une clé absente prend son
##   défaut ;
## - la fente courbe reste nue, et la peau qu'une fente droite aurait rasée porte son poil.

const Fur := preload("res://creature/scripts/fur.gd")
const Skin := preload("res://creature/scripts/living_skin.gd")
const SOURCE := "res://creature/scripts/fur.gd"
## Ne sème pas : elle colore la matière, sur le fil principal.
const NOT_SOWING := "tint"

var _wrong: Array[String] = []


func _initialize() -> void:
	_reads()
	_shares()
	_slit()
	while not Skin.down_ready():
		await process_frame
	print("FURKEYS: %s" % ("PASS" if _wrong.is_empty() else "FAIL " + ", ".join(_wrong)))
	quit(0 if _wrong.is_empty() else 1)


func _reads() -> void:
	var direct := RegEx.create_from_string('\\bdata\\["(\\w+)"\\]')
	var other := RegEx.create_from_string('\\bdata(\\.|\\[[^"])')
	var read := {}
	for body: String in FileAccess.get_file_as_string(SOURCE).split("\nstatic func "):
		var title := body.get_slice("(", 0)
		if title == NOT_SOWING or not body.get_slice(") ->", 0).contains("data: Dictionary"):
			continue
		for line: String in body.split("\n"):
			if line.begins_with("#"):
				continue
			if other.search(line) != null:
				_wrong.append("%s reads « %s »" % [title, line.strip_edges()])
			for found: RegExMatch in direct.search_all(line):
				read[found.get_string(1)] = true
	for key: String in read:
		if not Fur.SOWN.has(key):
			_wrong.append("%s is read and not handed over" % key)
	for key: String in Fur.SOWN:
		if not read.has(key):
			_wrong.append("%s is never read" % key)


func _shares() -> void:
	var holder := Node.new()
	var map := Fur.regions(null)
	# Les données facultatives prennent leur défaut : une clé neuve est essayée sans toucher à l'essai.
	var plain := _skin()
	for key: String in Fur.SOWN:
		if not plain.has(key):
			plain[key] = Fur.SOWN[key]
	var own: Dictionary = Skin.call("_plant", holder, plain, map, 0.03, {})
	for key: String in Fur.SOWN:
		var other := plain.duplicate()
		other[key] = _altered(plain[key])
		var job: Dictionary = Skin.call("_plant", holder, other, map, 0.03, {})
		if is_same(job, own) != (key == "life"):
			_wrong.append("%s does not part two bodies" % key)
	# Le partage garde seize peaux : le corps nu de ses clés facultatives se compare à un jumeau frais.
	own = Skin.call("_plant", holder, plain, map, 0.03, {})
	if not is_same(Skin.call("_plant", holder, _skin(), map, 0.03, {}), own):
		_wrong.append("a missing key does not take its default")
	holder.free()


func _slit() -> void:
	# Une fente de 20 cm qui descend de 2 cm en son milieu.
	var mouth := Vector4(1.0, 0.5, 0.2, 0.0)
	var smile := Vector2(0.1, 1.0)
	var none := Vector4.ZERO
	if Fur.call("_is_open", Vector3(0.0, 0.48, 0.9), [], mouth, smile, none):
		_wrong.append("fur grows in the slit")
	if not Fur.call("_is_open", Vector3(0.0, 0.5, 0.9), [], mouth, smile, none):
		_wrong.append("the straight slit is still shaved")


## Un seul sommet, aucun triangle : rien ne pousse, seul le partage est regardé.
func _skin() -> Dictionary:
	return {
		"vertices": PackedVector3Array([Vector3.ZERO]),
		"normals": PackedVector3Array([Vector3.UP]),
		"indices": PackedInt32Array(),
		"coat": PackedFloat32Array([0.5, 0.5, 0.0, 0.5]),
		"life": PackedVector2Array([Vector2.ZERO]),
		"muscle": PackedVector2Array([Vector2.ZERO]),
		"bones": PackedInt32Array([0, 0, 0, 0]),
		"weights": PackedFloat32Array([1.0, 0.0, 0.0, 0.0]),
		"eyes": [],
		"mouth": Vector4(1.0, 0.5, 0.2, 0.0),
		"nostril": Vector4.ZERO,
	}


## La même donnée, d'une autre valeur ; une clé neuve d'un type absent d'ici fait échouer l'essai.
func _altered(value: Variant) -> Variant:
	var other := {
		TYPE_PACKED_VECTOR3_ARRAY: PackedVector3Array([Vector3.ONE]),
		TYPE_PACKED_VECTOR2_ARRAY: PackedVector2Array([Vector2.ONE]),
		TYPE_PACKED_FLOAT32_ARRAY: PackedFloat32Array([0.25, 0.25, 0.25, 0.25]),
		TYPE_PACKED_INT32_ARRAY: PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
		TYPE_ARRAY: [{"center": Vector3.ONE, "radius": 0.1}],
		TYPE_VECTOR2: Vector2(0.1, 0.5),
		TYPE_VECTOR3: Vector3(0.1, 0.5, 0.2),
		TYPE_VECTOR4: Vector4(0.9, 0.4, 0.1, 0.1),
	}
	return other.get(typeof(value), value)
