extends Control
## Démonstration de l'ambiance sonore. Curseurs et boutons pour écouter à la main.
## `-- --export` enregistre trois extraits WAV dans `out/essaim/son/`, puis quitte.
## `-- --render=<famille,...>` écrit les sons bruts dans `out/essaim/son-2/`, sans affichage.

const Director := preload("res://audio/sound_director.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Voices := preload("res://audio/sound_voices.gd")
const LABELS := {
	"eat_crumb": "Manger une miette",
	"eat_fiber": "Manger une fibre",
	"eat_drop": "Manger une goutte",
	"eat_pearl": "Manger une perle",
	"eat_prey": "Avaler une proie",
	"divide": "Se diviser",
	"graze": "Frôlement",
	"effort": "Effort",
	"pant": "Essoufflement",
	"draft_hover": "Survol d'ébauche",
	"draft_pick": "Choix d'ébauche",
	"rebirth": "Renaissance",
	"tier_up": "Franchir un palier",
	"hit": "Être touché",
	"death": "Mourir",
	"place_organelle": "Poser un organite",
	"ui_hover": "Survol",
	"ui_confirm": "Validation",
}

var _director := Director.new()
var _recorder := AudioEffectRecord.new()


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--render="):
			_render(argument.trim_prefix("--render=").split(","))
			get_tree().quit()
			return
	add_child(_director)
	_build_controls()
	var began := Time.get_ticks_msec()
	if not _director.is_bank_ready():
		await _director.bank_ready
	print("AUDIO: bank ready in %d ms" % (Time.get_ticks_msec() - began))
	if "--export" in OS.get_cmdline_user_args():
		await _export_all()
		get_tree().quit()


func _build_controls() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.position = Vector2(60, 60)
	column.custom_minimum_size.x = 420
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	_add_slider(column, "Danger proche", _director.set_danger)
	_add_slider(column, "Taille du joueur", _director.set_player_size)
	_add_slider(column, "Profondeur, obscurité", _director.set_depth)
	for event: String in LABELS:
		var button := Button.new()
		button.text = LABELS[event]
		button.pressed.connect(_director.play_event.bind(event))
		column.add_child(button)


func _add_slider(column: Container, text: String, setter: Callable) -> void:
	var label := Label.new()
	label.text = text
	column.add_child(label)
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value_changed.connect(setter)
	column.add_child(slider)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _export_all() -> void:
	var bus := AudioServer.get_bus_index(Buses.GAME)
	AudioServer.add_bus_effect(bus, _recorder)
	_director.set_player_size(0.2)
	_director.set_depth(0.25)
	await _wait(6.0)
	await _record("ambiance_calme", 20.0, [])

	_director.set_danger(0.95)
	_director.set_depth(0.75)
	await _wait(9.0)
	await _record("ambiance_tendue", 20.0, [[8.0, "hit"], [13.5, "hit"]])

	_director.set_danger(0.0)
	_director.set_depth(0.3)
	_director.set_player_size(0.5)
	await _wait(12.0)
	await _record(
		"passage_de_palier", 14.0, [[0.8, "eat_crumb"], [1.7, "eat_fiber"], [2.5, "eat_drop"], [3.6, "tier_up"]]
	)


func _record(title: String, seconds: float, cues: Array) -> void:
	_recorder.set_recording_active(true)
	var elapsed := 0.0
	for cue: Array in cues:
		await _wait(cue[0] - elapsed)
		elapsed = cue[0]
		_director.play_event(cue[1])
	await _wait(seconds - elapsed)
	_recorder.set_recording_active(false)
	var folder := (
		ProjectSettings.globalize_path("res://").path_join("../out/essaim/son").simplify_path()
	)
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(title + "_v2.wav")
	print("AUDIO: %s -> %s" % [error_string(_recorder.get_recording().save_to_wav(path)), path])


func _render(families: PackedStringArray) -> void:
	var folder := (
		ProjectSettings.globalize_path("res://").path_join("../out/essaim/son-2").simplify_path()
	)
	DirAccess.make_dir_recursive_absolute(folder)
	for name: String in Voices.NAMES:
		var parts := name.rsplit("_", true, 1)
		var family := parts[0] if parts.size() == 2 and parts[1].is_valid_int() else name
		if family in families:
			Voices.render(name).save_to_wav(folder.path_join(name + ".wav"))
			print("AUDIO: rendered %s" % name)
