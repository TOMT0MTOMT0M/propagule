extends SceneTree
## Contrôle sans fenêtre des trajets de caméra (`godot/tools/film/monde.gd`), écrits dans des
## fichiers :
##   bash scripts/sonde/sonde.sh verif-plans.gd -- [--seed=1] <fichier> [<fichier>…]
## Lit chaque ligne qui porte `--at=` puis `--cles=` (note, commande ou fiche `.plan` de la file de
## tournage), refait le chemin de la caméra et dit : hauteur du sol et de l'eau en `--at`, garde au
## sol, garde sur l'eau d'un lac, plante la plus proche, plantes proches dans le cadre, horizon.
## `-inf` : pas de lac là ; `inf` : le trajet ne passe sur aucun lac. Une ligne finie par `\` se lit
## avec la suivante, et un `#` en tête de ligne ne gêne pas. Finit par `V fini`, ou `V FAIL <raison>`
## si un fichier manque, ne porte aucun trajet ou en porte un qui ne se lit pas.
var g: Object
var lakes: Array = []
var plots := {}
var _failed := false


func h(at: Vector2) -> float:
	return g.call("height_mm", int(at.x * 1000.0), int(at.y * 1000.0)) / 1000.0


func _init() -> void:
	run.call_deferred()


func water(at: Vector2) -> float:
	var out := -INF
	for l: Dictionary in lakes:
		if (
			Rect2(Vector2(l.corner) * 48.0, Vector2(l.size) * 48.0).has_point(at)
			and h(at) < l.level
		):
			out = maxf(out, l.level)
	return maxf(out, 0.0) if h(at) < 0.0 else out


func plants(at: Vector2) -> Array:
	var out := []
	var seen := {}
	for corner: Vector2 in [Vector2(-90, -90), Vector2(90, -90), Vector2(-90, 90), Vector2(90, 90)]:
		var c := Vector2i(((at + corner) / 768.0).floor())
		if not seen.has(c):
			seen[c] = true
			out.append_array(await plot(at + corner))
	return out


func plot(at: Vector2) -> Array:
	var c := Vector2i((at / 768.0).floor())
	if not plots.has(c):
		plots[c] = []
		g.call("request", 1, c.x, c.y, 0)
		var got := false
		while not got:
			for done: Dictionary in g.call("poll", 4):
				got = got or (done.cx == c.x and done.cy == c.y)
			await create_timer(0.02).timeout
		var p: PackedFloat32Array = g.call("plants", c.x, c.y)
		for i in range(0, p.size(), 6):
			plots[c].append(
				[Vector2(c) * 768.0 + Vector2(p[i], p[i + 2]), p[i + 1], int(p[i + 5]) >> 4]
			)
	return plots[c]


func along(keys: Array, t: float) -> PackedFloat32Array:
	var last := keys.size() - 1
	if last == 0 or t <= keys[0][0]:
		return keys[0]
	if t >= keys[last][0]:
		return keys[last]
	var i := 0
	while keys[i + 1][0] < t:
		i += 1
	var a: PackedFloat32Array = keys[i]
	var b: PackedFloat32Array = keys[i + 1]
	var span := b[0] - a[0]
	var u := (t - a[0]) / span
	var out := PackedFloat32Array([t])
	for k in range(1, 7):
		var p: PackedFloat32Array = keys[maxi(i - 1, 0)]
		var n: PackedFloat32Array = keys[mini(i + 2, last)]
		var from := (b[k] - p[k]) / (b[0] - p[0]) * span
		var to := (n[k] - a[k]) / (n[0] - a[0]) * span
		out.append(
			(
				(2 * u ** 3 - 3 * u * u + 1) * a[k]
				+ (u ** 3 - 2 * u * u + u) * from
				+ (3 * u * u - 2 * u ** 3) * b[k]
				+ (u ** 3 - u * u) * to
			)
		)
	return out


