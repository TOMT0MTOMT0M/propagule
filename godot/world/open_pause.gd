extends "res://ui/cell_ui.gd"
## La pause du monde ouvert : le menu, les options, les commandes, l'image et le confort de la
## cellule et de la rive, sans leur partie. Ce nœud ouvre et ferme ; `open_world.gd` arrête le monde
## (`set_paused`), garde la vie (`show_menu`) et laisse partir (`_may_leave`).
## Page : `docs/systemes/menu-et-ecrans.md`, « La pause du monde ouvert ».

## Ce qui ne règle rien ici, donc caché : le pointeur de la cellule, et les éclairs d'un orage qui
## n'existe pas encore dans ce monde. Les secousses restent : la morsure bouge la caméra.
const IDLE_ROWS := {
	&"controls": ["Pointeur, en cellule"],
	&"comfort": ["Réduire les éclairs"],
}

## Manettes regardées, branchées ou non.
const PADS := 8

var _world: Node3D
## Un réglage d'image a changé : le paysage le prend à l'image suivante, une fois.
var _stale := false
## La pause a trouvé le joueur endormi : il le reste jusqu'à son prochain geste, touche relâchée ou
## non.
var _asleep := false
## Commandes du corps tenues depuis avant l'ouverture : les seules qui reprennent avec le monde.
var _holding: Array[String] = []
## Commandes pressées dans le menu et encore enfoncées : muettes jusqu'à leur vrai relâchement. Une
## touche qui se répète ou un stick qui tremble les represserait sinon à chaque message.
var _mute: Array[String] = []


func _init(world: Node3D) -> void:
	super()
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Avant le corps, qui lit les commandes dans la même image.
	process_priority = -100
	open(&"shore")
	_pause.home.visible = world.options.has("menu")
	for menu: StringName in IDLE_ROWS:
		for words: String in IDLE_ROWS[menu]:
			_hide_row(_menus[menu], words)
	# Les touches de la nage en cellule ne servent pas ici.
	var tabs: Dictionary = _keys._tabs
	tabs["water"].hide()
	tabs["shore"].text = "Dans le monde"
	_keys.focus_first(tabs["shore"])
	screen_changed.connect(_on_screen_changed)
	_pause.home_wanted.connect(_go_home)
	quit_wanted.connect(_quit)
	_pause.retry_wanted.connect(_keep_again)
	Video.changed().connect(func(_key: String) -> void: _stale = true)
	Input.joy_connection_changed.connect(_on_pad_changed)


func _process(delta: float) -> void:
	super(delta)
	_holding = _holding.filter(_is_on)
	_mute = _mute.filter(_is_held)
	for action in _mute:
		Input.action_release(action)
	if _stale:
		_stale = false
		_push_picture()
	elif get_tree().paused and _world.land._optics.taken != _world.land._optics.version:
		# Une carte des chemins neuve (flou de bougé, netteté) est prête une image plus tard.
		_regrade()
	if _asleep and screen == _play and (not _world._life.is_lying() or _stirs()):
		_asleep = false
		_world._life.held = false


## Le message est déjà compté par `Input` : on l'y efface, et le corps ne le reçoit pas.
func _input(event: InputEvent) -> void:
	if screen != _play:
		return
	for action in _mute:
		if event.is_action_pressed(action, true):
			Input.action_release(action)
			get_viewport().set_input_as_handled()


## En jeu, B n'ouvre rien.
func _unhandled_input(event: InputEvent) -> void:
	var pad_back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B
	if screen == _play and (pad_back or not _world.can_show_menu()):
		return
	super(event)


func show_pause() -> void:
	if screen == _play:
		open(&"pause")


## La partie n'a pas pu être gardée : cela se lit à la pause, d'où l'on réessaie et d'où l'on part.
func tell(words: String) -> void:
	open(&"pause")
	_pause.tell(words)


func is_mute(action: String) -> bool:
	return action in _mute


## Manette débranchée : ses boutons ne seront jamais relâchés, et le joueur n'a plus la main.
func _on_pad_changed(pad: int, here: bool) -> void:
	if here:
		return
	for action in _commands():
		if Input.is_action_pressed(action) and not _is_held(action, pad):
			Input.action_release(action)
	if _world.can_pause():
		show_pause()
	_holding.clear()


func _on_screen_changed(wanted: StringName) -> void:
	var on := wanted != _play
	if on == _world.in_menu:
		return
	if on:
		_pause.settle()
		_asleep = _world._life.is_lying()
		_holding = _commands().filter(
			func(action: String) -> bool: return action not in _mute and _is_on(action)
		)
	else:
		# Un menu qui s'efface n'écoute plus : Espace est aussi la touche du bond.
		get_viewport().gui_release_focus()
		_drop_new_keys()
		if _asleep:
			_world._life.held = true
	# Seul à jouer, le monde attend derrière le menu. Dans un pays partagé, cette ligne-là saute.
	_world.set_paused(on and _world.can_pause())
	_world.show_menu(on)


