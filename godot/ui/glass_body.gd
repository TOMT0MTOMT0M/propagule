extends Node2D
## Corps de verre : dessine en une fois les vésicules d'une colonie.
## Chaque vésicule suit un `Control` ; les voisines fusionnent dans le shader.

const Membrane := preload("res://ui/membrane.gd")
const MAX_SHAPES := 16
## Gonflement du focus, en pixels, et ressort qui l'anime (un léger dépassement, puis calme).
const SWELL := 4.0
const STIFFNESS := 420.0
const DAMPING := 24.0
const PRESS_KICK := -26.0

var _followed: Array[Dictionary] = []
var _shapes := PackedVector4Array()
var _traits := PackedVector4Array()
## Tout ce que le corps couvre : ne sert qu'au point de mesure.
var _bounds := Rect2()
## Ce qui est dessiné : un rectangle par groupe de vésicules voisines, jamais deux l'un sur l'autre.
var _patches: Array[Rect2] = []
## Rectangles bruts des vésicules visibles, repris d'une image à l'autre sans rien allouer.
var _areas: Array[Rect2] = []
var _ink: ShaderMaterial
var _lead: Node2D
var _probe := Vector2(-1.0, -1.0)


func _init() -> void:
	material = Membrane.make_material()
	_areas.resize(MAX_SHAPES)


## Réglages du verre : voir les `uniform` de `glass.gdshader`.
func tune(settings: Dictionary) -> void:
	for key: String in settings:
		material.set_shader_parameter(key, settings[key])


## Encre des textes posés sur ce corps : elle bascule en même temps que le verre.
func share_ink(ink: ShaderMaterial) -> void:
	_ink = ink


## Impose l'encre et son verre : 1 claire, 0 sombre, -1 au choix du shader (`ink_memory.gd`).
func hold(night: float) -> void:
	material.set_shader_parameter("held", night)
	if _ink != null:
		_ink.set_shader_parameter("held", night)


## Reprend le point de mesure d'un autre corps au lieu du sien.
func follow_probe(other: Node2D) -> void:
	_lead = other


## `corner` : rayon des coins, négatif pour une forme toute ronde. `bulge` : côtés bombés.
func follow(control: Control, corner := -1.0, bulge := 0.0) -> void:
	assert(_followed.size() < MAX_SHAPES)
	(
		_followed
		. append(
			{
				"control": control,
				"corner": corner,
				"bulge": bulge,
				"focus": 0.0,
				"speed": 0.0,
				"wanted": 0.0,
				"level": -1.0,
			}
		)
	)


func set_focus(control: Control, on: bool) -> void:
	var state := _find(control)
	state["wanted"] = 1.0 if on else 0.0
	if Membrane.reduced:
		state["focus"] = state["wanted"]


func set_level(control: Control, level: float) -> void:
	_find(control)["level"] = level


func press(control: Control) -> void:
	if not Membrane.reduced:
		_find(control)["speed"] += PRESS_KICK * 0.5


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_spring(minf(delta, 0.033))
		_refresh()
		_aim_probe()


func _draw() -> void:
	for patch in _patches:
		draw_rect(patch, Color.WHITE)


func _find(control: Control) -> Dictionary:
	for state in _followed:
		if state["control"] == control:
			return state
	push_error("MEMBRANE: %s is not part of this body" % control)
	return {}


func _spring(delta: float) -> void:
	for state in _followed:
		var gap: float = state["wanted"] - state["focus"]
		if absf(gap) < 0.001 and absf(state["speed"]) < 0.01:
			state["focus"] = state["wanted"]
			state["speed"] = 0.0
			continue
		state["speed"] += (gap * STIFFNESS - state["speed"] * DAMPING) * delta
		state["focus"] += state["speed"] * delta


func _aim_probe() -> void:
	var lead: Node2D = self if _lead == null else _lead
	var middle: Vector2 = lead.get_global_transform_with_canvas() * lead._bounds.get_center()
	var at := (middle / get_viewport_rect().size).clamp(Vector2.ZERO, Vector2.ONE)
	if at.is_equal_approx(_probe):
		return
	_probe = at
	material.set_shader_parameter("probe", at)
	if _ink != null:
		_ink.set_shader_parameter("probe", at)


func _refresh() -> void:
	var shapes := PackedVector4Array()
	var traits := PackedVector4Array()
	shapes.resize(MAX_SHAPES)
	traits.resize(MAX_SHAPES)
	var bounds := Rect2()
	var count := 0
	var here := get_global_transform().affine_inverse()
	for state in _followed:
		var control: Control = state["control"]
		if not control.is_visible_in_tree():
			continue
		var area: Rect2 = here * control.get_global_transform() * Rect2(Vector2.ZERO, control.size)
		var focus: float = state["focus"]
		var half := area.size * 0.5 + Vector2.ONE * SWELL * focus
		var corner: float = state["corner"]
		corner = minf(half.x, half.y) if corner < 0.0 else minf(corner, minf(half.x, half.y))
		# Une petite pièce se bombe moins : sinon ses épaules marquent un angle.
		var bulge: float = state["bulge"] * clampf(half.x / 190.0, 0.3, 1.0)
		var middle := area.get_center()
		shapes[count] = Vector4(middle.x, middle.y, half.x, half.y)
		traits[count] = Vector4(corner, clampf(focus, 0.0, 1.0), state["level"], bulge)
		bounds = area if count == 0 else bounds.merge(area)
		_areas[count] = area
		count += 1
	if shapes == _shapes and traits == _traits:
		return
	_shapes = shapes
	_traits = traits
	material.set_shader_parameter("shape_count", count)
	material.set_shader_parameter("shapes", shapes)
	material.set_shader_parameter("traits", traits)
	_bounds = bounds.grow(Membrane.BLEED)
	var patches: Array[Rect2] = []
	for i in count:
		_add_patch(patches, _areas[i].grow(Membrane.BLEED))
	if patches != _patches:
		_patches = patches
		queue_redraw()


## Fusionne `patch` avec ceux qu'il touche, puis le résultat avec les autres, jusqu'à ce que plus
## rien ne se touche : deux rectangles superposés mélangeraient deux fois le verre.
static func _add_patch(patches: Array[Rect2], patch: Rect2) -> void:
	var i := 0
	while i < patches.size():
		if patches[i].intersects(patch, true):
			patch = patch.merge(patches[i])
			patches.remove_at(i)
			i = 0
		else:
			i += 1
	patches.append(patch)
