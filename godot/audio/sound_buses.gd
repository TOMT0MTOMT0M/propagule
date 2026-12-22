extends RefCounted
## Crée les bus par code, sans toucher à `project.godot` ni au bus Master.
## Music, Ambience, Sfx et Ui se déversent dans Game, qui porte le limiteur.

const GAME := &"Game"
const MUSIC := &"Music"
const AMBIENCE := &"Ambience"
const SFX := &"Sfx"
const UI := &"Ui"

## Filtres pilotés par le directeur.
static var music_filter: AudioEffectLowPassFilter
static var ambience_filter: AudioEffectLowPassFilter


static func ensure() -> void:
	if AudioServer.get_bus_index(GAME) != -1:
		return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	limiter.pre_gain_db = 3.5
	_add(GAME, &"Master", [limiter])
	music_filter = _low_pass(6000.0)
	ambience_filter = _low_pass(2500.0)
	# Eau peu profonde : des réflexions courtes et inégales, pas une grande salle lisse.
	_add(MUSIC, GAME, [music_filter, _echoes(97.0, 233.0, -13.0), _reverb(0.55, 0.7, 0.14)])
	_add(AMBIENCE, GAME, [ambience_filter, _echoes(41.0, 113.0, -15.0), _reverb(0.4, 0.75, 0.08)])
	_add(SFX, GAME, [_echoes(29.0, 67.0, -17.0), _reverb(0.3, 0.7, 0.07)])
	_add(UI, GAME, [])


static func set_gain(bus: StringName, db: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), db)


static func _add(bus: StringName, target: StringName, effects: Array) -> void:
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, target)
	for effect: AudioEffect in effects:
		AudioServer.add_bus_effect(index, effect)


static func _low_pass(cutoff: float) -> AudioEffectLowPassFilter:
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = cutoff
	filter.resonance = 0.4
	return filter


static func _reverb(room: float, damping: float, wet: float) -> AudioEffectReverb:
	var reverb := AudioEffectReverb.new()
	reverb.room_size = room
	reverb.damping = damping
	reverb.wet = wet
	reverb.dry = 0.85
	reverb.hipass = 0.12
	return reverb


static func _echoes(first_ms: float, second_ms: float, db: float) -> AudioEffectDelay:
	var delay := AudioEffectDelay.new()
	delay.tap1_delay_ms = first_ms
	delay.tap1_level_db = db
	delay.tap1_pan = -0.55
	delay.tap2_delay_ms = second_ms
	delay.tap2_level_db = db - 5.0
	delay.tap2_pan = 0.45
	delay.feedback_active = false
	return delay
