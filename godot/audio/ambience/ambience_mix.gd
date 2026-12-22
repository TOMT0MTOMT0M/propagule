extends RefCounted
## Bus et lecteurs communs à l'ouverture et au monde. Tout passe par le limiteur du maître.

const Buses := preload("res://audio/sound_buses.gd")

const SILENT := 0.0001


## Crée le bus au besoin, avec son filtre passe-bas, et rend ce filtre.
static func bus(name: StringName, gain := 0.0) -> AudioEffectLowPassFilter:
	Buses.ensure()
	var index := AudioServer.get_bus_index(name)
	if index == -1:
		index = AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, name)
		AudioServer.set_bus_send(index, Buses.GAME)
		# La table de `sound_buses.gd` l'emporte sur `gain`.
		AudioServer.set_bus_volume_db(index, Buses.LEVELS.get(name, gain))
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = 16000.0
		AudioServer.add_bus_effect(index, filter)
	return AudioServer.get_bus_effect(index, 0)


static func loop(owner: Node, stream: AudioStreamWAV, name: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = name
	player.volume_db = linear_to_db(SILENT)
	owner.add_child(player)
	player.play(randf() * stream.get_length())
	return player


## Lecture unique ; le lecteur se libère seul. Rend le lecteur, ou null sans son.
static func shot(
	owner: Node, stream: AudioStreamWAV, name: StringName, db: float, pitch := 1.0
) -> AudioStreamPlayer:
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = name
	player.volume_db = db + randf_range(-1.5, 1.0)
	player.pitch_scale = pitch * randf_range(0.96, 1.04)
	player.finished.connect(player.queue_free)
	owner.add_child(player)
	player.play()
	return player


## Glisse l'amplitude vers `goal` (linéaire) : aucun à-coup, même après un saut dans le temps.
static func glide(player: AudioStreamPlayer, goal: float, delta: float, speed := 2.5) -> void:
	var now := db_to_linear(player.volume_db)
	now = lerpf(now, goal, 1.0 - exp(-delta * speed))
	player.volume_db = linear_to_db(maxf(now, SILENT))
