extends MeshInstance3D
## La mer du monde ouvert : un plan au niveau 0, aussi large que le sol dessiné. Ni vagues, ni lacs,
## ni rivières : ils viendront avec l'eau de la carte.

const SHADER := preload("res://world/shaders/open_sea.gdshader")
## La plus grande part de sol visible autour du joueur, plus un pas du plan (m).
const HALF := 1536.0
const STRIDE := 48.0


## `matter` : celle où la lumière du jour et la météo écrivent.
func wear(matter: ShaderMaterial) -> void:
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * HALF * 2.0
	mesh = sheet
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	gi_mode = GI_MODE_DISABLED
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.022
	noise.fractal_octaves = 3
	var ripples := NoiseTexture2D.new()
	ripples.width = 256
	ripples.height = 256
	ripples.noise = noise
	ripples.seamless = true
	ripples.as_normal_map = true
	ripples.bump_strength = 6.0
	ripples.generate_mipmaps = true
	matter.shader = SHADER
	matter.set_shader_parameter("ripples", ripples)
	material_override = matter


## Suit le joueur par pas entiers, dans le repère de Godot : le motif, lui, tient au monde.
func follow(eye: Vector2) -> void:
	var at := (eye / STRIDE).round() * STRIDE
	if position.x != at.x or position.z != at.y:
		position = Vector3(at.x, 0.0, at.y)
