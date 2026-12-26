extends Node
## Onglets Monde, Joueur, Faune, Affichage et Aide du menu de debug, avec le vol libre (F3),
## l'heure (F9) et la capture (F12). Il appelle ce qui existe ; ce qui n'existe pas est grisé.

const Creature := preload("res://locomotion/creature.gd")
const OpenHerds := preload("res://world/open_herds.gd")
const Soil := preload("res://world/soil.gd")

## Vitesse de l'horloge du jour (`WildSim`).
const PACES: Array[float] = [0.0, 1.0, 10.0, 60.0]
const PACE_NAMES: Array[String] = ["arrêtée", "×1", "×10", "×60"]
const NATURAL := 1
const PHASES: Array[String] = ["jour", "crépuscule", "nuit"]
const QUALITIES := {1: "1 - moyen", 2: "2 - élevé", 3: "3 - ultra"}
const HELP := """F1  ouvrir ou fermer ce menu (la souris est libérée, le jeu continue)
Échap  fermer le menu
F2  surimpression
F3  vol libre sans collision (ZQSD ou WASD, Espace monte, Ctrl descend, Maj accélère) ; F3 de nouveau : se poser là
F5  la carte
F6 / Maj+F6  espèce suivante / précédente
F9  heure ×10, puis retour
F12  capture d'écran dans out/captures
Molette  éloigner ou rapprocher la caméra
Espace  sauter ; maintenu en l'air : battre des ailes ; dans l'eau : monter
Ctrl  se tapir ; en l'air : piquer ; dans l'eau : plonger"""

var pace := NATURAL
var speed := 1.0

var _menu: CanvasLayer
var _world: Node3D
var _hour_slider := HSlider.new()
var _pace_list := OptionButton.new()
var _pace_before := NATURAL
## L'heure tenue quand l'horloge est arrêtée.
var _held_hour := 0.0
var _fly := false
var _fly_box := CheckBox.new()
## Place de l'œil en vol libre : x et z dans le monde, y en hauteur (m).
var _eye := Vector3.ZERO
var _turn := Vector2.ZERO
var _kind_list := OptionButton.new()
var _count := SpinBox.new()
var _seed_box := SpinBox.new()
var _mark := Vector2.INF


func _init(menu: CanvasLayer) -> void:
	_menu = menu
	_world = menu.world


func _ready() -> void:
	_build_world(_page("Monde"))
	_build_player(_page("Joueur"))
	_build_fauna(_page("Faune"))
	_build_view(_page("Affichage"))
	var help := _page("Aide")
	_label(help, HELP)


