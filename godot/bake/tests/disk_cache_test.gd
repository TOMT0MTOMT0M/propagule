extends SceneTree
## Test du cache disque, dans user://cache/disk_cache_test/ (nettoyé à la fin).
## godot --headless --path godot -s res://bake/tests/disk_cache_test.gd

# preload plutôt que class_name : le test tourne sans import préalable du projet.
const Cache := preload("res://bake/disk_cache.gd")
const SUBDIR := "disk_cache_test"

var _failures := PackedStringArray()
var _root := Cache.ROOT + SUBDIR + "/"


func _init() -> void:
	Cache.set_test_subdir(SUBDIR)
	Cache.clear()
	_test_keys()
	_test_bytes()
	_test_image_and_var()
	_test_invalid_files()
	_test_tmp()
	_test_sites()
	_test_thread()
	_test_large()
	_test_clear()
	DirAccess.remove_absolute(_root)
	Cache.set_test_subdir("")
	if _failures.is_empty():
		print("DISK_CACHE: PASS")
	else:
		print("DISK_CACHE: FAIL %s" % ", ".join(_failures))
	quit(0 if _failures.is_empty() else 1)


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failures.append(reason)


func _sample(size: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(size)
	for i in size:
		bytes[i] = (i * 31 + i / 251) % 256
	return bytes


func _test_keys() -> void:
	var a := Cache.key("terrain", [{"x": 1, "y": 2.5}, &"seed"], 3)
	var b := Cache.key("terrain", [{"y": 2.5, "x": 1}, "seed"], 3)
	_check(a == b, "key depends on dictionary order or StringName")
	_check(a.begins_with("terrain/") and a.ends_with(".bin"), "key layout")
	_check(a != Cache.key("terrain", [{"x": 1, "y": 2.5}, "seed"], 4), "key ignores version")
	var sited := Cache.key("terrain", [1], 1, "shore")
	_check(sited.begins_with("terrain/shore/"), "site folder")
	var escaped := Cache.key("../a", [], 1, "..").split("/")
	_check(escaped.size() == 3 and not escaped.has(".."), "key escapes the cache")


func _test_bytes() -> void:
	var path := Cache.key("bytes", [1], 1)
	var data := _sample(10000)
	_check(not Cache.has(path), "has before store")
	_check(Cache.load_bytes(path).is_empty(), "load of a missing file")
	_check(Cache.store_bytes(path, data), "store bytes")
	_check(Cache.has(path), "has after store")
	_check(Cache.load_bytes(path) == data, "bytes round trip")
	_check(Cache.load_bytes(_root + path) == data, "full path round trip")
	var other := _sample(500)
	_check(Cache.store_bytes(path, other) and Cache.load_bytes(path) == other, "overwrite")
	_check(Cache.store_bytes(path, data, true), "store compressed")
	_check(Cache.load_bytes(path) == data, "compressed round trip")
	_check(Cache.size_bytes() > 32 and Cache.size_bytes() < data.size(), "size_bytes")
	_check(not Cache.store_bytes("user://disk_cache_outside.bin", data), "outside path accepted")
	_check(not Cache.store_bytes("../disk_cache_outside.bin", data), "parent path accepted")


func _test_image_and_var() -> void:
	var image := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.4, 0.6, 0.8))
	image.set_pixel(3, 5, Color.RED)
	image.generate_mipmaps()
	var path := Cache.key("image", [1], 1)
	_check(Cache.store_image(path, image), "store image")
	var back := Cache.load_image(path)
	_check(
		(
			back != null
			and back.get_format() == image.get_format()
			and back.get_size() == image.get_size()
			and back.has_mipmaps()
			and back.get_data() == image.get_data()
		),
		"image round trip"
	)
	var value := {"a": [1, 2.5, Vector3(1, 2, 3)], &"b": PackedFloat32Array([0.5]), "c": "text"}
	var var_path := Cache.key("var", [1], 1)
	_check(Cache.store_var(var_path, value), "store var")
	_check(Cache.load_var(var_path) == value, "var round trip")
	_check(Cache.load_var(Cache.key("var", [2], 1), 7) == 7, "var fallback")


