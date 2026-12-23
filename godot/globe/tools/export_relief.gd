extends SceneTree
## Tire du relief du globe la donnée d'entrée de `core_sim::planet`.
## Usage : godot --headless --path godot --script res://globe/tools/export_relief.gd -- <sortie.bin>
##
## Source : `res://globe/data/height.res` (ETOPO1, 5 400 x 2 700, mètres réels).
## Sortie : 1 344 x 672 entiers signés de 16 bits, petit-boutiste, mètres réels, sans en-tête.
## Origine : coin nord-ouest (longitude -180°, latitude +90°). Ligne par ligne, d'ouest en est,
## puis du nord au sud. Chaque case est la moyenne d'aire de la source, calculée en entiers.
## Le niveau de la mer de l'an 6200 (+9 m, `SEA` de `bake_globe.py`) n'est pas retiré ici.

const SOURCE := "res://globe/data/height.res"
const FROM := Vector2i(5400, 2700)
const TO := Vector2i(1344, 672)
## 5 400 / 1 344 = 225 / 56 : une case de sortie couvre 225 unités, une case source 56.
const OUT_SPAN := 225
const IN_SPAN := 56

## Nom, longitude, latitude, altitude attendue la plus basse et la plus haute.
const CHECKS := [
	["Himalaya", 86.9, 28.0, 4000, 9000],
	["Fosse des Mariannes", 142.2, 11.35, -11000, -6500],
	["Delta du Nil", 31.0, 30.8, -5, 25],
]


func _initialize() -> void:
	var target: String = OS.get_cmdline_user_args()[0]
	var image := load(SOURCE) as Image
	if image == null or image.get_size() != FROM:
		push_error("unreadable relief: %s" % SOURCE)
		quit(1)
		return
	image.convert(Image.FORMAT_RF)
	var source := image.get_data().to_float32_array()
	var rows := PackedInt64Array()
	rows.resize(TO.x * FROM.y)
	for y in FROM.y:
		for x in TO.x:
			var sum := 0
			for part in _overlaps(x):
				sum += int(source[y * FROM.x + part.x]) * part.y
			rows[y * TO.x + x] = sum
	var out := PackedByteArray()
	out.resize(TO.x * TO.y * 2)
	var area := OUT_SPAN * OUT_SPAN
	for y in TO.y:
		var parts := _overlaps(y)
		for x in TO.x:
			var sum := 0
			for part in parts:
				sum += rows[part.x * TO.x + x] * part.y
			out.encode_s16((y * TO.x + x) * 2, roundi(float(sum) / area))
	var file := FileAccess.open(target, FileAccess.WRITE)
	file.store_buffer(out)
	file.close()
	quit(0 if _check(out) else 1)


## Cases source sous la case de sortie `index` : (indice, longueur commune).
func _overlaps(index: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var start := index * OUT_SPAN
	var end := start + OUT_SPAN
	var cell := start / IN_SPAN
	while cell * IN_SPAN < end:
		var common := mini(end, (cell + 1) * IN_SPAN) - maxi(start, cell * IN_SPAN)
		found.append(Vector2i(cell, common))
		cell += 1
	return found


func _check(out: PackedByteArray) -> bool:
	var good := true
	for check in CHECKS:
		var x := int((check[1] + 180.0) / 360.0 * TO.x)
		var y := int((90.0 - check[2]) / 180.0 * TO.y)
		var metres := out.decode_s16((y * TO.x + x) * 2)
		var ok: bool = metres >= check[3] and metres <= check[4]
		good = good and ok
		print("RELIEF: %s %d m %s" % [check[0], metres, "ok" if ok else "FAIL"])
	print("RELIEF: %s, %d bytes" % ["PASS" if good else "FAIL", out.size()])
	return good