func _page(title: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	_menu.add_tab(title, page)
	return page


func _label(into: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	into.add_child(label)
	return label


func _button(into: Control, text: String, what: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(what)
	into.add_child(button)
	return button


func _check(into: Control, text: String, on: bool, what: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.toggled.connect(what)
	into.add_child(box)
	return box


# --- Monde -------------------------------------------------------------------------------------


func _build_world(page: VBoxContainer) -> void:
	_label(page, "Heure du jour : 0 le matin, 1 le crépuscule, 2 la nuit, 3 l'aube suivante")
	_hour_slider.min_value = 0.0
	_hour_slider.max_value = 2.95
	_hour_slider.step = 0.05
	_hour_slider.value_changed.connect(_set_hour)
	page.add_child(_hour_slider)
	_label(page, "Vitesse du temps (×1 : un jour en dix minutes, comme en jeu)")
	for name_pace in PACE_NAMES:
		_pace_list.add_item(name_pace)
	_pace_list.select(NATURAL)
	_pace_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pace_list.item_selected.connect(func(row: int) -> void: set_pace(row))
	page.add_child(_pace_list)
	_label(page, "Planète")
	var row := HBoxContainer.new()
	page.add_child(row)
	_seed_box.min_value = 1
	_seed_box.max_value = 999999
	_seed_box.value = _world._seed
	row.add_child(_seed_box)
	_button(row, "Charger cette graine", func() -> void: _new_planet(int(_seed_box.value)))
	_button(row, "Graine au hasard", func() -> void: _new_planet(randi_range(1, 999999)))
	_label(page, "Lieux")
	_button(
		page,
		"Revenir au lieu de naissance",
		func() -> void:
			var home: Vector2i = _world.land.ground.source.call("home_mm", _world._site)
			_go(Vector2(home) / 1000.0, "lieu de naissance")
	)
	_button(
		page,
		"Retenir cette place",
		func() -> void:
			_mark = Vector2(_world.place_mm()) / 1000.0
			_menu.say("Place retenue : %.0f, %.0f." % [_mark.x, _mark.y])
	)
	_button(
		page,
		"Revenir à la place retenue",
		func() -> void:
			if _mark.is_finite():
				_go(_mark, "place retenue")
			else:
				_menu.say("Aucune place retenue.")
	)
	_button(
		page,
		"Copier la position (graine et --at)",
		func() -> void:
			var here: Vector2i = _world.place_mm()
			var told := (
				"--seed=%d --at=%.1f,%.1f" % [_world._seed, here.x / 1000.0, here.y / 1000.0]
			)
			DisplayServer.clipboard_set(told)
			_menu.say("Copié : " + told)
	)


func _go(at: Vector2, what: String) -> void:
	_fly_box.button_pressed = false
	_menu.go(at, what)


## La vie de la partie ; nulle si le pont ne l'a pas (`open_life.gd`).
func _life() -> RefCounted:
	return _world._life._sim


func _set_hour(value: float) -> void:
	_held_hour = value
	if _life() != null:
		_life().call("force_hour", value)


func set_pace(row: int) -> void:
	pace = row
	_held_hour = _world._life.hour()
	_pace_list.select(row)


func hour_text() -> String:
	if _life() == null:
		return "pas d'horloge (WildSim manque)"
	var hour: float = _world._life.hour()
	var part := roundi(fposmod(hour, 1.0) * 100.0)
	var told := [_life().call("day"), PHASES[clampi(int(hour), 0, 2)], part, PACE_NAMES[pace]]
	return "jour %d, %s à %d %% (%s)" % told


func _new_planet(world_seed: int) -> void:
	if _menu.busy or not _world.is_open:
		_menu.say("Attendre la fin du chargement.")
		return
	_menu.say("Nouvelle planète, graine %d..." % world_seed)
	_world.get_script().again = {"seed": str(world_seed), "fresh": ""}
	get_tree().reload_current_scene.call_deferred()


# --- Joueur ------------------------------------------------------------------------------------


func _build_player(page: VBoxContainer) -> void:
	var spare := _check(
		page,
		"Invulnérable et sans besoins",
		false,
		func(on: bool) -> void:
			_life().call("set_untouchable", on)
			_menu.say("Invulnérable, sans besoins." if on else "De nouveau mortelle.")
	)
	spare.disabled = _life() == null
	_button(page, "Remettre les besoins à plein", refill).disabled = _life() == null
	var label := _label(page, "Vitesse au sol, en vol et à la nage : ×1")
	var slider := HSlider.new()
	slider.min_value = 1.0
	slider.max_value = 10.0
	slider.step = 0.5
	slider.value_changed.connect(
		func(value: float) -> void:
			speed = value
			label.text = "Vitesse au sol, en vol et à la nage : ×%s" % str(value)
	)
	page.add_child(slider)
	_fly_box = _check(
		page, "Vol libre sans collision (F3)", false, func(on: bool) -> void: set_fly(on)
	)


func refill() -> void:
	if _world._life.now.get("over", false):
		_menu.say("Morte : ferme le menu et tiens E pour te relever.")
		return
	_life().call("refill")
	_menu.say("Besoins à plein, plaies fermées.")


## Après le pas du corps : le chemin en plus.
func hasten(delta: float) -> void:
	if speed <= 1.0:
		return
	var motor: Creature.Motor = _world.player.motor
	motor.position += motor.forward() * motor.speed * (speed - 1.0) * delta
	_world.player.body.shift_to(motor.position)


func flying() -> bool:
	return _fly


func set_fly(on: bool) -> void:
	if on == _fly or not _world.is_open or _menu.busy:
		_fly_box.set_pressed_no_signal(_fly)
		return
	_fly = on
	_fly_box.set_pressed_no_signal(on)
	var camera: Camera3D = _world.land.walker.camera
	var anchor := Vector2(_world.land.ground.anchor) * Soil.STEP
	if on:
		var at := camera.global_position
		_eye = Vector3(at.x + anchor.x, at.y + 2.0, at.z + anchor.y)
		var looking := camera.global_rotation
		_turn = Vector2(looking.y, looking.x)
		_world.player.visible = false
		_world._moves.settle()
		_menu.say("Vol libre. F3 : se poser ici.")
	else:
		_world.player.visible = true
		_menu.go(Vector2(_eye.x, _eye.z), "posé depuis le vol libre")


## Une image de vol libre, à la place de la marche et de la caméra.
func fly(delta: float) -> void:
	var view := Basis.from_euler(Vector3(_turn.y, _turn.x, 0.0))
	var stick := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	var rise := (
		float(Input.is_action_pressed("creature_jump"))
		- float(Input.is_action_pressed("creature_crouch"))
	)
	var pace_fly := (120.0 if Input.is_action_pressed("creature_run") else 25.0) * speed
	var move := (view.x * stick.x + view.z * stick.y + Vector3.UP * rise) * pace_fly
	if not _menu.is_menu_open():
		_eye += move * delta
	_eye.y = clampf(_eye.y, -200.0, 3000.0)
	var ground: Node3D = _world.land.ground
	var local := Vector2(_eye.x, _eye.z) - Vector2(ground.anchor) * Soil.STEP
	var motor: Creature.Motor = _world.player.motor
	motor.position = local
	_world.player.body.shift_to(local)
	_world.land.walker.global_position = Vector3(local.x, ground.height(local.x, local.y), local.y)
	var camera: Camera3D = _world.land.walker.camera
	camera.global_transform = Transform3D(view, Vector3(local.x, _eye.y, local.y))
	_world._sea.follow(local)
	if _world.land.woods != null:
		_world.land.woods.follow(camera.global_position)
	if _menu.is_menu_open():
		move = Vector3.ZERO
	ground.follow(local, Vector2(move.x, move.z), delta)
	_world._lakes.follow(local)


# --- Faune -------------------------------------------------------------------------------------


func _herds() -> OpenHerds:
	return _world._herds


func _build_fauna(page: VBoxContainer) -> void:
	_label(page, "Faire apparaître un groupe devant moi (sa peau se calcule : quelques secondes)")
	var row := HBoxContainer.new()
	page.add_child(row)
	_kind_list.custom_minimum_size.x = 420
	row.add_child(_kind_list)
	_count.min_value = 1
	_count.max_value = 8
	_count.value = 3
	row.add_child(_count)
	_button(row, "Faire apparaître", summon)
	_check(
		page,
		"Retirer toutes les bêtes (décocher : elles reviennent)",
		false,
		func(on: bool) -> void:
			_herds().off = on
			if on:
				_herds().clear()
	)
	_check(page, "Figer les bêtes", false, func(on: bool) -> void: _herds().frozen = on)


func summon() -> void:
	if _herds()._sim == null or _kind_list.item_count == 0 or not _world.is_open:
		_menu.say("La faune n'est pas prête.")
		return
	var number := _kind_list.get_selected_id()
	var motor: Creature.Motor = _world.player.motor
	# Devant l'œil : ce qu'on regarde.
	var yaw: float = _world._camera.yaw
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var local := motor.position + ahead * maxf(10.0, _world.player.plan.hip_height * 8.0)
	var mm: Vector2i = _herds()._to_world(local)
	if _herds()._sim.call("summon", number, mm, int(_count.value)):
		_herds().at_once = 40.0
		_menu.say(
			"Groupe de l'espèce %d posé devant ; il apparaît quand son corps est prêt." % number
		)
	else:
		_menu.say("Cette espèce n'a pas pu être posée.")


func _list_kinds() -> void:
	var rows: Array = _menu.creatures._rows
	var wanted := 0
	for row: Dictionary in rows:
		wanted += int(int(row["number"]) >= 0)
	if wanted == _kind_list.item_count:
		return
	for row: Dictionary in rows:
		var number := int(row["number"])
		if number >= 0 and _kind_list.get_item_index(number) < 0:
			_kind_list.add_item(
				(
					"%s, %s, %s"
					% [row["name"], _menu.mass_text(row["able"].get("mass", 0.0)), row["habitat"]]
				),
				number
			)


# --- Affichage ---------------------------------------------------------------------------------


func _build_view(page: VBoxContainer) -> void:
	var land: Node3D = _world.land
	_check(page, "Herbe", true, func(on: bool) -> void: land._cover.visible = on)
	_check(
		page,
		"Arbres (leurs troncs arrêtent toujours le corps)",
		true,
		func(on: bool) -> void: _show_trees(on)
	)
	var under := _check(
		page, "Sous-bois", true, func(on: bool) -> void: land.woods.understory.visible = on
	)
	under.disabled = land.woods == null or land.woods.understory == null
	_check(
		page,
		"Eau (le corps y nage toujours)",
		true,
		func(on: bool) -> void:
			_world._sea.visible = on
			_world._lakes.visible = on
	)
	_check(page, "Empreintes", true, func(on: bool) -> void: land.trail.active = on)
	_label(page, "Qualité")
	var list := OptionButton.new()
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for index: int in QUALITIES:
		list.add_item(QUALITIES[index], index)
	list.select(list.get_item_index(clampi(land._quality, 1, 3)))
	list.item_selected.connect(func(row: int) -> void: land.set_quality(list.get_item_id(row)))
	page.add_child(list)
	_button(page, "Capture d'écran (F12)", capture)


var _trees_hidden := false


func _show_trees(on: bool) -> void:
	_trees_hidden = not on
	var woods: Node3D = _world.land.woods
	if woods == null:
		return
	for child in woods.get_children():
		if child != woods.understory and child is Node3D:
			child.visible = on


## Écrit l'image dans `out/captures/`, avec la date dans le nom.
func capture() -> void:
	var folder := str(_world.options.get("captures", ""))
	if folder.is_empty():
		folder = (
			ProjectSettings.globalize_path("res://").path_join("../out/captures").simplify_path()
		)
	DirAccess.make_dir_recursive_absolute(folder)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace(
		"T", "-"
	)
	var path := "%s/capture-%s.png" % [folder, stamp]
	await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png(path) == OK:
		_menu.say("Capture : " + path)
	else:
		_menu.say("Capture impossible : " + path)


# --- Commandes ---------------------------------------------------------------------------------


func _input(event: InputEvent) -> void:
	if (
		_fly
		and not _menu.is_menu_open()
		and event is InputEventMouseMotion
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	):
		_turn.x -= event.relative.x * 0.0025
		_turn.y = clampf(_turn.y - event.relative.y * 0.0025, -1.5, 1.5)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F3:
			set_fly(not _fly)
		KEY_F9:
			if pace == 2:
				set_pace(_pace_before)
			else:
				_pace_before = pace
				set_pace(2)
			_menu.say("Heure : " + hour_text())
		KEY_F12:
			capture()
		_:
			return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_list_kinds()
	if _trees_hidden:
		_show_trees(false)
	if _life() == null or not _world.is_open or _world._life.now.is_empty():
		return
	if pace == 0:
		_life().call("force_hour", _held_hour)
	elif pace > NATURAL:
		_life().call("hasten", (PACES[pace] - 1.0) * delta)
	_hour_slider.set_value_no_signal(_world._life.hour())
