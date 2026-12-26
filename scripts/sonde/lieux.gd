extends SceneTree
## Cherche des lieux à filmer sur la planète d'une graine, sans fenêtre :
##   bash scripts/sonde/sonde.sh lieux.gd [-- --seed=1]
## NAPPES : lacs relevés. VOL : point haut au bord d'un lac, relief en face ; PLONGEE : rive basse
## et eau profonde devant ; BOIS : arbres autour de chacun de ces points, par distance et par cap.
## `INCOMPLET` : les arbres de ce lieu ne sont pas tous arrivés, les nombres sont trop petits.
## Rend `LIEUX: PASS` ou `LIEUX: FAIL` (carte ou nappes manquantes). Les places se donnent telles quelles à `--at=`.
const PITCH := 48.0
var g
var sheets := {}
var near := []


func h(x: float, y: float) -> float:
	return g.height_mm(int(x * 1000.0), int(y * 1000.0)) / 1000.0


func ears(x: float, y: float) -> Dictionary:
	return g.heard(int(x * 1000.0), int(y * 1000.0))


func shares(x: float, y: float) -> String:
	var e: Dictionary = ears(x, y)
	var out := ""
	for i in e.biomes.size():
		if e.biomes[i] > 0.05:
			out += "%d:%.2f " % [i, e.biomes[i]]
	return "%s mer %.0f crete %.2f" % [out, e.sea, e.ridge]


func _init() -> void:
	run.call_deferred()


func run() -> void:
	g = ClassDB.instantiate("WorldGround")
	var world := 1
	for told in OS.get_cmdline_user_args():
		if not told.begins_with("--seed=") or not told.trim_prefix("--seed=").is_valid_int():
			_fail("option fausse, seule --seed=<entier> est lue : " + told)
			return
		world = int(told.trim_prefix("--seed="))
	g.configure(world)
	var t0 := Time.get_ticks_msec()
	while not g.is_ready() or g.lakes().is_empty():
		await create_timer(0.2).timeout
		if Time.get_ticks_msec() - t0 > 90000:
			_fail("la carte n'est pas prête")
			return
	print("pret en %d ms" % (Time.get_ticks_msec() - t0))
	if not await nappes():
		return
	vols()
	var short := await bois(near)
	var said := ", arbres incomplets à %d lieu(x) sur %d" % [short, near.size()]
	print("LIEUX: PASS", said if short > 0 else "")
	quit()


func _fail(why: String) -> void:
	print("LIEUX: FAIL ", why)
	quit(1)


## La vraie nappe de chaque lac, point par point : une hauteur sous le niveau ne suffit pas.
func nappes() -> bool:
	var lakes: Array = g.lakes()
	var want := 0
	for n in lakes.size():
		if lakes[n].cells >= 60:
			g.request_lake(n)
			want += 1
	var t := Time.get_ticks_msec()
	while sheets.size() < want and Time.get_ticks_msec() - t < 25000:
		var got: Dictionary = g.poll_lake()
		if got.is_empty():
			await create_timer(0.02).timeout
		elif lakes[got.number].cells >= 60:
			sheets[got.number] = {
				"at": Vector2(lakes[got.number].corner) * PITCH,
				"pitch": got.pitch,
				"wide": got.wide,
				"s": got.surface,
				"level": lakes[got.number].level,
				"size": Vector2(lakes[got.number].size) * PITCH
			}
	print("NAPPES %d sur %d en %d ms" % [sheets.size(), want, Time.get_ticks_msec() - t])
	if want == 0 or sheets.size() < want:
		_fail("%d nappes arrivées sur %d" % [sheets.size(), want])
		return false
	return true


## Profondeur d'eau de ce lac en ce point, negative a sec.
func eau(q: Dictionary, x: float, y: float) -> float:
	var i := int((x - q.at.x) / q.pitch)
	var j := int((y - q.at.y) / q.pitch)
	if i < 0 or j < 0 or i >= q.wide or (j + 1) * q.wide > q.s.size():
		return -1.0
	var up: float = q.s[j * q.wide + i]
	return -1.0 if up < -9000.0 else q.level + up - h(x, y)


