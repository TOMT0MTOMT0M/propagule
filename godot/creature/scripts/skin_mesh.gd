extends RefCounted
## Lit un corps cuit par `tools/bake_skin.py` : maillage posé, position de repos (CUSTOM0),
## attributs de peau (CUSTOM1) et repères des yeux.

var mesh: ArrayMesh
var meta: Dictionary
var positions: PackedVector3Array
var normals: PackedVector3Array
var baked: PackedFloat32Array
var indices: PackedInt32Array


static func read(path: String) -> RefCounted:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("SkinMesh: cannot open %s" % path)
		return null
	var result := new()
	var header := file.get_buffer(file.get_32()).get_string_from_utf8()
	result.meta = JSON.parse_string(header)
	var packed := file.get_buffer(file.get_length() - file.get_position())
	result._unpack(packed.decompress(int(result.meta["raw"]), FileAccess.COMPRESSION_DEFLATE))
	return result


func _unpack(raw: PackedByteArray) -> void:
	var count := int(meta["vertices"])
	var block := count * 12
	positions = raw.slice(0, block).to_vector3_array()
	normals = raw.slice(block, block * 2).to_vector3_array()
	var rest := raw.slice(block * 2, block * 3).to_float32_array()
	var after := block * 3 + count * 16
	baked = raw.slice(block * 3, after).to_float32_array()
	indices = raw.slice(after).to_int32_array()

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_CUSTOM1] = baked
	arrays[Mesh.ARRAY_INDEX] = indices
	var format := (
		(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	)
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
