extends Node3D
## Nœud « WeatherDirector » : la météo à ajouter à n'importe quelle scène 3D (`weather_director.tscn`).
## Il porte le directeur (état, règles provisoires) et le rendu, suit la caméra active et relaie les
## signaux pour le son. Ajouter `preload("res://weather/weather_director.tscn").instantiate()`.

signal thunder(distance: float, loudness: float)
signal rain_level(level: float)
signal wind_level(level: float)
signal weather_changed(kind: String)
signal lightning_struck(at: Vector3, distance: float, thunder_delay: float)
signal rare_event(id: StringName, data: Dictionary)

const Globals := preload("globals.gd")
const Director := preload("director.gd")
const Renderer := preload("renderer.gd")

const EVENTS := ["aurora", "rainbow", "halo", "meteorite", "shooting_star", "meteor_shower"]

@export var site := "rues_basses"
@export var kind := "clear"
@export var day := 100.0
@export var hour := 16.0
@export var seed_value := 7
## Le temps évolue seul selon le climat du site.
@export var automatic := true
## false si la scène a déjà son ciel et son soleil (détecté aussi tout seul).
@export var manage_sky := true

## Caméra imposée ; sinon la caméra active de la vue.
var camera: Camera3D
var director: Node = Director.new()
var renderer: Node3D = Renderer.new()


func _init() -> void:
	name = "WeatherDirector"
	Globals.ensure()


func _ready() -> void:
	director.automatic = automatic
	director.minutes_per_second = 1.0 if automatic else 0.0
	director.setup(seed_value, site, day, hour)
	director.thunder.connect(thunder.emit)
	director.rain_level.connect(rain_level.emit)
	director.wind_level.connect(wind_level.emit)
	director.weather_changed.connect(weather_changed.emit)
	director.lightning_struck.connect(lightning_struck.emit)
	director.rare_event.connect(rare_event.emit)
	add_child(director)
	add_child(renderer)
	if get_world_3d().environment != null:
		manage_sky = false
	renderer.manage_sky = manage_sky
	renderer.setup(director, camera if camera != null else get_viewport().get_camera_3d())
	force(kind)


func _process(_delta: float) -> void:
	renderer.camera = camera if camera != null else get_viewport().get_camera_3d()


func set_site(id: String) -> void:
	site = id
	director.site = id
	director.state.temperature = director.base_temperature()
	force(director.kind)


## 0 printemps, 1 été, 2 automne, 3 hiver (dans l'hémisphère du site).
func set_season(index: int) -> void:
	var south := 182.0 if director.latitude() < 0.0 else 0.0
	director.day = fposmod((posmod(index, 4) + 0.5) * 91.3 + 80.0 - south, 365.0)
	director.state.temperature = director.base_temperature()
	force(director.kind)


func set_hour(value: float) -> void:
	director.hour = fposmod(value, 24.0)


## Un temps (« clear », « cloudy », « overcast », « precip », « storm », « thunder », « fog »), un raccourci
## (« rain », « snow », « blizzard », « lightning ») ou un événement rare (voir `EVENTS`).
func force(wanted: String, instant := true) -> void:
	if wanted == "lightning":
		var ahead: Vector3 = -renderer.camera.global_basis.z if renderer.camera != null else Vector3.FORWARD
		director.strike(director.listener + ahead * 500.0)
	elif wanted in EVENTS:
		# Sans caméra, rien à montrer.
		if renderer.camera == null:
			return
		var data := {}
		if wanted == "meteorite":
			var at: Vector3 = renderer.camera.global_position - renderer.camera.global_basis.z * 12.0
			at.y = renderer._ground_at(at.x, at.z)
			data = {"at": at}
		director.rare_event.emit(StringName(wanted), data)
	elif wanted == "rain":
		director.state.temperature = maxf(director.state.temperature, 6.0)
		director.force("precip", instant)
	elif wanted in ["snow", "blizzard"]:
		director.force("precip" if wanted == "snow" else "storm", instant)
		if director.state.rain > 0.0:
			director.state.snowfall = director.state.rain
			director.state.rain = 0.0
			director.state.temperature = -4.0
			director.state.snow_depth = 0.14
			director.state.ice = 1.0
	else:
		director.force(wanted, instant)


## Carte du sol pour couper la pluie sous terre et les abris, poser les impacts et la chasse-neige.
## `height(x, z) -> y` ; `roof(x, z) -> y` facultatif (dessus d'un abri). Carré de `size` m centré en `center`.
func set_ground(height: Callable, center := Vector2.ZERO, size := 64.0, roof := Callable(), resolution := 256) -> void:
	renderer.ground_height = height
	var data := PackedFloat32Array()
	data.resize(resolution * resolution * 2)
	for j in resolution:
		for i in resolution:
			var x := center.x + ((i + 0.5) / resolution - 0.5) * size
			var z := center.y + ((j + 0.5) / resolution - 0.5) * size
			var y: float = height.call(x, z)
			data[(j * resolution + i) * 2] = y
			data[(j * resolution + i) * 2 + 1] = maxf(y, roof.call(x, z)) if roof.is_valid() else y
	var image := Image.create_from_data(resolution, resolution, false, Image.FORMAT_RGF, data.to_byte_array())
	Globals.put(&"wx_height_map", ImageTexture.create_from_image(image))
	Globals.put(&"wx_frame", Vector3(center.x, center.y, size))
