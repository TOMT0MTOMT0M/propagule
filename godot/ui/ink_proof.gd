extends Node
## Preuve de lecture : l'encre et le verre sur des fonds unis, de sombre à clair, mesurés à l'image.
##
##   godot --path godot --windowed --resolution 1920x1080 res://ui/ink_proof.tscn --
##     --out=<dossier> [--glass=0|1|2] [--back=<image>,<image>…]
##
## Contraste (WCAG) de l'invite, du souffle, du cadran et d'une phrase. Rend `INK: PASS` si aucun ne
## passe sous `LEAST`. Puis un fond qui oscille autour du seuil : `INK-SWAY: PASS` si l'encre ne
## change pas de camp à l'image, et si la relecture du fond répond (`ink_memory.gd`).
## `--back` : une image du HUD du monde et des écrans de la cellule sur chacune.

const Chips := preload("res://game/chips.gd")
const Fonts := preload("res://ui/fonts.gd")
const GameUi := preload("res://game/game_ui.gd")
const Hud := preload("res://shore/shore_hud.gd")
const Membrane := preload("res://ui/membrane.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const LEAST := 4.5
## Fond oscillant : images, une mesure toutes les tant, amplitude, période (en images).
const SWAY := 480
const SWAY_STEP := 6
const SWAY_WIDE := 0.05
const SWAY_LONG := 90.0
const LUMAS: Array[float] = [
	0.03,
	0.06,
	0.1,
	0.2,
	0.28,
	0.3,
	0.31,
	0.32,
	0.33,
	0.34,
	0.35,
	0.36,
	0.38,
	0.4,
	0.45,
	0.49,
	0.51,
	0.55,
	0.6,
	0.7,
	0.8,
	0.9
]
const SCREENS: Array[StringName] = [&"hud", &"home", &"pause", &"options"]
const CELL := {"tier": 2, "energy": 0.7, "growth": 0.62, "charges": [1.0, 0.45, 0.7]}
const WORLD := {
	"wounded": false, "hunger": 0.35, "thirst": 0.3, "heat": 0.9, "hour": 0.4, "drowning": 0.0
}

var _out := ""
var _backs := PackedStringArray()
var _plain := ColorRect.new()
var _picture := TextureRect.new()
var _layer := CanvasLayer.new()
var _hud := Hud.new()
var _notice := Chips.new([&"notice"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _least := INF


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		match parts[0]:
			"out":
				_out = parts[1]
			"glass":
				Membrane.set_quality(int(parts[1]) as Membrane.Quality)
			"back":
				_backs = parts[1].split(",")
	Fonts.dress(THEME)
	var under := CanvasLayer.new()
	under.layer = -5
	add_child(under)
	for back: Control in [_plain, _picture]:
		back.size = Vector2(1920, 1080)
		under.add_child(back)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.layer = 19
	add_child(_layer)
	var root := Control.new()
	root.theme = THEME
	root.size = Vector2(1920, 1080)
	_layer.add_child(root)
	root.add_child(_hud)
	root.add_child(_notice)
	_hud.size = root.size
	_hud.coach("under", false)
	_notice.steady()
	_notice.say(&"notice", "Tu as soif. Le repère mène à l'eau douce.")
	_run()


func _process(_delta: float) -> void:
	_hud.show_state(WORLD, 0.7)
	_notice.position = Vector2((1920.0 - _notice.size.x) * 0.5, 34.0)


func _run() -> void:
	await _wait(100)
	for luma in LUMAS:
		_plain.color = Color(luma, luma, luma)
		await _wait(3)
		await RenderingServer.frame_post_draw
		_measure(luma, get_viewport().get_texture().get_image())
	print("INK: %s, least contrast %.1f" % ["PASS" if _least >= LEAST else "FAIL", _least])
	await _sway()
	for back in _backs:
		await _show_on(back)
	get_tree().quit()


func _sway() -> void:
	_plain.color = Color(0.3, 0.3, 0.3)
	await _wait(60)
	var turns := 0
	var was := 1.0
	var least := INF
	for i in SWAY:
		var luma := Hud.InkMemory.MIDDLE + SWAY_WIDE * sin(TAU * i / SWAY_LONG)
		_plain.color = Color(luma, luma, luma)
		await get_tree().process_frame
		if i % SWAY_STEP > 0:
			continue
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var label: Control = _hud._gauges[&"breath"]
		var area := Rect2i(label.global_position + Vector2(22.0, 10.0), Vector2(60.0, 24.0))
		least = minf(least, _contrast(image, area))
		var side := _ink_side(image, area)
		turns += int(side != was)
		was = side
	var night: float = _hud._memory.night
	var told := [turns, least, "répond" if night >= 0.0 else "MUETTE"]
	var good := turns == 0 and least >= LEAST and night == 1.0
	print(
		"INK-SWAY: %s, " % ["PASS" if good else "FAIL"] + "%d turns, least %.1f, memory %s" % told
	)


## 1 si les lettres sont plus claires que le verre, 0 sinon.
func _ink_side(image: Image, area: Rect2i) -> float:
	var lights: Array[float] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			lights.append(image.get_pixel(x, y).get_luminance())
	lights.sort()
	var last := lights.size() - 1
	var glass := lights[last / 2]
	return 1.0 if lights[int(last * 0.99)] - glass > glass - lights[int(last * 0.01)] else 0.0


func _measure(luma: float, image: Image) -> void:
	var dial: Rect2 = Rect2(_hud._dial.position + Vector2(56.0, 46.0), Vector2(60.0, 20.0))
	var label: Control = _hud._gauges[&"breath"]
	var places := {
		"invite": _hud._prompt._labels[&"act"].get_global_rect().grow_individual(-24, -8, -24, -8),
		"souffle": Rect2(label.global_position + Vector2(22.0, 10.0), Vector2(60.0, 24.0)),
		"cadran": dial,
		"phrase": _notice._labels[&"notice"].get_global_rect().grow_individual(-24, -8, -24, -8),
	}
	var told := "INK: %.2f" % luma
	for title: String in places:
		var found := _contrast(image, Rect2i(places[title]))
		_least = minf(_least, found)
		told += "  %s %.1f" % [title, found]
	print(told)


## Le verre est la clarté du milieu ; l'encre, ce qui s'en écarte le plus.
func _contrast(image: Image, area: Rect2i) -> float:
	var lights: Array[float] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var linear := image.get_pixel(x, y).srgb_to_linear()
			lights.append(linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722)
	lights.sort()
	var last := lights.size() - 1
	var glass := lights[last / 2]
	var dark := lights[int(last * 0.01)]
	var clear := lights[int(last * 0.99)]
	return maxf((glass + 0.05) / (dark + 0.05), (clear + 0.05) / (glass + 0.05))


func _show_on(path: String) -> void:
	_picture.texture = ImageTexture.create_from_image(Image.load_from_file(path))
	var title := path.get_file().get_basename()
	await _wait(20)
	await _shot(title + "-monde")
	_layer.hide()
	var ui := GameUi.new()
	add_child(ui)
	# Le jeu remplit toujours l'accueil avant de l'ouvrir.
	ui.home().offer("")
	for screen in SCREENS:
		ui.open(&"none")
		await _wait(15)
		ui.open(screen)
		for i in 50:
			ui.show_state(CELL, Vector2.ZERO)
			await get_tree().process_frame
		await _shot("%s-%s" % [title, screen])
	ui.queue_free()
	_layer.show()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(title + ".png"))
