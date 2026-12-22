extends RefCounted
## Paires de membranes qui se touchent : chacune reçoit le même plan, la petite cède le plus.
## Dessin seulement : la collision reste celle du serveur.

## Une membrane ne cède jamais plus que cette part de son rayon.
const MAX_SQUASH := 0.40


## Rend, par cellule, ses plans d'écrasement (normale, distance, profondeur, en rayons).
static func find(shown: Dictionary, camera: Vector2, half: Vector2, atlas: Object) -> Dictionary:
	var contacts := {}
	var near: Array[Dictionary] = []
	var widest := 0.0
	for state: Dictionary in shown.values():
		var gap: Vector2 = (state["pos"] - camera).abs()
		var margin: float = state["radius"] * 1.4
		if gap.x < half.x + margin and gap.y < half.y + margin:
			near.append(state)
			widest = maxf(widest, state["radius"])
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].x < b["pos"].x)
	for i in near.size():
		var a := near[i]
		var at: Vector2 = a["pos"]
		var radius: float = a["radius"]
		for j in range(i + 1, near.size()):
			var b := near[j]
			var gap: Vector2 = b["pos"] - at
			if gap.x > (radius + widest) * 1.4:
				break
			var reach: float = (radius + b["radius"]) * 1.4
			if gap.length_squared() < reach * reach and gap != Vector2.ZERO:
				_press(contacts, atlas, a, b, gap)
	return contacts


static func _press(
	contacts: Dictionary, atlas: Object, a: Dictionary, b: Dictionary, gap: Vector2
) -> void:
	var angle := gap.angle()
	var reach_a: float = atlas.extent(a["row"], angle - a["heading"]) * a["radius"]
	var reach_b: float = atlas.extent(b["row"], angle + PI - b["heading"]) * b["radius"]
	var overlap := reach_a + reach_b - gap.length()
	if overlap <= 0.0:
		return
	# L'une est presque entièrement sur l'autre : ce n'est plus un contact, on relâche.
	overlap *= 1.0 - smoothstep(1.1, 1.7, overlap / minf(reach_a, reach_b))
	var share := reach_b / (reach_a + reach_b)
	_add(contacts, a, angle, reach_a, overlap * share)
	_add(contacts, b, angle + PI, reach_b, overlap * (1.0 - share))


static func _add(
	contacts: Dictionary, state: Dictionary, angle: float, reach: float, cut: float
) -> void:
	var radius: float = state["radius"]
	var depth := minf(cut, reach * MAX_SQUASH) / radius
	if depth < 0.002:
		return
	var normal := Vector2.from_angle(angle - state["heading"])
	var list: Array = contacts.get_or_add(state["id"], [])
	list.append(Vector4(normal.x, normal.y, reach / radius - depth, minf(depth, 0.35)))