func run() -> void:
	g = ClassDB.instantiate("WorldGround")
	var paths := PackedStringArray()
	var world := 1
	for told in OS.get_cmdline_user_args():
		if not told.begins_with("--"):
			paths.append(told)
		elif told.begins_with("--seed=") and told.trim_prefix("--seed=").is_valid_int():
			world = int(told.trim_prefix("--seed="))
		else:
			_bad("option fausse : " + told)
	if paths.is_empty():
		_bad("aucun fichier de plans donné")
	if _failed:
		quit(1)
		return
	var began := Time.get_ticks_msec()
	g.call("configure", world)
	while not g.call("is_ready") or g.call("lakes").is_empty():
		await create_timer(0.1).timeout
		if Time.get_ticks_msec() - began > 90000:
			_bad("la carte n'est pas prête")
			quit(1)
			return
	lakes = g.call("lakes")
	g.call("plant", true, Vector2i.ZERO)
	var find_at := RegEx.create_from_string("--at=(\\S+)")
	var find_keys := RegEx.create_from_string("--cles=(\\S+)")
	var read := 0
	for path in paths:
		if not FileAccess.file_exists(path):
			_bad("fichier absent : " + path)
			continue
		var before_file := read
		for line in _lines(FileAccess.get_file_as_string(path)):
			var hit := find_keys.search(line)
			if hit == null:
				continue
			var place := find_at.search(line)
			if place == null or not _numbers(place.get_string(1), 2):
				_bad(
					"%s : trajet sans `--at=<est>,<sud>` : %s" % [path.get_file(), hit.get_string()]
				)
				continue
			if not _are_keys(hit.get_string(1)):
				_bad("%s : clés mal écrites : %s" % [path.get_file(), hit.get_string()])
				continue
			read += 1
			var at := Vector2(
				float(place.get_string(1).get_slice(",", 0)),
				float(place.get_string(1).get_slice(",", 1))
			)
			var keys := []
			for told in hit.get_string(1).split(";"):
				var key := PackedFloat32Array([float(told.get_slice(":", 0))])
				for part in told.get_slice(":", 1).split(","):
					key.append(float(part))
				key[3] += h(at + Vector2(key[1], key[2]))
				keys.append(key)
			print(
				"V %s | corps a %s : sol %.1f, eau %.1f" % [path.get_file(), at, h(at), water(at)]
			)
			var low := INF
			var wet := INF
			var near := INF
			var who := ""
			var long := 0.0
			var before := Vector2.INF
			for i in int(keys[-1][0] * 20.0) + 1:
				var k := along(keys, i / 20.0)
				var spot := at + Vector2(k[1], k[2])
				if before != Vector2.INF:
					long += before.distance_to(spot)
				before = spot
				low = minf(low, k[3] - h(spot))
				if water(spot) > -INF:
					wet = minf(wet, k[3] - water(spot))
				for p: Array in await plants(spot):
					if p[0].distance_to(spot) < near and k[3] < p[1] + (30.0 if p[2] < 7 else 4.5):
						near = p[0].distance_to(spot)
						who = "essence %d a t %.1f" % [p[2], i / 20.0]
			print(
				(
					"V   trajet %.1f m, garde au sol %.2f, sur l'eau %.2f, plante la plus proche %.1f m (%s)"
					% [long, low, wet, near, who]
				)
			)
			for t: float in [0.0, 2.0, keys[-1][0] * 0.5, keys[-1][0] - 2.0, keys[-1][0]]:
				var k := along(keys, t)
				var spot := at + Vector2(k[1], k[2])
				var way := Vector2.from_angle(deg_to_rad(k[4] - 90.0))
				var seen := PackedStringArray()
				var count := 0
				for p: Array in await plants(spot + way * 20.0):
					var off: Vector2 = p[0] - spot
					if off.length() < 150.0 and absf(way.angle_to(off)) < deg_to_rad(43.0):
						count += 1
						if off.length() < 25.0:
							seen.append(
								(
									"%d a %.0f m %+.0f deg"
									% [p[2], off.length(), rad_to_deg(way.angle_to(off))]
								)
							)
				var line2 := PackedStringArray()
				for turn: float in [-35.0, -20.0, -10.0, 0.0, 10.0, 20.0, 35.0]:
					var ray := way.rotated(deg_to_rad(turn))
					var top := -90.0
					var far := 0.0
					var shore := 0.0
					for d in range(10, 2400, 10):
						var there := spot + ray * d
						var up := rad_to_deg(atan2(h(there) - k[3], d))
						if up > top:
							top = up
							far = d
						if shore == 0.0 and water(there) == -INF and d > 10:
							shore = d
					line2.append("%+.0f:%.1f@%.0f rive %.0f" % [turn, top, far, shore])
				print(
					(
						"V   t %.1f oeil %.0f,%.0f haut %.1f | horizon nu %s | %d plantes a 150 m, proches : %s"
						% [
							t,
							spot.x,
							spot.y,
							k[3],
							", ".join(line2),
							count,
							", ".join(seen.slice(0, 8))
						]
					)
				)
		if read == before_file:
			_bad("aucun trajet lu dans " + path)
	if _failed:
		quit(1)
		return
	print("V fini, %d trajet(s)" % read)
	quit()


func _bad(why: String) -> void:
	_failed = true
	print("V FAIL ", why)


## Lignes d'une note ou d'une commande : la suite recollée, sans guillemets, barres d'échappement ni
## dièses de commentaire.
func _lines(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var held := ""
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		while line.begins_with("#"):
			line = line.substr(1)
		var goes_on := line.ends_with("\\")
		held += line.replace("\\", "").replace('"', "") + " "
		if not goes_on:
			out.append(held)
			held = ""
	out.append(held)
	return out


func _numbers(told: String, many: int) -> bool:
	var parts := told.split(",")
	return (
		parts.size() == many
		and Array(parts).all(func(part: String) -> bool: return part.is_valid_float())
	)


## Même forme que `keys` (`godot/tools/film/prise.gd`) : sept nombres, instants croissants.
func _are_keys(told: String) -> bool:
	var last := -1.0
	for part in told.split(";"):
		var halves := part.split(":")
		if halves.size() != 2 or not halves[0].is_valid_float() or not _numbers(halves[1], 6):
			return false
		if float(halves[0]) < 0.0 or float(halves[0]) <= last:
			return false
		last = float(halves[0])
	return true
