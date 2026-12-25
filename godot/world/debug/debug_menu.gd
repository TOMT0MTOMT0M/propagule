extends CanvasLayer
## Monde ouvert de debug (`--world=open --debug`, `docs/systemes/debug-monde-ouvert.md`) : un menu
## (F1), la surimpression (F2) et les raccourcis. Chargé par `open_world.gd` seulement avec
## `--debug`. Aucune règle de jeu ici : il appelle ce qui existe.

const DebugMap := preload("res://world/debug/debug_map.gd")
const DebugCreatures := preload("res://world/debug/debug_creatures.gd")
const DebugTools := preload("res://world/debug/debug_tools.gd")
const Creature := preload("res://locomotion/creature.gd")
const OpenGround := preload("res://world/open_ground.gd")
const Soil := preload("res://world/soil.gd")

const SAVE := "user://partie-monde-debug.sav"

var world: Node3D
var map: DebugMap
var creatures: DebugCreatures
var tools: DebugTools
## Un voyage en cours : un seul à la fois.
var busy := false

var _root := Control.new()
var _panel := PanelContainer.new()
var _tabs := TabContainer.new()
var _status := Label.new()
var _overlay := Label.new()
var _overlay_box := PanelContainer.new()
var _overlay_left := 0.0
var _overlay_wanted := true


func _init(open_world: Node3D) -> void:
	world = open_world
	layer = 60


func _ready() -> void:
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _dark()
	add_child(_root)
	_overlay_box.position = Vector2(10, 10)
	_overlay_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_box.add_child(_overlay)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlay_box)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 40
	_panel.offset_right = -40
	_panel.offset_top = 30
	_panel.offset_bottom = -30
	_panel.visible = false
	_root.add_child(_panel)
	var column := VBoxContainer.new()
	_panel.add_child(column)
	var head := Label.new()
	head.text = "Debug du monde ouvert   -   F1 fermer, F3 vol libre, F5 carte, F12 capture (tout : onglet Aide)"
	column.add_child(head)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	map = DebugMap.new(self)
	add_tab("Carte", map)
	creatures = DebugCreatures.new(self)
	add_tab("Créature", creatures)
	tools = DebugTools.new(self)
	add_child(tools)
	say("Prêt. Clic sur la carte : y aller.")
	var shots := str(world.options.get("debug-shots", ""))
	if not shots.is_empty():
		add_child(load("res://world/debug/debug_proof.gd").new(self, shots))


func add_tab(title: String, page: Control) -> void:
	page.name = title
	_tabs.add_child(page)


func say(text: String) -> void:
	_status.text = text
	print("DEBUG: " + text)


func is_menu_open() -> bool:
	return _panel.visible


func open_menu(tab := -1) -> void:
	_panel.visible = true
	if tab >= 0:
		_tabs.current_tab = tab
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_menu() -> void:
	_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Pose le joueur à une place du monde (m), au tour du monde le plus proche.
func go(at: Vector2, what: String) -> bool:
	if busy or not world.is_open:
		say("Un voyage ou un chargement est déjà en cours.")
		return false
	busy = true
	say("En route : %s (le sol se charge)..." % what)
	var here: Vector2i = world.place_mm()
	at.x += roundf((here.x / 1000.0 - at.x) / DebugMap.TURN) * DebugMap.TURN
	at.y = clampf(at.y, 200.0, DebugMap.DEPTH - 200.0)
	await get_tree().process_frame
	await world.travel(at, world.player.motor.heading)
	busy = false
	say("Arrivé : %s." % what)
	return true


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F1:
			if is_menu_open():
				close_menu()
			else:
				open_menu()
		KEY_F2:
			_overlay_wanted = not _overlay_wanted
		KEY_F5:
			if is_menu_open() and _tabs.current_tab == 0:
				close_menu()
			else:
				open_menu(0)
		KEY_F6:
			creatures.step(-1 if event.shift_pressed else 1)
		KEY_ESCAPE:
			if not is_menu_open():
				return
			close_menu()
		_:
			return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# La surimpression s'efface derrière le menu.
	_overlay_box.visible = _overlay_wanted and not _panel.visible
	_overlay_left -= delta
	if _overlay_left > 0.0 or not _overlay_box.visible or not world.is_open:
		return
	_overlay_left = 0.2
	_overlay.text = overlay_text()
	_overlay_box.reset_size()


func overlay_text() -> String:
	var player: Creature = world.player
	var at: Vector2 = player.motor.position
	var place: Vector2i = world.place_mm()
	var ground: OpenGround = world.land.ground
	var x := fposmod(place.x / 1000.0, DebugMap.TURN)
	var y := place.y / 1000.0
	var kind: int = ground.soil.kind_at(at)
	var ahead := Vector2(1.0, 0.0)
	var rise := (
		Vector2(
			ground.height(at.x + 0.75, at.y) - ground.height(at.x - 0.75, at.y),
			ground.height(at.x, at.y + 0.75) - ground.height(at.x, at.y - 0.75)
		)
		/ 1.5
	)
	ahead = rise
	return (
		"\n"
		. join(
			[
				"x %.0f m   y %.0f m   %s" % [x, y, map.latlon(Vector2(x, y))],
				"biome : %s" % map.biome_at(Vector2(x, y)),
				"sol : %s" % DebugMap.SOILS[kind],
				(
					"pente : %d°   altitude : %.1f m"
					% [roundi(rad_to_deg(atan(ahead.length()))), ground.height(at.x, at.y)]
				),
				"heure : %s" % hour_text(),
				"%d images/s" % Engine.get_frames_per_second(),
				"%s   %s" % [creatures.current_name(), mass_text(player.motor.mass)],
			]
		)
	)


func hour_text() -> String:
	return tools.hour_text()


static func mass_text(kg: float) -> String:
	return (
		"%.0f g" % (kg * 1000.0) if kg < 1.0 else ("%.1f kg" % kg if kg < 100.0 else "%.0f kg" % kg)
	)


func _dark() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 15
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.06, 0.07, 0.08, 0.94)
	back.set_corner_radius_all(6)
	back.set_content_margin_all(10)
	theme.set_stylebox("panel", "PanelContainer", back)
	return theme