func _corrupt(path: String, content: PackedByteArray) -> void:
	var file := FileAccess.open(_root + path, FileAccess.WRITE)
	file.store_buffer(content)
	file.close()


func _test_invalid_files() -> void:
	var path := Cache.key("broken", [1], 1)
	Cache.store_bytes(path, _sample(1000))
	var whole := FileAccess.get_file_as_bytes(_root + path)

	_corrupt(path, whole.slice(0, whole.size() - 10))
	_check(not Cache.has(path), "truncated file accepted by has")
	_check(not FileAccess.file_exists(_root + path), "truncated file kept")

	_corrupt(path, whole.slice(0, 7))
	_check(Cache.load_bytes(path).is_empty(), "short header accepted")

	var flipped := whole.duplicate()
	flipped[100] = flipped[100] ^ 1
	_corrupt(path, flipped)
	_check(Cache.load_bytes(path).is_empty(), "bad checksum accepted")
	_check(not FileAccess.file_exists(_root + path), "bad checksum file kept")


func _test_tmp() -> void:
	var path := Cache.key("tmp", [1], 1)
	Cache.store_bytes(path, _sample(10))
	_corrupt(path + ".123.tmp", _sample(10))
	Cache.purge_tmp()
	_check(not FileAccess.file_exists(_root + path + ".123.tmp"), "tmp not purged")
	_check(Cache.has(path), "purge_tmp removed an entry")


func _test_sites() -> void:
	var paths := {}
	for site: String in ["a", "b", "c", "d", "e"]:
		paths[site] = Cache.key("terrain", [site], 1, site)
		Cache.store_bytes(paths[site], _sample(10))
		OS.delay_msec(20)
	var second := Cache.key("river", ["a"], 1, "a")
	Cache.store_bytes(second, _sample(10))
	OS.delay_msec(20)
	# La lecture rafraîchit le site : b redevient récent.
	Cache.load_bytes(paths["b"])
	Cache.keep_sites(3)
	for site: String in ["a", "b", "e"]:
		_check(Cache.has(paths[site]), "recent site %s removed" % site)
	for site: String in ["c", "d"]:
		_check(not Cache.has(paths[site]), "old site %s kept" % site)
		_check(not DirAccess.dir_exists_absolute(_root + "terrain/" + site), "folder %s" % site)
	_check(Cache.has(second), "second subject of a kept site removed")
	_check(Cache.has(Cache.key("bytes", [1], 1)), "keep_sites removed a site-less entry")


func _test_thread() -> void:
	var results := [false, false, false, false]
	var work := func(i: int) -> void:
		var path := Cache.key("thread", [i], 1, "shore")
		var data := _sample(2000 + i)
		results[i] = Cache.store_bytes(path, data) and Cache.load_bytes(path) == data
	var group := WorkerThreadPool.add_group_task(work, results.size())
	WorkerThreadPool.wait_for_group_task_completion(group)
	_check(not results.has(false), "round trip on worker threads")


# 64 Mo : la taille d'un terrain. Temps affichés pour information.
func _test_large() -> void:
	var data := PackedByteArray()
	data.resize(64 * 1024 * 1024)
	data.fill(7)
	var path := Cache.key("large", [1], 1)
	var start := Time.get_ticks_msec()
	_check(Cache.store_bytes(path, data), "store 64 MiB")
	var stored := Time.get_ticks_msec()
	_check(Cache.load_bytes(path).size() == data.size(), "load 64 MiB")
	var loaded := Time.get_ticks_msec()
	print("64 MiB: store %d ms, load %d ms" % [stored - start, loaded - stored])


func _test_clear() -> void:
	var outside := "user://disk_cache_test_keep.txt"
	var file := FileAccess.open(outside, FileAccess.WRITE)
	file.store_string("keep")
	file.close()
	Cache.clear()
	_check(Cache.size_bytes() == 0, "clear left files")
	_check(FileAccess.file_exists(outside), "clear removed a file outside the cache")
	DirAccess.remove_absolute(outside)
