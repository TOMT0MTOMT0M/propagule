extends SceneTree
## Preuve sans fenêtre des empreintes : la trace a-t-elle la taille du pied ?
##   godot --headless --path godot --script res://landscape/footprints_proof.gd [-- --table]
## Pour des corps de 0,2 à 500 kg : largeur et profondeur demandées, puis dessinées dans une carte au
## point du monde ouvert (`_draw` refait ici, sans carte graphique, le noyau `PAW` de `traces.gd`),
## comparées à celles du pied. À partir de 14,7 kg, la loi d'origine est figée dans `_first_depth` :
## ces corps-là ne changent pas. Rend `FOOTPRINTS: PASS` ou `FOOTPRINTS: FAIL`.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Footprints := preload("footprints.gd")
## Carte du monde ouvert (`OpenTrail`) : 48 m sur 4096 points.
const TEXEL := 48.0 / 4096.0
const SIDE := 64
## Part gardée par la matière meuble (`TRACE_SAND`, traces.gdshaderinc) : creux, bourrelet.
const KEPT := Vector2(1.10, 1.20)
## Au-dessous de cette masse, un petit corps : ses traces se mesurent à son pied.
const LIGHT := 10.0
const WALK := {"support": 2.6, "impact": 0.1, "contact": 0.1, "landing": false}
## Corps de référence, recettes encodées : un rampant à pieds palmés de 4,1 kg, un coureur de 14,7 kg.
const LOW := "UFBHTAMZ/wAAAAV/TwAdACkAeAAeFAAmM4ZANzOAQAAAAAAAAAAAAAAAAAAAAAAFgToAGwAWAHgAHhQAJjOGQDczgEAAAAAAAAAAAAAAAAABAP8ABIE6ABYAEwB4AB4UACYzhkA3M4BAAAAAAAAAAAAAAAAAAgD/AAOBOgATABAAeAAeFAAmM4ZANzOAQAQMAC4AAAAAAAAAAAMA/wACgToAEAAMAHgAHhQAJjOGQDczgEAELgBcAAAAAAAAAAAEAP8AAYE6AAwACAB4AB4UACYzhkA3M4BABFwAZQAAAAAAAAAAAAD/AAN/XAApACsAeAAeFAAmM4ZANzOAQAAAAAAAAAAAAAAAAAYA/wAAf08AKwAwAHgAHhQAJjOGQDczgEAAAAAAAAAAAAAAAAAHAP8A+H8uADAAKAB4AB4UACYzhkA3M4BAAAAAAAAAAAAAAAAACAPrJ4FYWAAJAAQAeANsFAAAM4ZADzOAQAAAAAAAAAAAAAAAAAgD6yt/cVgACQAEAHgDbBQAADOGQA8zgEAAAAAAAAAAAAAAAAAIA+t/VXtYAAkABAB4A2wUAAAzhkAPM4BAAAAAAAAAAAAAAAAACAPrf51wWAAJAAQAeANsFAAAM4ZADzOAQAAAAAAAAAAAAAAAAAgD63/6X1gACQAEAHgDbBQAADOGQA8zgEAAAAAAAAAAAAAAAAAHA25/+AA2AB8ADgB4A2wUABIzhkAPM4BAAAAAAAAAAAAAAAAABwOqf98SPwASAA8AeANsFABURmk8PDxuPAAAAAAAAAAAAAAAAA8B/38UNUwAEQAOAHgAbBQAVEZpPDw8bjwAAAAAAAAAAAAAAAAQAf8ugRJcAA4ACgB4AWwUAFRGaTw8PG48AAAAAAAAAAAAAAAAEQH/LPp/KgAMAAgAeAFsFABURmk8PDxuPAMfAF0AAwkEIwAAAAYDgH/4AEQAIgARAHgDbBQAEjOGQA8zgEAAAAAAAAAAAAAAAAAAA1p/3+o/ABIADwB4A2wUAFRGaTw8PG48AAAAAAAAAAAAAAAAFAH/fxS+RwARAA4AeABsFABURmk8PDxuPAAAAAAAAAAAAAAAABUB/y6B6lcADgAKAHgBbBQAVEZpPDw8bjwAAAAAAAAAAAAAAAAWAf9I9n8nAAwABwB4AWwUAFRGaTw8PG48Ax8AXQADCQQjAAAAAAOWf/gANAAcAA8AeANsFAASM4ZADzOAQAAAAAAAAAAAAAAAAAIEAQj/gDkAAAIHZBoLAAECB6oAEgAAAgfhIg0AAQ=="
const RUNNER := "UFBHTAMe/wAAAAh/qgAjADYAYAAeFAAPM31ADzOAQAAAAAAAAAAAAAAAAAAAAAAIgXgAHQAVAGAAHhQADzN9QA8zgEAAAAAAAAAAAAAAAAABAP8AB4F4ABUADwBgAB4UAA8zfUAPM4BAAAAAAAAAAAAAAAAAAgD/AAaBeAAPAAoAYAAeFAAPM31ADzOAQAAAAAAAAAAAAAAAAAMA/wAFgXgACgAGAGAAHhQADzN9QA8zgEAEHgCqAAAAAAAAAAAAAP8AC3+qADYAQwBgAB4UAA8zfUAPM4BAAAAAAAAAAAAAAAGCBQD/ABR/0gBDADoAYAAeFAAPM31ADzOAQAAAAAAAAAAAAAAAAAYA/wAPfzQAOgA5AGAAHhQADzN9QA8zgEAAAAAAAAAAAAAAAAAHAP8AAH80ADkANQBgAB4UAA8zfUAPM4BAAAAAAAAAAAAAAAAACAOWf38AhQAMABEAYANsFAAAM31ADzOAQAAAAAAAAAAAAAAAAAYDKH9H9u0AHgASAJYAbBQA/zxYPD88WjwBVAFUAQAAAAAAAAAKAf9/FCo1ARIACwCWAWwUACk8WDwUPFo8Ae4B7gEAAAAAAAAACwH/EfuB0AIGAAQAyAFsFAAEPFg8BDxaPAEAALABAAAAAAAAAAsB/0f8gXUDBgAEAMgBbBQABDxYPAQ8WjwBAAAcAQAAAAAAAAALAf9/ANaABAYABADIAWwUAAQ8WDwEPFo8AQAAuwEAAAAAAAAACwH/fwMUNwMJAAUAyAFsFAAEPFg8BDxaPAEAADcBAAAAAAAAAA8B/38D9ZMCBQADAMgBbBQABDxYPAQ8WjwBNwEwAgAAAAAAAAALAf9//Y4PBAYABADIAWwUAAQ8WDwEPFo8AQAALQEAAAAAAAAABQPIf8ARPgAmACAAYANsFAFJLZKqGDyAPAAAAAAAAAAAAAAAABIB/zWBQrkAHgARAGAAbBQBSS2Sqhg8gDwAAAAAAAAAAAAAAAATAf8IgefOABEACwBgAWwUAUktkqoYPIA8AAAAAAAAAAAAAAAAFAH/CN9/PgAMAAgAYAFsFAFJLZKqGDyAPAAAAAAAAx8OIwAAAAADPH8134YAEgAKAJYAbBQAPjxYPA88WjwBrwCvAAAAAAAAAAAWAf8mAIFeAQYABADIAWwUAAQ8WDwEPFo8AQAAmgAAAAAAAAAAFgH/aAOBnAEGAAQAyAFsFAAEPFg8BDxaPAEAAI4AAAAAAAAAABYB/38Iy7ABCQAEAMgBbBQABDxYPAQ8WjwBAADMAAAAAAAAAAAAA3h/wO8+ACYAIABgA2wUAUktkqoYPIA8AAAAAAAAAAAAAAAAGgH/NYEAuQAeABEAYABsFAFJLZKqGDyAPAAAAAAAAAAAAAAAABsB/wiBpc4AEQALAGABbBQBSS2Sqhg8gDwAAAAAAAAAAAAAAAAcAf8I338+AAwACABgAWwUAUktkqoYPIA8AAAAAAADHw4jAAAAAAMBCIKAQgAAAghLICUAAQIIWgASAAA="

