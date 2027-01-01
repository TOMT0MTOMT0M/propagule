class_name VideoSettings
## Réglages vidéo du joueur, enregistrés avec les autres options (`user://settings.cfg`,
## section `video`). Ce fichier porte l'enregistrement et ce qui relève de la fenêtre et du
## moteur (netteté de la 3D, limite d'images, synchronisation verticale, plein écran).
## Les effets du paysage (ombres, GI, herbe, reflets...) sont rangés ici sous leur nom et
## appliqués par la scène qui les possède : elle lit `value("<clé>", <valeur du préréglage>)`.

const Prefs := preload("res://ui/prefs.gd")
const PATH := Prefs.SETTINGS
const SECTION := "video"
## Préréglages de détail, dans l'ordre de `PROFILES` du paysage.
const PRESETS: Array[String] = ["bas", "moyen", "eleve", "ultra"]
## Netteté : part de la résolution de la fenêtre à laquelle la 3D est calculée.
const SHARPNESS := {"performance": 0.59, "equilibree": 0.77, "nette": 1.0}
const DEFAULTS := {
	"preset": "eleve",
	"scale": 1.0,
	"max_fps": 0,
	"vsync": true,
	"fullscreen": false,
}

static var _values := {}
static var _loaded := false
static var _hub: RefCounted


## Signal `changed(key: String)` émis après chaque réglage modifié (clé vide : préréglage
## changé, tout relire). Une scène s'y branche : `VideoSettings.changed().connect(_on_video)`.
static func changed() -> Signal:
	if _hub == null:
		_hub = RefCounted.new()
		_hub.add_user_signal("changed", [{"name": "key", "type": TYPE_STRING}])
	return Signal(_hub, "changed")


static func value(key: String, fallback: Variant = null) -> Variant:
	_load()
	var usual: Variant = DEFAULTS.get(key, fallback)
	if not _values.has(key):
		return usual
	return _values[key] if usual == null else Prefs.fit(_values[key], usual)


## Vrai si le joueur a réglé cette clé lui-même (elle prime alors sur le préréglage).
static func has(key: String) -> bool:
	_load()
	return _values.has(key)


## `write` : faux pour un essai, que le fichier ne doit pas garder si le jeu se ferme.
static func put(key: String, wanted: Variant, write := true) -> void:
	_load()
	_values[key] = wanted
	if write:
		Prefs.put(PATH, SECTION, key, wanted)
	apply()
	changed().emit(key)


## Oublie un réglage séparé : la clé reprend la valeur du préréglage.
static func forget(key: String) -> void:
	_load()
	_values.erase(key)
	Prefs.change(
		PATH,
		func(file: ConfigFile) -> void:
			if file.has_section_key(SECTION, key):
				file.erase_section_key(SECTION, key)
	)
	changed().emit(key)


## Choisir un préréglage efface les réglages séparés des effets ; fenêtre et netteté restent.
static func choose_preset(preset: String) -> void:
	_load()
	for key: String in _values.keys():
		if not DEFAULTS.has(key):
			_values.erase(key)
	_values["preset"] = preset
	Prefs.change(
		PATH,
		func(file: ConfigFile) -> void:
			file.set_value(SECTION, "preset", preset)
			for key: String in file.get_section_keys(SECTION):
				if not DEFAULTS.has(key):
					file.erase_section_key(SECTION, key)
	)
	changed().emit("")


static func preset_index() -> int:
	return maxi(PRESETS.find(str(value("preset"))), 0)


## Applique ce qui relève de la fenêtre et du moteur. La netteté s'applique à `viewport`
## s'il est donné (FSR 2 gardé à 100 % comme anticrénelage).
static func apply(viewport: Viewport = null) -> void:
	_load()
	# Limite d'images, synchronisation et plein écran ne sont touchés que si le joueur les a
	# réglés : un `--max-fps` de lancement ou un banc de mesure garde la main sinon.
	if has("max_fps"):
		Engine.max_fps = int(value("max_fps"))
	if has("vsync"):
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if bool(value("vsync")) else DisplayServer.VSYNC_DISABLED
		)
	if has("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		if bool(value("fullscreen")) != full:
			DisplayServer.window_set_mode(
				(
					DisplayServer.WINDOW_MODE_FULLSCREEN
					if bool(value("fullscreen"))
					else DisplayServer.WINDOW_MODE_WINDOWED
				)
			)
	if viewport != null:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		viewport.scaling_3d_scale = clampf(float(value("scale")), 0.5, 1.0)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var file := Prefs.read(PATH)
	if not file.has_section(SECTION):
		return
	for key: String in file.get_section_keys(SECTION):
		var found: Variant = file.get_value(SECTION, key)
		# D'un autre genre que prévu : comme s'il n'était pas là.
		if not DEFAULTS.has(key) or Prefs.fits(found, DEFAULTS[key]):
			_values[key] = found
