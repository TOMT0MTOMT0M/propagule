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
	_add(GAME, &"Master", [limiter])
	music_filter = _low_pass(6000.0)
	ambience_filter = _low_pass(2500.0)
	_add(MUSIC, GAME, [music_filter, _reverb(0.92, 0.35, 0.34)])
	_add(AMBIENCE, GAME, [ambience_filter, _reverb(0.8, 0.6, 0.2)])
	_add(SFX, GAME, [_reverb(0.6, 0.55, 0.14)])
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
