extends Node3D
## Le sol sous les bêtes lointaines. Celui qui porte s'arrête à une centaine de mètres du joueur :
## au-delà, on pose une dalle de plus sous chaque bête. Étendu par `open_herds.gd`.

const OpenGround := preload("res://world/open_ground.gd")
const OpenLand := preload("res://world/open_land.gd")

## Marge de sol autour d'une bête (m).
const MARGIN := 3.0
const TILE := OpenGround.TILE
const PER_ANCHOR: int = OpenGround.PER_STEP[OpenGround.FINE] * OpenGround.SPLIT

var _land: OpenLand
## Dalles de collision posées ici : numéro de dalle dans le monde -> corps ; et celles à reprendre.
var _slabs := {}
var _spare: Array[StaticBody3D] = []


## Pose les dalles qui manquent sous ces places, une par image, et reprend celles qui ne portent
## plus personne. Les hauteurs sont celles du sol déjà là, donc celles des règles.
func _lay_slabs(places: Array[Vector2]) -> void:
	var needed := {}
	for at in places:
		for index in _tiles_of(at):
			if not _land.ground.bears(_middle_of(index)):
				needed[index] = true
	for index: Vector2i in _slabs.keys():
		if not needed.has(index):
			_spare.append(_slabs[index])
			_slabs[index].position.y = -2.0e4
			_slabs.erase(index)
	for index: Vector2i in needed:
		if not _slabs.has(index) and _lay_slab(index):
			return


func _lay_slab(index: Vector2i) -> bool:
	var parent := Vector2i((Vector2(index) / OpenGround.SPLIT).floor())
	var chunk: Dictionary = _land.ground.chunks[OpenGround.FINE].get(parent, {})
	if not chunk.has("heights"):
		return false
	var slab: StaticBody3D = _spare.pop_back() if not _spare.is_empty() else _new_slab()
	var first := (index - parent * OpenGround.SPLIT) * (OpenGround.SLAB_POINTS - 1)
	var field: HeightMapShape3D = (slab.get_child(0) as CollisionShape3D).shape
	field.map_data = _land.ground.source.call("slab", chunk["heights"], first.x, first.y)
	var middle := _middle_of(index)
	slab.position = Vector3(middle.x, 0.0, middle.y)
	slab.force_update_transform()
	_slabs[index] = slab
	return true


## Comme celles de `open_ground.gd`.
func _new_slab() -> StaticBody3D:
	var slab := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var field := HeightMapShape3D.new()
	field.map_width = OpenGround.SLAB_POINTS
	field.map_depth = OpenGround.SLAB_POINTS
	holder.shape = field
	slab.add_child(holder)
	slab.scale = Vector3.ONE * OpenGround.PITCH[OpenGround.FINE]
	add_child(slab)
	return slab


## Dalles que touche une bête à cette place.
func _tiles_of(at: Vector2) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var index: Vector2i = (
			Vector2i(((at + side * MARGIN) / TILE).floor()) + _land.ground.anchor * PER_ANCHOR
		)
		if not index in found:
			found.append(index)
	return found


func _middle_of(index: Vector2i) -> Vector2:
	return (Vector2(index - _land.ground.anchor * PER_ANCHOR) + Vector2.ONE * 0.5) * TILE


func _bears(at: Vector2) -> bool:
	for index in _tiles_of(at):
		if not _slabs.has(index) and not _land.ground.bears(_middle_of(index)):
			return false
	return true


## Le sol se décale avec l'origine.
func _shift_slabs(shift: Vector3) -> void:
	for slab: StaticBody3D in _slabs.values():
		slab.position -= shift
		# La collision doit suivre avant le premier rayon de cette image.
		slab.force_update_transform()