func vols() -> void:
	var out := []
	var dives := []
	for n in sheets:
		var q: Dictionary = sheets[n]
		for iy in range(int(q.at.y) - 300, int(q.at.y + q.size.y) + 300, 60):
			for ix in range(int(q.at.x) - 300, int(q.at.x + q.size.x) + 300, 60):
				var top: float = h(ix, iy) - q.level
				if top > 0.2 and top < 2.5 and eau(q, ix, iy) < 0.0:
					for k in 8:
						var d := Vector2.from_angle(TAU * k / 8.0)
						var p25 := eau(q, ix + d.x * 25.0, iy + d.y * 25.0)
						var p55 := eau(q, ix + d.x * 55.0, iy + d.y * 55.0)
						if (
							p25 > 0.8
							and p55 > 5.0
							and h(ix - d.x * 25.0, iy - d.y * 25.0) - q.level < 7.0
						):
							dives.append(
								[
									p55,
									ix,
									iy,
									rad_to_deg(d.angle()) + 90.0,
									p25,
									eau(q, ix + d.x * 90.0, iy + d.y * 90.0),
									n
								]
							)
				if top < 25.0 or top > 130.0:
					continue
				for k in 16:
					var d := Vector2.from_angle(TAU * k / 16.0)
					if h(ix + d.x * 80.0, iy + d.y * 80.0) - q.level > top - 8.0:
						continue
					var wet := 0
					var first := 0
					for r in range(100, 1000, 50):
						if eau(q, ix + d.x * r, iy + d.y * r) > 0.2:
							wet += 1
							if first == 0:
								first = r
					if wet < 7 or first > 350:
						continue
					var back := 0.0
					for r in range(800, 3600, 150):
						back = maxf(back, h(ix + d.x * r, iy + d.y * r) - q.level)
					if back < 40.0:
						continue
					out.append(
						[
							wet * 6.0 + minf(back, 300.0) * 0.4 + top * 0.3,
							ix,
							iy,
							rad_to_deg(d.angle()) + 90.0,
							top,
							first,
							wet * 50,
							back,
							n
						]
					)
	for list in [
		["VOL", out, 10, "haut %.0f eau a %d m sur %d m, relief %.0f, lac %d"],
		["PLONGEE", dives, 12, "fond a 25 m %.1f, a 90 m %.1f, lac %d"]
	]:
		var rows: Array = list[1]
		rows.sort_custom(func(p, q): return p[0] > q[0])
		print("%s %d" % [list[0], rows.size()])
		var kept := []
		for p in rows:
			var at := Vector2(p[1], p[2])
			if kept.any(func(o): return o.distance_to(at) < 300.0):
				continue
			kept.append(at)
			near.append([p[1], p[2]])
			print(
				(
					"  %s %d,%d cap %.0f (note %.0f) %s | %s"
					% [list[0], p[1], p[2], p[3], p[0], list[3] % p.slice(4), shares(at.x, at.y)]
				)
			)
			if kept.size() >= list[2]:
				break


## Arbres reels autour d'un point : densite par anneau, et cap du bois le plus proche. Rend le nombre
## de lieux dont des arbres manquent.
func bois(places: Array) -> int:
	var short := 0
	g.plant(true, Vector2i.ZERO)
	for p in places:
		var got := {}
		var need := {}
		for dy in [-200, 200]:
			for dx in [-200, 200]:
				need[Vector2i(int(floor((p[0] + dx) / 768.0)), int(floor((p[1] + dy) / 768.0)))] = true
		for c in need:
			g.request(1, c.x, c.y, 0)
		var t := Time.get_ticks_msec()
		var trees := []
		while got.size() < need.size() and Time.get_ticks_msec() - t < 12000:
			for part in g.poll(4):
				var c := Vector2i(part.cx, part.cy)
				if part.ring == 1:
					var data: PackedFloat32Array = g.plants(c.x, c.y)
					for i in range(0, data.size(), 6):
						trees.append(
							Vector3(data[i] + c.x * 768.0, data[i + 2] + c.y * 768.0, data[i + 5])
						)
					g.release(1, c.x, c.y)
				got[c] = true
			await create_timer(0.05).timeout
		var missing: int = need.size() - got.size()
		short += 1 if missing > 0 else 0
		var rings := [0, 0, 0, 0, 0]
		var sector := []
		sector.resize(8)
		sector.fill(0)
		var kinds := {}
		for q in trees:
			var d := Vector2(q.x - p[0], q.y - p[1])
			var r := d.length()
			for i in 5:
				if r >= [0, 15, 40, 80, 150][i] and r < [15, 40, 80, 150, 200][i]:
					rings[i] += 1
			if r >= 40 and r < 150:
				sector[int(round(fposmod(rad_to_deg(d.angle()) + 90.0, 360.0) / 45.0)) % 8] += 1
			if r < 200:
				kinds[int(q.z) / 16] = kinds.get(int(q.z) / 16, 0) + 1
		print(
			(
				"BOIS %d,%d%s (%d ms) 0-15:%d 15-40:%d 40-80:%d 80-150:%d 150-200:%d | par cap N,NE,E.. %s | essences %s | pente %.0f/%.0f | %s"
				% [
					p[0],
					p[1],
					(
						" INCOMPLET (%d carrés sur %d)" % [got.size(), need.size()]
						if missing > 0
						else ""
					),
					Time.get_ticks_msec() - t,
					rings[0],
					rings[1],
					rings[2],
					rings[3],
					rings[4],
					sector,
					kinds,
					h(p[0] + 50, p[1]) - h(p[0] - 50, p[1]),
					h(p[0], p[1] + 50) - h(p[0], p[1] - 50),
					shares(p[0], p[1])
				]
			)
		)
	return short
