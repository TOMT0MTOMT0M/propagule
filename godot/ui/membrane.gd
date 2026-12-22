extends RefCounted
## Langage « Membrane » : encre, qualité du verre, lumière et temps communs à toute l'interface.

enum Quality { MINIMAL, LIGHT, FULL }

const GLASS := preload("res://shaders/ui/glass.gdshader")
const INK_SHADER := preload("res://shaders/ui/ink.gdshader")
const LEVEL_LINE := "#define GLASS_LEVEL 2"
const INK := Color(0.10, 0.12, 0.11)
const AMBER := Color(1.0, 0.72, 0.30)
const LIGHT_ANGLE := -2.2
## Marge du rectangle dessiné autour d'une colonie : l'ombre et le gonflement y tiennent.
const BLEED := 60.0
const SOLID := 0.93

static var quality := Quality.FULL
static var reduced := false
static var contrast := false

static var _variants := {}
static var _materials: Array[WeakRef] = []


## Un matériau par colonie, tous sur le même shader compilé.
static func make_material(base: Shader = GLASS) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.set_meta(&"base", base)
	made.shader = _variant(base, quality)
	_materials.append(weakref(made))
	_apply(made)
	return made


static func set_quality(value: Quality) -> void:
	quality = value
	for material in _alive():
		material.shader = _variant(material.get_meta(&"base"), value)


## Réduit la transparence et les animations d'un même geste.
static func set_reduced(on: bool) -> void:
	reduced = on
	for material in _alive():
		_apply(material)


## Verre dense partout, sans toucher aux animations.
static func set_contrast(on: bool) -> void:
	contrast = on
	for material in _alive():
		_apply(material)


## `drift` : déplacement de la vue, qui fait glisser doucement les reflets.
static func advance(clock: float, drift: Vector2) -> void:
	if reduced:
		return
	var angle := LIGHT_ANGLE
	if quality == Quality.FULL:
		angle += 0.22 * sin(drift.x * 0.012) + 0.16 * sin(drift.y * 0.015)
	for material in _alive():
		material.set_shader_parameter("clock", clock)
		material.set_shader_parameter("light_angle", angle)


## Donne l'encre adaptative à tout ce qui est écrit ou dessiné sous `node`.
static func ink(node: CanvasItem, material: ShaderMaterial) -> void:
	for child in node.get_children():
		if child is Control:
			child.material = material
			ink(child, material)


static func seconds(wanted: float) -> float:
	return 0.0 if reduced else wanted


static func _apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("solidity", SOLID if reduced or contrast else 0.0)
	material.set_shader_parameter("life", 0.0 if reduced else 1.0)


static func _alive() -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	var kept: Array[WeakRef] = []
	for held in _materials:
		var material: ShaderMaterial = held.get_ref()
		if material != null:
			found.append(material)
			kept.append(held)
	_materials = kept
	return found


static func _variant(base: Shader, value: Quality) -> Shader:
	if value == Quality.FULL:
		return base
	var key := [base, value]
	if not _variants.has(key):
		var made := Shader.new()
		made.code = base.code.replace(LEVEL_LINE, "#define GLASS_LEVEL %d" % value)
		_variants[key] = made
	return _variants[key]
