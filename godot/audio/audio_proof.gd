extends Control
## Démonstration de l'ambiance sonore. Curseurs et boutons pour écouter à la main.
## `-- --export` enregistre trois extraits WAV dans `out/essaim/son/`, puis quitte.
## `-- --render=<famille,...>` écrit les sons bruts dans `out/essaim/son-2/`, sans affichage.
## `-- --cellule` écrit les détails de la phase cellule et deux scènes jouées par le directeur
## dans `out/studio/son/wav/`, puis quitte. Pour des scènes calées au son près, lancer avec
## `--write-movie <tmp.avi> --fixed-fps 60` avant le `--` (le pilote muet seul prend du retard).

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
	"ui_accept": "Validation",
	"ui_back": "Retour",
	"shell_clap": "Claquement de coque",
	"draft_offer": "Ébauche proposée",
	"sigh": "Souffle après l'effort",
	"brush": "Toucher un grain",
}
const CELL_FAMILIES: Array[String] = [
	"shell_clap", "pulse", "draft_offer", "sigh", "brush", "ui_hover", "ui_accept", "ui_back"
]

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
	if "--cellule" in OS.get_cmdline_user_args():
		await _export_cell()
		_director.shutdown()
		get_tree().quit()
	elif "--export" in OS.get_cmdline_user_args():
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
		"passage_de_palier",
		14.0,
		[[0.8, "eat_crumb"], [1.7, "eat_fiber"], [2.5, "eat_drop"], [3.6, "tier_up"]]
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


func _export_cell() -> void:
	var folder := _studio_folder()
	DirAccess.make_dir_recursive_absolute(folder)
	for name: String in Voices.NAMES:
		if _family(name) in CELL_FAMILIES:
			Voices.render(name).save_to_wav(folder.path_join("cellule_%s.wav" % name))
	Engine.max_fps = 60
	# Après le limiteur : on entend le mélange tel que le joueur le recevrait.
	AudioServer.add_bus_effect(0, _recorder)
	await _wait(3.0)
	await _play_scene("cellule_scene_calme_energie", _calm_frame, _calm_cues())
	_director.set_effort(false, 0.0)
	await _wait(3.0)
	await _play_scene("cellule_scene_poursuite", _chase_frame, _chase_cues())


func _calm_frame(t: float) -> void:
	_director.set_energy(lerpf(0.95, 0.08, smoothstep(9.0, 12.0, t)))


## Bouchées en série, puis isolées ; frôlement, ébauche proposée, menu.
func _calm_cues() -> Array:
	var cues := []
	for i in 10:
		cues.append([2.0 + 0.34 * i, _director.play_bite.bind(i % 4, i + 1)])
	cues.append([7.4, _director.play_bite.bind(2, 1)])
	cues.append([8.4, _director.play_event.bind("brush")])
	cues.append([14.0, _director.play_bite.bind(0, 1)])
	cues.append([15.6, _director.play_event.bind("draft_offer")])
	cues.append([17.0, _director.play_event.bind("ui_hover")])
	cues.append([17.7, _director.play_event.bind("ui_accept")])
	cues.append([18.6, _director.play_event.bind("ui_back")])
	return cues


## Chasseur qui approche, s'obstine puis s'essouffle et s'éloigne.
func _chase_frame(t: float) -> void:
	var danger := 0.0
	if t > 1.5:
		danger = 0.2
	if t > 3.0:
		danger = 0.55
	if t > 5.0:
		danger = 0.7
	if t > 14.0:
		danger = 0.25
	if t > 16.5:
		danger = 0.0
	_director.set_danger(danger)
	_director.set_energy(0.6)
	var bursting := t > 6.6 and t < 7.6
	var wait := 0.0 if bursting else clampf(10.6 - t, 0.0, 3.0)
	_director.set_effort(bursting, wait if t > 6.6 else 0.0)
	if fmod(t, 1.0) < 0.017:
		print("AUDIO: t=%4.1f danger %.2f heard %.2f" % [t, danger, _director._danger])


func _chase_cues() -> Array:
	return [
		[6.0, _director.play_event.bind("hit", 0.7)],
		[9.4, _director.play_event.bind("shell_clap")],
		[12.6, _director.play_event.bind("shell_clap", 0.6)],
		[15.2, _director.play_event.bind("graze")],
		[18.0, _director.play_bite.bind(1, 1)],
	]


func _play_scene(title: String, frame: Callable, cues: Array) -> void:
	# Le temps compté est celui des images : exact avec `--write-movie --fixed-fps 60`.
	_recorder.set_recording_active(true)
	var t := 0.0
	while t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		frame.call(t)
		while not cues.is_empty() and cues[0][0] <= t:
			cues.pop_front()[1].call()
	_recorder.set_recording_active(false)
	var path := _studio_folder().path_join(title + ".wav")
	print("AUDIO: %s -> %s" % [error_string(_recorder.get_recording().save_to_wav(path)), path])


static func _studio_folder() -> String:
	return (
		ProjectSettings.globalize_path("res://").path_join("../out/studio/son/wav").simplify_path()
	)


static func _family(name: String) -> String:
	var parts := name.rsplit("_", true, 1)
	return parts[0] if parts.size() == 2 and parts[1].is_valid_int() else name


func _render(families: PackedStringArray) -> void:
	var folder := (
		ProjectSettings.globalize_path("res://").path_join("../out/essaim/son-2").simplify_path()
	)
	DirAccess.make_dir_recursive_absolute(folder)
	for name: String in Voices.NAMES:
		if _family(name) in families:
			Voices.render(name).save_to_wav(folder.path_join(name + ".wav"))
			print("AUDIO: rendered %s" % name)
