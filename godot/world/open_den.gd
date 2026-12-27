extends Node3D
## Le gîte du monde ouvert : celui de la rive (`den.gd`, `landscape/shelter.gd`) posé où la règle le
## dit. Ce nœud tient la place du paysage pour ces deux-là : il répond à leurs appels avec le sol
## ouvert, et range leurs parois dans les solides que lisent le corps et la caméra.

const Den := preload("res://shore/den.gd")
const Matter := preload("res://landscape/matter.gd")
const OpenGround := preload("res://world/open_ground.gd")
const Remains := preload("res://landscape/remains.gd")
const OpenDenRoom := preload("res://world/open_den_room.gd")
const Shapes := preload("res://landscape/shapes.gd")
const Shelter := preload("res://landscape/shelter.gd")
const STEP_MM := int(OpenGround.STEP) * 1000
## Loin d'ici, les parois ne sont pas dans les solides (m).
const NEAR := 200.0
## Rang de la glace dans les biomes de `WorldGround.heard`.
const ICE := 0

## Du toit au dessus des racines qui le portent, et de l'abri à l'extérieur des parois (m).
const ROOF_THICK := 0.4
const WALL_THICK := 0.6

var ground: Node3D
var den: Den
var _remains := Remains.new()
var _land: Node3D
var _kit: Shelter.Kit
var _at := Vector2i.ZERO
var _walled := false


func _init(land: Node3D, wanted: Den) -> void:
	_land = land
	ground = land.ground
	den = wanted
	den.room = OpenDenRoom.new()
	_remains._ground = ground
	_remains._layers = land._solids[0]
	_remains._detail = land._solids[1]
	_remains.obstacles = land._remains.obstacles
	_remains.obstacles.setup(ground)
	for k in 4:
		_remains.rocks.append(Shapes.boulder(100 + k, 0.16, 6, 3))
		_remains.pebbles.append(Shapes.boulder(200 + k, 0.10, 4, 2))


## `at` : place dans le monde (mm) ; `mouth` : cap de l'entrée. Le sol doit être posé autour.
func build(at: Vector2i, mouth: float) -> void:
	_at = at
	den.mouth = Vector2.from_angle(mouth)
	_place()
	add_child(den)
	den.furnish(self)
	_walled = true


func clear_brush(_spot: Vector2, _reach: float) -> void:
	pass


func add_block(_spot: Vector2, _radius: float) -> void:
	pass


func build_shelter(_den: Node3D) -> bool:
	_kit = Shelter.Kit.new()
	_kit.land = self
	_kit.den = den
	_kit.mouth = Vector3(den.mouth.x, 0.0, den.mouth.y)
	_kit.side = Vector3(-_kit.mouth.z, 0.0, _kit.mouth.x)
	_kit.rng.seed = 5100
	_kit.noise.seed = 5101
	_kit.noise.frequency = 0.38
	_kit.noise.fractal_octaves = 3
	if _is_cold():
		_kit.ice()
	else:
		_kit.roots()
	_kit.file_walls()
	return true


func _is_cold() -> bool:
	var shares: PackedFloat32Array = ground.source.call("heard", _at.x, _at.y).get("biomes", [])
	return not shares.is_empty() and shares[ICE] > 0.5


func _place() -> void:
	var local := to_local_place(_at)
	den.place = local
	var level: float = ground.source.call("height_mm", _at.x, _at.y) / 1000.0
	den.position = Vector3(local.x, level, local.y)
	# Sous ce toit, aucune tache de lune (`moon_gap`, `cloud_light.gdshaderinc`) : il est plein.
	var top: float = level + float(Shelter.ROOF["ice" if _is_cold() else "roots"]) + ROOF_THICK
	RenderingServer.global_shader_parameter_set(&"moon_roof", Vector4(local.x, local.y, Shelter.COVER + WALL_THICK, top))


## Une place du monde (mm) dans le repère de Godot, au tour le plus proche.
func to_local_place(at: Vector2i) -> Vector2:
	const TURN := 64512000
	var by: Vector2i = at - ground.anchor * STEP_MM
	by.x = posmod(by.x + TURN / 2, TURN) - TURN / 2
	return Vector2(by) / 1000.0


## L'origine a bougé : le gîte la suit, ses parois se rangent à nouveau quand on est près.
func recentre() -> void:
	if den.get_parent() != self:
		return
	_place()
	_remains.obstacles.drop(den)
	for child in den.get_children():
		_remains.obstacles.drop(child)
		var node := child as MeshInstance3D
		if node != null and node.material_override is ShaderMaterial:
			var skin: ShaderMaterial = node.material_override
			if skin.get_shader_parameter("den_at") != null:
				skin.set_shader_parameter("den_at", den.position)
	_walled = false


func follow(player: Vector2, night: float) -> void:
	den.daylight(night)
	if not _walled and player.distance_to(den.place) < NEAR:
		_walled = true
		_kit.file_walls()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"moon_roof", Vector4.ZERO)
	_remains.free()
