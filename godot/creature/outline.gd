extends Control
## La silhouette pleine d'une bête, tirée de sa recette (spec 035, règles 43, 45 et 46). Le contour
## vient de `FaunaSim.outline` (Rust, `creature_mesh::outline`) ; ici on ne fait que le dessiner.
##
## Deux usages. Une bande de plusieurs bêtes : `read` une fois par bête, `row` pour l'échelle
## commune et les places, puis `ground` et `paint` dans le `_draw` de l'appelant. Une bête seule :
## ce `Control`, posé dans l'écran, avec `shape`.
##
## Un contour : `points` (mètres, `x` vers l'avant, `y` vers le haut, 0 au sol), `rings` (rang du
## premier point de chaque boucle, puis le total), `triangles`, `box` (tout ce qui est dessiné),
## `height` et `length` (le corps debout, sans aile ni voile). Vide : rien ne se dessine.

const Membrane := preload("res://ui/membrane.gd")
## Plus grand côté d'une bête à l'écran, au moins, en pixels.
const LEAST := 12.0
## Sous cette taille en pixels, le trait s'épaissit : une patte fine y ferait moins d'un pixel.
const SMALL := 60.0

## Le contour montré, rendu par `read`.
var shape := {}:
	set(value):
		shape = value
		queue_redraw()
## Opaque : le trait du bord recouvre le plein.
var tint := Membrane.PALE:
	set(value):
		tint = value
		queue_redraw()
## Pixels par mètre ; 0 : la plus grande échelle qui tient dans ce `Control`.
var zoom := 0.0:
	set(value):
		zoom = value
		queue_redraw()
## Tête à gauche au lieu de la droite.
var flip := false:
	set(value):
		flip = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if not is_drawn(shape):
		return
	var box: Rect2 = shape["box"]
	var pace := zoom if zoom > 0.0 else fit(shape, size)
	var middle := box.get_center().x * scale_of(shape, pace)
	var foot := Vector2(size.x * 0.5 + (middle if flip else -middle), size.y - 1.0)
	paint(self, shape, foot, pace, tint, flip)


## Le contour d'une recette, en quelques millisecondes : à garder, pas à redemander à chaque image.
## `veils` faux : les os d'une aile sans sa toile. Vide si la recette est illisible ou si le pont
## ne sait pas encore.
static func read(recipe: PackedByteArray, veils := true) -> Dictionary:
	if recipe.is_empty() or not ClassDB.class_exists("FaunaSim"):
		return {}
	if not ClassDB.class_has_method("FaunaSim", "outline"):
		return {}
	return ClassDB.class_call_static("FaunaSim", "outline", recipe, veils)


static func is_drawn(outline: Dictionary) -> bool:
	return outline.has("triangles") and not outline["triangles"].is_empty()


## L'échelle de cette bête quand l'échelle commune est `common`, en pixels par mètre : la même,
## sauf pour une bête qui ferait moins de `LEAST` pixels.
static func scale_of(outline: Dictionary, common: float) -> float:
	if not is_drawn(outline):
		return common
	var box: Rect2 = outline["box"]
	return maxf(common, LEAST / maxf(maxf(box.size.x, box.size.y), 0.001))


## La plus grande échelle à laquelle cette bête tient dans `room`.
static func fit(outline: Dictionary, room: Vector2) -> float:
	var box: Rect2 = outline["box"]
	var free := (room - Vector2(4.0, 4.0)).max(Vector2.ONE)
	return minf(free.x / maxf(box.size.x, 0.001), free.y / maxf(box.end.y, 0.001))


## Range des bêtes sur une ligne, à la même échelle : la plus haute fait `tall` pixels. Rend `zoom`
## (pixels par mètre), `feet` (abscisse du pied de chacune, à donner à `paint`), `slots` (`Rect2`
## de chacune, `y` vers le bas, 0 au sol : pour le curseur et la souris) et `width`. Une bête sans
## contour garde une place de `LEAST` pixels.
static func row(outlines: Array, tall: float, gap: float) -> Dictionary:
	var top := 0.0
	for outline: Dictionary in outlines:
		if is_drawn(outline):
			top = maxf(top, outline["box"].end.y)
	var common := tall / maxf(top, 0.001)
	var feet := PackedFloat32Array()
	var slots: Array[Rect2] = []
	var x := 0.0
	for outline: Dictionary in outlines:
		var slot := Rect2(x, -LEAST, LEAST, LEAST)
		var foot := x
		if is_drawn(outline):
			var pace := scale_of(outline, common)
			var box: Rect2 = outline["box"]
			foot = x - box.position.x * pace
			slot = Rect2(x, -box.end.y * pace, box.size.x * pace, box.end.y * pace)
		feet.append(foot)
		slots.append(slot)
		x = slot.end.x + gap
	return {"zoom": common, "feet": feet, "slots": slots, "width": maxf(x - gap, 0.0)}


## Dessine une bête, à appeler dans le `_draw` de `canvas`. `foot` : au sol, sous son corps.
## `common` : pixels par mètre. `color` opaque.
static func paint(
	canvas: CanvasItem,
	outline: Dictionary,
	foot: Vector2,
	common: float,
	color: Color,
	flipped := false
) -> void:
	if not is_drawn(outline):
		return
	var pace := scale_of(outline, common)
	var side := -pace if flipped else pace
	var placed := Transform2D(Vector2(side, 0.0), Vector2(0.0, -pace), foot)
	var points: PackedVector2Array = placed * (outline["points"] as PackedVector2Array)
	RenderingServer.canvas_item_add_triangle_array(
		canvas.get_canvas_item(), outline["triangles"], points, PackedColorArray([color])
	)
	# Le trait lisse le bord des triangles.
	var box: Rect2 = outline["box"]
	var width := 1.5 if maxf(box.size.x, box.size.y) * pace < SMALL else 1.0
	var rings: PackedInt32Array = outline["rings"]
	for k in rings.size() - 1:
		var ring := points.slice(rings[k], rings[k + 1])
		if ring.size() > 2:
			ring.append(ring[0])
			canvas.draw_polyline(ring, color, width, true)


## La ligne de sol, de `from` sur `length` pixels.
static func ground(canvas: CanvasItem, from: Vector2, length: float, color: Color) -> void:
	canvas.draw_line(from, from + Vector2(length, 0.0), color, 1.0, true)


## Une espèce éteinte : la barre courte qui ferme son trait de parenté. `from` et `to` : ce trait,
## `to` du côté de l'espèce éteinte. Le trait lui-même est à l'appelant.
static func end_bar(
	canvas: CanvasItem, from: Vector2, to: Vector2, color: Color, length := 14.0, width := 2.0
) -> void:
	var way := (to - from).normalized() if from != to else Vector2.RIGHT
	var half := way.orthogonal() * length * 0.5
	canvas.draw_line(to - half, to + half, color, width, true)
