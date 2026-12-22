extends SceneTree
## Range les images sources (voir THIRD_PARTY.md) en textures compressées dans ce dossier.
## Usage : godot --headless --path godot --script res://opening/data/pack.gd -- <dossier>
## `earth.png` : couleur des terres, et en alpha la distance à la côte (0,5 = rivage).

const PICTURES := {
	"earth.png": "earth",
	"ph/aerial_beach_01.jpg": "sand",
	"ph/aerial_rocks_02.jpg": "rock",
	"ph/coast_sand_rocks_02.jpg": "moss",
}


func _initialize() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	for path: String in PICTURES:
		var image := Image.load_from_file(from + "/" + path)
		image.generate_mipmaps()
		image.compress(Image.COMPRESS_S3TC)
		var texture := ImageTexture.create_from_image(image)
		var target := "res://opening/data/%s.res" % PICTURES[path]
		var error := ResourceSaver.save(texture, target, ResourceSaver.FLAG_COMPRESS)
		print("OPENING: %s %s" % [target, error_string(error)])
	quit(0)
