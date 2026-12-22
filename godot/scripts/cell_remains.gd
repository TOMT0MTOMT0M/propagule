extends MultiMeshInstance2D
## Dépouilles : une cellule morte se défait en lambeaux et en nuage qui dérivent, puis les
## voisines les attirent et les avalent. Effet visuel seul. Placé dans le repère du monde.

## Genres dessinés par `food.gdshader`.
const KIND_SHRED := 7
const KIND_CLOUD := 8
const MAX_REMAINS := 340
const SECONDS := 12.0

var _pieces: Array[Dictionary] = []


func _init(quads: MultiMesh, drawn_with: Material) -> void:
	quads.instance_count = MAX_REMAINS
	quads.visible_instance_count = 0
	multimesh = quads
	material = drawn_with


## `pigment` : ce que le corps absorbait. `mine` : la mort du joueur, plus ample.
func shatter(
	at: Vector2, radius: float, pigment: Color, mine: bool, rng: RandomNumberGenerator
) -> void:
	# Le pigment est ce qui est absorbé : la couleur vue est ce qui passe.
	var tone := Color(exp(-pigment.r), exp(-pigment.g), exp(-pigment.b)) * 0.45
	var swell := 1.35 if mine else 1.0
	for i in 140 if mine else 70:
		if _pieces.size() >= MAX_REMAINS:
			return
		var cloud := i < (20 if mine else 11)
		var way := Vector2.from_angle(rng.randf() * TAU)
		var reach := rng.randf_range(0.0, 0.9)
		var piece := {"kind": KIND_CLOUD if cloud else KIND_SHRED, "tone": tone}
		piece["pos"] = at + way * radius * reach * (0.6 if cloud else 1.0)
		piece["push"] = way * radius * rng.randf_range(0.2, 0.5 if cloud else 1.3)
		# Après l'éclatement, chaque lambeau continue de dériver, de travers.
		var swirl := way.rotated(rng.randf_range(0.6, 1.6))
		piece["drift"] = swirl * radius * rng.randf_range(0.05, 0.2)
		piece["size"] = radius * swell * rng.randf_range(0.09, 0.28)
		if cloud:
			piece["size"] = radius * rng.randf_range(0.45, 0.75)
		piece["age"] = 0.0
		piece["life"] = SECONDS * swell * rng.randf_range(0.55, 1.0)
		piece["seed"] = rng.randf()
		_pieces.append(piece)


## `cells` : les cellules affichées, par identifiant (`pos`, `radius`).
func advance(delta: float, cells: Dictionary) -> void:
	var drag := exp(-1.6 * delta)
	var kept: Array[Dictionary] = []
	for piece in _pieces:
		piece["age"] += delta
		var at: Vector2 = piece["pos"] + (piece["push"] + piece["drift"]) * delta
		piece["push"] *= drag
		var eaten := false
		if piece["kind"] == KIND_SHRED and piece["age"] > 3.5:
			for state: Dictionary in cells.values():
				var toward: Vector2 = state["pos"] - at
				var room: float = toward.length() - state["radius"] * 0.85
				if room > state["radius"] * 3.0:
					continue
				eaten = room < 0.0
				var pull: float = (
					state["radius"] * 1.4 * (1.0 - clampf(room / state["radius"] / 3.0, 0.0, 1.0))
				)
				at += toward.normalized() * pull * delta
				break
		piece["pos"] = at
		if not eaten and piece["age"] < piece["life"]:
			kept.append(piece)
	_pieces = kept
	_show()


func _show() -> void:
	multimesh.visible_instance_count = _pieces.size()
	for i in _pieces.size():
		var piece := _pieces[i]
		var t: float = piece["age"] / piece["life"]
		var cloud: bool = piece["kind"] == KIND_CLOUD
		var size: float = piece["size"] * (1.0 + 2.0 * t if cloud else 1.0 - 0.25 * t)
		# Les bouts de membrane (voir `food.gdshader`) sont plus longs que les flocons.
		if not cloud and piece["seed"] > 0.78:
			size *= 1.25
		var spin: float = piece["seed"] * TAU + piece["age"] * (piece["seed"] - 0.5)
		# Le second nombre est ici l'opacité : pleine au début, diluée à la fin.
		var opacity := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.7, 1.0, t))
		var place := Transform2D(spin, Vector2.ONE * size, 0.0, piece["pos"])
		multimesh.set_instance_transform_2d(i, place)
		multimesh.set_instance_color(i, piece["tone"])
		multimesh.set_instance_custom_data(i, Color(piece["seed"], opacity, piece["kind"], 0.0))
