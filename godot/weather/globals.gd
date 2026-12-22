extends RefCounted
## Paramètres globaux de shader `wx_*` : la seule interface de rendu entre la météo et le reste du jeu.
## Ajoutés à l'exécution s'ils manquent dans project.godot ; appeler `ensure()` AVANT de charger un shader qui les lit.

const FLOATS := [
	"wx_wetness", "wx_rain", "wx_snowfall", "wx_snow", "wx_snow_depth", "wx_puddle", "wx_ice",
	"wx_cloud", "wx_fog", "wx_gust", "wx_temp", "wx_flash", "wx_river",
]


const NO_GROUND := -10000.0

static var _ready_done := false
static var _kept: Array[Texture2D] = []


static func ensure() -> void:
	if _ready_done:
		return
	_ready_done = true
	for name: String in FLOATS:
		_add(name, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	_add("wx_wind", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(1.0, 0.0, 0.0))
	# Décor fourni par la scène : R = hauteur du sol, G = hauteur de l'abri (égale au sol à découvert).
	# Sans décor : sol très bas, donc rien n'est abrité ni coupé.
	var flat := Image.create_empty(4, 4, false, Image.FORMAT_RGF)
	flat.fill(Color(NO_GROUND, NO_GROUND, 0.0))
	_texture("wx_height_map", ImageTexture.create_from_image(flat))
	# Centre x, centre z, côté en mètres.
	_add("wx_frame", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.0, 0.0, 64.0))
	# Traces dans la neige et la boue : R = enfoncement 0..1, même repère que wx_frame.
	var empty := Image.create_empty(4, 4, false, Image.FORMAT_RF)
	_texture("wx_track_map", ImageTexture.create_from_image(empty))


## project.godot déclare les textures sans image : on pose l'image neutre ici, avant le décor.
static func _texture(name: String, texture: Texture2D) -> void:
	_add(name, RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, texture)
	_kept.append(texture)
	if ProjectSettings.has_setting("shader_globals/" + name):
		RenderingServer.global_shader_parameter_set(name, texture)


## Un global déjà déclaré dans project.godot n'est pas ajouté une seconde fois.
static func _add(name: String, type: RenderingServer.GlobalShaderParameterType, value: Variant) -> void:
	if not ProjectSettings.has_setting("shader_globals/" + name):
		RenderingServer.global_shader_parameter_add(name, type, value)


static func put(name: StringName, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(name, value)
