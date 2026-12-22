extends Control
## Démonstration des voix : un bouton par créature et par émotion.
## `-- --export` écrit les WAV et les paramètres dans `out/studio/son/wav/`, puis quitte.

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Gestures := preload("res://audio/voice/voice_gestures.gd")
const Voice := preload("res://audio/voice/creature_voice.gd")

const SPECIES := 4012
const FIVE := [
	[
		"a1_0k5_herbivore_long_cou",
		{
			"mass_kg": 0.5,
			"neck_m": 0.14,
			"head_m": 0.05,
			"mouth_m": 0.02,
			"diet": "herbivore",
			"plan": "quadruped"
		}
	],
	[
		"a2_5k_mele_tout",
		{
			"mass_kg": 5.0,
			"neck_m": 0.09,
			"head_m": 0.12,
			"mouth_m": 0.07,
			"diet": "mele_tout",
			"plan": "quadruped"
		}
	],
	[
		"a3_19k_carnivore",
		{
			"mass_kg": 19.0,
			"neck_m": 0.18,
			"head_m": 0.22,
			"mouth_m": 0.17,
			"diet": "carnivore",
			"plan": "quadruped"
		}
	],
	[
		"a4_60k_herbivore_trapu",
		{
			"mass_kg": 60.0,
			"neck_m": 0.1,
			"head_m": 0.28,
			"mouth_m": 0.12,
			"diet": "herbivore",
			"plan": "quadruped"
		}
	],
	[
		"a5_300k",
		{
			"mass_kg": 300.0,
			"neck_m": 0.7,
			"head_m": 0.55,
			"mouth_m": 0.3,
			"diet": "mele_tout",
			"plan": "quadruped"
		}
	],
]
const FORTY := {
	"mass_kg": 40.0,
	"neck_m": 0.2,
	"head_m": 0.26,
	"mouth_m": 0.18,
	"diet": "carnivore",
	"plan": "quadruped"
}
const STATE_CASES := [
	["d1_calme", {}],
	["d2_froid", {"cold": 1.0}],
	["d3_peur", {"fear": 1.0}],
	["d4_fatigue", {"fatigue": 1.0}],
	["d5_faim", {"hunger": 1.0}],
]

const CREATURES := [
	{
		"values":
		{
			"label": "minuscule",
			"mass_kg": 0.015,
			"tract_m": 0.014,
			"mouth": 0.8,
			"roughness": 0.1,
			"diet": 0.1,
			"individual": 3,
		},
		"calls": ["call", "alert", "fear", "courtship"],
	},
	{
		"values":
		{
			"label": "syrinx",
			"mass_kg": 0.6,
			"tract_m": 0.09,
			"mouth": 0.75,
			"source": Body.Source.SYRINX,
			"roughness": 0.12,
			"diet": 0.4,
			"individual": 11,
		},
		"calls": ["courtship", "call", "alert", "content"],
	},
	{
		"values":
		{
			"label": "moyenne",
			"mass_kg": 25.0,
			"tract_m": 0.22,
			"mouth": 0.8,
			"roughness": 0.3,
			"diet": 0.85,
			"individual": 5,
		},
		"calls": ["call", "content", "alert", "pain"],
	},
	{
		"values":
		{
			"label": "grosse_a_sac",
			"mass_kg": 600.0,
			"tract_m": 0.8,
			"mouth": 0.6,
			"sac": true,
			"sac_litres": 30.0,
			"roughness": 0.35,
			"diet": 0.15,
			"individual": 8,
		},
		"calls": ["call", "content", "courtship"],
	},
	{
		"values":
		{
			"label": "insecte_geant",
			"mass_kg": 4.0,
			"source": Body.Source.STRIDULATION,
			"roughness": 0.4,
			"diet": 0.6,
			"individual": 2,
		},
		"calls": ["call", "alert", "fear"],
	},
	{
		"values":
		{
			"label": "cliqueuse",
			"mass_kg": 40.0,
			"tract_m": 0.12,
			"mouth": 0.9,
			"source": Body.Source.CLICKS,
			"diet": 0.7,
			"individual": 21,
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
	var dir := ProjectSettings.globalize_path("res://").path_join("../out/studio/son/wav")
	DirAccess.make_dir_recursive_absolute(dir)
	var params := {}
	for entry: Array in FIVE:
		_write(dir, entry[0], Body.from_body(entry[1], SPECIES, 1), "call", params)
	for i in 3:
		var body: Body = Body.from_body(FIVE[2][1], SPECIES + 7, i + 1)
		_write(dir, "b%d_individu" % (i + 1), body, "call", params)
	var bare: Body = Body.from_body(FORTY, SPECIES + 2, 1)
	_write(dir, "c0_sans_trait", bare, "call", params)
	var n := 1
	for genre: StringName in Body.HUNTER_TRAITS:
		var measures: Dictionary = FORTY.duplicate()
		measures["genre"] = genre
		var body: Body = Body.from_body(measures, SPECIES + 2, 1)
		_write(dir, "c%d_%s" % [n, genre], body, "call", params)
		n += 1
	for case: Array in STATE_CASES:
		var body: Body = Body.from_body(FIVE[2][1], SPECIES + 3, 1)
		for state: String in case[1]:
			body.set(state, case[1][state])
		_write(dir, case[0], body, "call", params)
	for i in 2:
		var parent: Body = Body.from_body(FIVE[1 + i][1], SPECIES + 4, 1)
		_write(dir, "e%d_portee" % (2 * i + 1), parent, "brood", params)
		_write(dir, "e%d_choisi" % (2 * i + 2), parent, "chosen", params)
	# Les préréglages restent le secours : ils doivent toujours sonner.
	for creature: Dictionary in CREATURES:
		var body: Body = Body.make(creature.values)
		_write(dir, "f_%s" % body.label, body, creature.calls[0], params)
	var file := FileAccess.open(dir.path_join("voix_params.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(params, "\t"))
	file.close()


func _write(dir: String, name: String, body: Body, emotion: String, params: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	var samples := Synth.render(body, emotion, 0)
	var cost := (Time.get_ticks_usec() - started) / 1000.0
	Synth.to_wav(samples).save_to_wav(dir.path_join("voix_%s.wav" % name))
	params[name] = body.params()
	params[name]["base_hz"] = body.base_pitch()
	print(
		(
			"VOICE: %s f0=%.0f Hz, %.2f s, %.0f ms"
			% [name, body.base_pitch(), float(samples.size()) / Synth.RATE, cost]
		)
	)
