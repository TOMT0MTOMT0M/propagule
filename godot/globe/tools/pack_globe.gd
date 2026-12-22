extends SceneTree
## Range les images brutes de `bake_globe.py` dans `res://globe/data/`.
## Usage : godot --headless --path godot --script res://globe/tools/pack_globe.gd -- <dossier>

const OUT := "res://globe/data/"
const LOSSY := PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY
const LOSSLESS := PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS


func _initialize() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	_picture(from + "/color.rgba", Vector2i(5400, 2700), Image.FORMAT_RGBA8, LOSSY, "color")
	_picture(from + "/masks.rgba", Vector2i(2048, 1024), Image.FORMAT_RGBA8, LOSSLESS, "masks")
	_picture(from + "/clouds.r8", Vector2i(4096, 2048), Image.FORMAT_L8, LOSSY, "clouds")
	var bytes := FileAccess.get_file_as_bytes(from + "/height.rh")
	var height := Image.create_from_data(5400, 2700, false, Image.FORMAT_RH, bytes)
	# Sans mipmaps, pour alléger le dépôt : `globe_proof.gd` les calcule au chargement.
	_save(height, "height")
	quit(0)


func _picture(path: String, size: Vector2i, format: Image.Format, mode: int, title: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.create_from_data(size.x, size.y, false, format, bytes)
	image.generate_mipmaps()
	var packed := PortableCompressedTexture2D.new()
	packed.keep_compressed_buffer = true
	packed.create_from_image(image, mode, false, 0.86)
	_save(packed, title)


func _save(texture: Resource, title: String) -> void:
	var error := ResourceSaver.save(texture, OUT + title + ".res", ResourceSaver.FLAG_COMPRESS)
	print("GLOBE: %s %s" % [title, error_string(error)])