## Une touche pressée dans le menu, encore enfoncée quand il se ferme, ne commande pas le corps :
## il faut la relâcher et la presser de nouveau.
func _drop_new_keys() -> void:
	for action in _commands():
		if action not in _holding and _is_on(action):
			Input.action_release(action)
			if action not in _mute:
				_mute.append(action)
	_holding.clear()


static func _is_on(action: String) -> bool:
	return Input.is_action_pressed(action) or _is_held(action)


## Un doigt est encore dessus, d'après les touches elles-mêmes et non d'après l'action ; un stick
## l'est tant qu'il n'est pas revenu au centre, où qu'il penche. `gone` : une manette qui ne compte
## plus.
static func _is_held(action: String, gone := -1) -> bool:
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			if Input.is_physical_key_pressed(bound.physical_keycode):
				return true
			if bound.keycode != KEY_NONE and Input.is_key_pressed(bound.keycode):
				return true
		elif bound is InputEventMouseButton:
			if Input.is_mouse_button_pressed(bound.button_index):
				return true
		for pad in PADS:
			if pad == gone:
				continue
			if (
				bound is InputEventJoypadButton
				and Input.is_joy_button_pressed(pad, bound.button_index)
			):
				return true
			if bound is InputEventJoypadMotion:
				var push := Input.get_joy_axis(pad, bound.axis) * signf(bound.axis_value)
				if bound.axis < JOY_AXIS_TRIGGER_LEFT:
					# Les deux axes d'un stick se suivent : 0 et 1, puis 2 et 3.
					var other := Input.get_joy_axis(pad, bound.axis ^ 1)
					push = Vector2(push, other).length()
				if push >= InputMap.action_get_deadzone(action):
					return true
	return false


static func _commands() -> Array[String]:
	var out: Array[String] = []
	for entry: Array in Bindings.GROUPS["shore"]:
		if entry[0] not in Bindings.UNOFFERED:
			out.append(entry[0])
	return out


## Le paysage ne donne certains réglages à l'image que dans son `_process`, arrêté avec le monde :
## la même chose ici, une fois, sans qu'aucun temps ne passe.
func _push_picture() -> void:
	var land: Node3D = _world.land
	var camera: Camera3D = land.walker.camera
	land.apply_video()
	land._cover.follow(camera.global_position)
	# Grain, bords, franges, teinte, reflets du soleil ; le temps de la dernière image, pas un de plus.
	_regrade()
	_world._dive.hold()
	var lens: RefCounted = land._focus
	if lens._power <= 0.0:
		# La mise au point se rallume en douceur, donc jamais sans temps : on la prend d'un coup.
		lens._last = Vector3.INF
	var subject: Vector4 = land._subject()
	lens.follow(camera, Vector3(subject.x, subject.y, subject.z), subject.w, 0.0)
	# Pas `_lakes.follow` : il ferait avancer l'onde du corps.
	for key: String in ["reflection_steps", "sky_reflection"]:
		var value: Variant = land._water.get_shader_parameter(key)
		_world._lakes._matter.set_shader_parameter(key, value)
	if _world._under.under:
		# Sous l'eau, l'air et le soleil sont à `under_water.gd` : il les reprend au réglage.
		_world._look_under(0.0)


## La passe d'image, puis ce que l'eau lui retire quand l'œil est dessous.
func _regrade() -> void:
	_world.land._grade._process(_world.land._optics.delta)
	if _world._under.under:
		_world._under._process(0.0)


## Réécrit, et reste en pause.
func _keep_again() -> void:
	if _world.write_now():
		_pause.tell_kept()
	else:
		_pause.tell(_world.LOST)


func _go_home() -> void:
	if _world._may_leave(_pause.lost):
		get_tree().change_scene_to_file(_world.GAME)


func _quit() -> void:
	if _world._may_leave(_pause.lost):
		get_tree().quit()


## Le joueur touche à une commande du corps.
func _stirs() -> bool:
	return _commands().any(
		func(action: String) -> bool: return Input.get_action_strength(action) > 0.5
	)


func _hide_row(menu: Colony, words: String) -> void:
	for label: Label in menu.find_children("*", "Label", true, false):
		if label.text == words:
			var line: Control = label.get_parent()
			var pebble: Control = line.get_parent()
			(pebble if pebble is MarginContainer else line).hide()
			return
	push_error("OPEN PAUSE: no setting named '%s'" % words)


## La taille de l'interface vaut aussi pour l'affichage de la vie.
func _layout() -> void:
	super()
	var shown: Control = _world._life._root
	shown.scale = _root.scale
	shown.size = _root.size
