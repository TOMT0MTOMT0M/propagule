extends Control
## Démonstration des voix : un bouton par créature et par émotion.
## `-- --export` écrit les WAV dans `out/essaim/voix/`, mesure le coût, puis quitte.

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Gestures := preload("res://audio/voice/voice_gestures.gd")
const Voice := preload("res://audio/voice/creature_voice.gd")

const PAUSE_CALL := 0.35
const PAUSE_CREATURE := 1.1

const CREATURES := [
	{
		"values":
		{
			"label": "minuscule", "mass_kg": 0.015, "tract_m": 0.014, "mouth": 0.8,
			"roughness": 0.1, "diet": 0.1, "individual": 3,
		},
		"calls": ["call", "alert", "fear", "courtship"],
	},
	{
		"values":
		{
			"label": "syrinx", "mass_kg": 0.6, "tract_m": 0.09, "mouth": 0.75,
			"source": Body.Source.SYRINX, "roughness": 0.12, "diet": 0.4, "individual": 11,
		},
		"calls": ["courtship", "call", "alert", "content"],
	},
	{
		"values":
		{
			"label": "moyenne", "mass_kg": 25.0, "tract_m": 0.22, "mouth": 0.8,
			"roughness": 0.3, "diet": 0.85, "individual": 5,
		},
		"calls": ["call", "content", "alert", "pain"],
	},
	{
		"values":
		{
			"label": "grosse_a_sac", "mass_kg": 600.0, "tract_m": 0.8, "mouth": 0.6,
			"sac": true, "sac_litres": 30.0, "roughness": 0.35, "diet": 0.15, "individual": 8,
		},
		"calls": ["call", "content", "courtship"],
	},
	{
		"values":
		{
			"label": "insecte_geant", "mass_kg": 4.0, "source": Body.Source.STRIDULATION,
			"roughness": 0.4, "diet": 0.6, "individual": 2,
		},
		"calls": ["call", "alert", "fear"],
	},
	{
		"values":
		{
			"label": "cliqueuse", "mass_kg": 40.0, "tract_m": 0.12, "mouth": 0.9,
			"source": Body.Source.CLICKS, "diet": 0.7, "individual": 21,
		},
		"calls": ["call", "alert", "courtship"],
	},
]


func _ready() -> void:
	if "--export" in OS.get_cmdline_user_args():
		_export_all()
		get_tree().quit()
		return
	_build_controls()


func _build_controls() -> void:
	var column := VBoxContainer.new()
	column.position = Vector2(60, 60)
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	for creature: Dictionary in CREATURES:
		var voice := Voice.new()
		add_child(voice)
		voice.setup(Body.make(creature.values))
		var row := HBoxContainer.new()
		column.add_child(row)
		var label := Label.new()
		label.text = creature.values.label
		label.custom_minimum_size.x = 180
		row.add_child(label)
		for emotion in Gestures.NAMES:
			var button := Button.new()
			button.text = emotion
			button.pressed.connect(voice.cry.bind(emotion))
			row.add_child(button)


func _export_all() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../out/essaim/voix")
	DirAccess.make_dir_recursive_absolute(dir.path_join("controle"))
	var demo := PackedFloat32Array()
	var spent := 0.0
	var produced := 0.0
	for creature: Dictionary in CREATURES:
		var body: Body = Body.make(creature.values)
		var seconds := 0.0
		var cost := 0.0
		for i in creature.calls.size():
			var emotion: String = creature.calls[i]
			var started := Time.get_ticks_usec()
			var samples := Synth.render(body, emotion, i)
			cost += (Time.get_ticks_usec() - started) / 1000000.0
			seconds += float(samples.size()) / Synth.RATE
			Synth.to_wav(samples).save_to_wav(
				dir.path_join("%s_%d_%s.wav" % [body.label, i + 1, emotion])
			)
			demo.append_array(samples)
			_silence(demo, PAUSE_CALL)
		_silence(demo, PAUSE_CREATURE)
		spent += cost
		produced += seconds
		print(
			"VOICE: %s f0=%.0f Hz, %.1f s, %.0f ms/s"
			% [body.label, body.base_pitch(), seconds, cost * 1000.0 / seconds]
		)
	Synth.to_wav(demo).save_to_wav(dir.path_join("demo-voix.wav"))
	print("VOICE: demo %.1f s" % (float(demo.size()) / Synth.RATE))
	print("VOICE: synthesis %.0f ms per second of sound" % (spent * 1000.0 / produced))
	# Contrôle : même corps, seule la masse change.
	for mass: float in [0.05, 0.5, 5.0, 50.0, 500.0]:
		var body: Body = Body.make({"label": "sweep", "mass_kg": mass, "roughness": 0.0, "diet": 0.0})
		Synth.to_wav(Synth.render(body, "call", 0)).save_to_wav(
			dir.path_join("controle/masse_%s.wav" % str(mass))
		)


func _silence(into: PackedFloat32Array, seconds: float) -> void:
	into.resize(into.size() + int(seconds * Synth.RATE))
