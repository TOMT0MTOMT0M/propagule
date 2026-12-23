extends RefCounted
## Les places d'yeux et de bouche à l'écran. Les places viennent de `TrameSim.lines` ; rien de ce
## qui est du côté caché du corps n'est dessiné ni visé.

const Stage := preload("res://editor/trame_stage.gd")


## Le point à l'écran, `Vector2.INF` s'il est derrière la caméra ou caché par le corps
## (`through` : sa position même caché, pour savoir d'où l'on part).
static func screen(stage: Stage, point: Vector3, through := false) -> Vector2:
	var world := stage.on_body(point)
	if stage.camera.is_position_behind(world) or not (through or stage.sees(point)):
		return Vector2.INF
	return stage.camera.unproject_position(world)


## [point à l'écran, place] de chaque cran visible des lignes `key` (`mouth` ou `eyes`).
static func spots(stage: Stage, lines: Array, key: String) -> Array:
	var out: Array = []
	for line: Dictionary in lines:
		if not line[key]:
			continue
		for i in line["positions"].size():
			var at := screen(stage, line["positions"][i])
			if at != Vector2.INF:
				var place := {
					"segment": line["segment"][i],
					"attach": line["attach"][i],
					"angle": line["angle"][i],
				}
				out.append([at, place])
	return out


## Les lignes à dessiner, coupées là où le corps les cache.
static func runs(stage: Stage, lines: Array, key: String) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for line: Dictionary in lines:
		if not line[key]:
			continue
		var drawn := PackedVector2Array()
		for point: Vector3 in line["positions"]:
			var at := screen(stage, point)
			if at != Vector2.INF:
				drawn.append(at)
			elif not drawn.is_empty():
				out.append(drawn)
				drawn = PackedVector2Array()
		if not drawn.is_empty():
			out.append(drawn)
	return out


## Les points à l'écran de la pièce de sorte `kind`, du côté regardé.
static func worn(stage: Stage, parts: Array, kind: int, through := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	for part: Dictionary in parts:
		if part["kind"] != kind:
			continue
		for point: Vector3 in part["positions"]:
			var at := screen(stage, point, through)
			# Du côté opposé, l'œil est caché par la tête.
			if at != Vector2.INF and point.x * stage.side > -0.001:
				out.append(at)
	return out


## Le cran voisin de `here` dans la direction d'écran `way` ; vide s'il n'y en a pas.
static func neighbor(found: Array, here: Vector2, way: Vector2) -> Dictionary:
	if here == Vector2.INF:
		return {}
	var best := -1
	var closest := INF
	for i in found.size():
		var gap: Vector2 = found[i][0] - here
		var aligned := gap.normalized().dot(way.normalized())
		if gap.length() < 6.0 or aligned < 0.5:
			continue
		var score := gap.length() / (aligned * aligned)
		if score < closest:
			closest = score
			best = i
	return {} if best < 0 else found[best][1]


## Rend à l'hérité les places d'yeux ou de bouche que ce corps n'a plus (`choices` est changé), et
## dit lesquelles.
static func forget_lost(choices: Dictionary, compose: Callable) -> Array[String]:
	var lost: Array[String] = []
	var tries: Array = [["eyes"], ["mouth"], ["eyes", "mouth"]]
	if not (compose.call(choices) as Dictionary).is_empty():
		return lost
	for keys: Array in tries:
		var next := choices.duplicate(true)
		for key: String in keys:
			next[key] = {}
		if next != choices and not (compose.call(next) as Dictionary).is_empty():
			for key: String in keys:
				if not choices[key].is_empty():
					lost.append(key)
			choices.merge(next, true)
			return lost
	return lost


## Les touches de déplacement du joueur, flèches exceptées : elles règlent la taille.
static func move_key_down(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key == null or key.physical_keycode >= KEY_SPECIAL:
			continue
		if key.physical_keycode != 0 and Input.is_physical_key_pressed(key.physical_keycode):
			return true
	return false