var _failed := 0


## Un corps réduit à ce que `footprints.gd` lit, à l'échelle voulue.
class Stand:
	extends RefCounted
	var feet_mesh := {}
	var plan: RefCounted
	var mass := 0.0
	var hip := 0.0


class Bone:
	extends RefCounted
	var radius_head := 0.0
	var head := Vector3.ZERO


class Leg:
	extends RefCounted
	var paw := 0


class Plan:
	extends RefCounted
	var bones := []
	var legs := []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var low := await _grown(Marshalls.base64_to_raw(LOW))
	var runner := await _grown(Marshalls.base64_to_raw(RUNNER))
	for pair: Array in [[low, 0.2], [low, 0.38], [low, low.motor.mass], [runner, runner.motor.mass], [runner, 90.0], [runner, 500.0]]:
		await _judge(_stand(pair[0], pair[1]))
	if "--table" in OS.get_cmdline_user_args():
		for which in 7:
			var one := await _grown(CreatureBody.sample(which))
			await _judge(_stand(one, one.motor.mass))
			one.free()
	low.free()
	runner.free()
	print("FOOTPRINTS: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _grown(recipe: PackedByteArray) -> Creature:
	var one := Creature.new()
	one.grow(recipe, Looks.walker(3))
	while not one.is_grown():
		await process_frame
	root.add_child(one)
	one.setup(Vector2.ZERO, 0.0)
	return one


func _stand(from: Creature, mass: float) -> Stand:
	var scale := pow(mass / from.motor.mass, 1.0 / 3.0)
	var out := Stand.new()
	out.mass = mass
	out.hip = from.plan.hip_height * scale
	out.feet_mesh = from.feet_mesh.duplicate()
	var points: PackedVector3Array = from.feet_mesh["vertices"].duplicate()
	for v in points.size():
		points[v] *= scale
	out.feet_mesh["vertices"] = points
	var plan := Plan.new()
	for bone: RefCounted in from.plan.bones:
		var copy := Bone.new()
		copy.radius_head = bone.radius_head * scale
		copy.head = bone.head * scale
		plan.bones.append(copy)
	for leg: RefCounted in from.plan.legs:
		var copy := Leg.new()
		copy.paw = leg.paw
		plan.legs.append(copy)
	out.plan = plan
	return out


func _judge(body: Stand) -> void:
	var prints := Footprints.new()
	prints.feet_of(body)
	while prints.is_drawing(body):
		await process_frame
	var sole: Dictionary = prints.feet_of(body)[0]
	var skin := _skin_width(body)
	var whole := _whole_width(sole)
	var small := body.mass < LIGHT
	print("%.2f kg, hanche %.0f mm : pied %.1f mm (palmure comprise %.1f), tampon %.1f mm, demi-côté %.1f, aire %.2f cm2, point de carte %.1f mm" % [body.mass, body.hip * 1e3, skin * 1e3, whole * 1e3, float(sole["width"]) * 1e3, float(sole["half"]) * 1e3, float(sole["area"]) * 1e4, TEXEL * 1e3])
	_expect(absf(sole["width"] - skin) < skin * 0.15 + 0.001, "largeur du tampon, celle du pied")
	for soil: StringName in [&"neige", &"sable", &"boue"]:
		var act := WALK.duplicate()
		act.merge({"mass": body.mass, "soil": soil})
		var ran := Footprints.press(sole, _run_of(body, soil))
		print("   %s, course : %.1f kPa, creux demandé %.1f mm" % [soil, ran["pressure"], ran["depth"] * 1e3])
		if small:
			_expect(ran["depth"] <= body.hip * 0.33, "%s, course : creux sous le tiers de la hanche" % soil)
		else:
			_expect(is_equal_approx(ran["depth"], _first_depth(soil, ran["pressure"], sole["width"])), "%s, course : creux d'origine" % soil)
		var hit := Footprints.press(sole, act)
		var heap: float = hit.get("heap", 1.0)
		var drawn := _draw(sole, hit["depth"], heap)
		print("   %s : %.1f kPa, creux demandé %.1f mm, dessiné %.1f mm ; largeur vue %.1f mm, avec le bourrelet %.1f mm ; bourrelet dessiné %.2f mm" % [soil, hit["pressure"], hit["depth"] * 1e3, drawn["deep"] * 1e3, drawn["wide"] * 1e3, drawn["all"] * 1e3, drawn["rim"] * 1e3])
		if small:
			_expect(hit["depth"] <= body.hip * 0.33, "%s : creux sous le tiers de la hanche" % soil)
			if soil == &"neige" and body.mass > 1.0:
				_expect(hit["depth"] >= 0.02 and ran["depth"] <= 0.028, "neige : 20 à 28 mm, au pas comme en course")
			elif soil == &"neige":
				_expect(ran["depth"] <= 0.004, "neige : une marque légère")
			_expect(drawn["wide"] <= whole + 2.0 * TEXEL, "%s : largeur vue, celle du pied à un point près de chaque côté" % soil)
			_expect(drawn["all"] <= whole + 2.0 * TEXEL, "%s : le bourrelet n'élargit pas la trace" % soil)
			_expect(drawn["rim"] <= skin * 0.05, "%s : bourrelet sous un vingtième du pied" % soil)
		else:
			_expect(is_equal_approx(hit["depth"], _first_depth(soil, hit["pressure"], sole["width"])) and heap == 1.0, "%s : creux et bourrelet d'origine" % soil)


## La course de ce corps (Froude 5), comme `trail.gd` `_act_of` : une petite bête court presque toujours.
func _run_of(body: Stand, soil: StringName) -> Dictionary:
	var speed := sqrt(5.0 * Footprints.G * body.hip)
	return {"mass": body.mass, "soil": soil, "support": 1.6, "impact": 0.14 * speed, "contact": 0.11 * sqrt(body.hip)}


## Largeur de la peau du pied au ras du sol, lue dans le maillage sans passer par la tuile.
func _skin_width(body: Stand) -> float:
	var mesh := body.feet_mesh
	var paw: int = body.plan.legs[0].paw
	var points: PackedVector3Array = mesh["vertices"]
	var bones: PackedInt32Array = mesh["bones"]
	var weights: PackedFloat32Array = mesh["weights"]
	var mine: Array[Vector3] = []
	var low := INF
	for v in int(mesh.get("web_from", points.size())):
		var best := v * 4
		for k in range(v * 4 + 1, v * 4 + 4):
			if weights[k] > weights[best]:
				best = k
		if bones[best] == paw:
			mine.append(points[v])
			low = minf(low, points[v].y)
	var from := INF
	var to := -INF
	for p in mine:
		if p.y <= low + body.plan.bones[paw].radius_head * 0.6:
			from = minf(from, p.x)
			to = maxf(to, p.x)
	return to - from


## Largeur de tout ce que la tuile dessine, palmure comprise.
func _whole_width(sole: Dictionary) -> float:
	var image: Image = sole["image"]
	var low := Footprints.TILE
	var high := 0
	for y in Footprints.TILE:
		for x in Footprints.TILE:
			if image.get_pixel(x, y).r < 0.0:
				low = mini(low, x)
				high = maxi(high, x)
	return (high - low + 1) * float(sole["half"]) * 2.0 / Footprints.TILE


## La loi d'avant ce lot, gardée pour les corps qui ne doivent pas changer.
func _first_depth(soil: StringName, pressure: float, width: float) -> float:
	var row: Array = {&"neige": [1.0, 25.0, 0.30], &"sable": [7.0, 220.0, 0.050], &"boue": [4.0, 150.0, 0.075]}[soil]
	if pressure <= row[0]:
		return 0.0
	var full: float = 1.0 - exp(-(pressure - row[0]) / row[1])
	return maxf(row[2] * full * clampf(width / 0.12, 0.45, 1.0), 0.003)


## Le noyau `PAW` de `traces.gd` (pas ordinaire), en un appel par point.
func _draw(sole: Dictionary, asked: float, heap: float) -> Dictionary:
	var half: float = sole["half"]
	var image: Image = sole["image"]
	var webbed := 1.0 if sole.get("web", false) else 0.0
	var px := TEXEL * 0.6
	var deepest := 0.0
	var highest := 0.0
	var seen := Vector2(INF, -INF)
	var all := Vector2(INF, -INF)
	for j in SIDE:
		for i in SIDE:
			var w := (Vector2(i, j) + Vector2(0.5, 0.5) - Vector2.ONE * SIDE * 0.5) * TEXEL
			var o := w / half
			if maxf(absf(o.x), absf(o.y)) >= 1.0:
				continue
			var s := _read(image, o * 0.5 + Vector2(0.5, 0.5))
			var d := s.x * half + (_grain(w * 130.0) - 0.5) * 0.003 + (_grain(w * 47.0) - 0.5) * 0.002
			var inside := smoothstep(px, -maxf(px, clampf(asked * 0.2, 0.0, 0.007)), d)
			var wide := clampf(half * 0.036, 0.006, 0.016) * lerpf(0.5, 1.0, heap)
			var rim := exp(-pow((d - wide * 1.1) / (wide * 0.7), 2.0)) * asked * 0.24 * (0.45 + 1.1 * _grain(w * 55.0))
			rim *= (1.0 - 0.6 * webbed) * heap * smoothstep(1.0, 0.85, maxf(absf(o.x), absf(o.y)))
			var depth := asked * lerpf(0.28, 0.55 + 0.45 * s.y, smoothstep(0.0, 0.06, s.y))
			var r := depth * inside
			var g := rim * (1.0 - inside) * (1.0 - clampf(r / maxf(depth * 0.8, 0.012), 0.0, 1.0))
			deepest = maxf(deepest, r)
			highest = maxf(highest, g)
			# Ce que `terrain_body.gdshaderinc` en montre : `sunk` et `rim`.
			var sunk := smoothstep(0.0005, 0.007, r * KEPT.x)
			var pale := smoothstep(0.0001, 0.0014, g * KEPT.y)
			if sunk > 0.2:
				seen = Vector2(minf(seen.x, w.x), maxf(seen.y, w.x))
			if maxf(sunk, pale) > 0.2:
				all = Vector2(minf(all.x, w.x), maxf(all.y, w.x))
	return {"deep": deepest, "rim": highest, "wide": maxf(seen.y - seen.x + TEXEL, 0.0), "all": maxf(all.y - all.x + TEXEL, 0.0)}


func _read(image: Image, uv: Vector2) -> Vector2:
	var side := float(Footprints.TILE)
	var at := (uv * side - Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2.ONE * (side - 1.001))
	var i := Vector2i(at)
	var f := at - Vector2(i)
	var top := image.get_pixelv(i).lerp(image.get_pixelv(i + Vector2i(1, 0)), f.x)
	var low := image.get_pixelv(i + Vector2i(0, 1)).lerp(image.get_pixelv(i + Vector2i(1, 1)), f.x)
	var out := top.lerp(low, f.y)
	return Vector2(out.r, out.g)


func _grain(w: Vector2) -> float:
	var i := w.floor()
	var f := w - i
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var top := lerpf(_hash(i), _hash(i + Vector2(1.0, 0.0)), f.x)
	return lerpf(top, lerpf(_hash(i + Vector2(0.0, 1.0)), _hash(i + Vector2.ONE), f.x), f.y)


func _hash(i: Vector2) -> float:
	return fposmod(sin(i.dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)


func _expect(good: bool, what: String) -> void:
	if not good:
		print("   RATÉ : %s" % what)
		_failed += 1
