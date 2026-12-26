extends RefCounted
## Relevé, image par image, de tout ce que joue le serveur de son : de quoi refaire le mélange
## hors ligne (`herd_steps_measure.py`).

const FPS := 60

var buses := {}
var changes: Array = []
var plays: Array = []
var streams := {}
var folder := ""
var _known := {}
var _live := {}


func take(tree: SceneTree, frame: int, tag_of: Callable) -> void:
	for i in AudioServer.bus_count:
		_take_bus(i, frame)
	var seen := {}
	for node: Node in tree.root.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		if not player.playing or not player.has_stream_playback():
			continue
		var playback := player.get_stream_playback().get_instance_id()
		seen[playback] = true
		if not _live.has(playback):
			_live[playback] = plays.size()
			(
				plays
				. append(
					{
						"from": frame,
						"to": -1,
						"stream": _stream(player.stream),
						"bus": String(player.bus),
						"tag": tag_of.call(player),
						# Une boucle part de n'importe où.
						"at": player.get_playback_position() if player.stream.loop_mode else 0.0,
						"curve": [],
					}
				)
			)
		var curve: Array = plays[_live[playback]]["curve"]
		var now := [frame, snappedf(player.volume_db, 0.001), snappedf(player.pitch_scale, 1e-5)]
		if curve.is_empty() or curve[-1][1] != now[1] or curve[-1][2] != now[2]:
			curve.append(now)
	for playback: int in _live.keys():
		if not seen.has(playback):
			plays[_live[playback]]["to"] = frame
			_live.erase(playback)


func _take_bus(index: int, frame: int) -> void:
	var name := String(AudioServer.get_bus_name(index))
	var effects: Array = []
	for i in AudioServer.get_bus_effect_count(index):
		var effect := AudioServer.get_bus_effect(index, i)
		var kind := effect.get_class().trim_prefix("AudioEffect")
		var row := {"kind": kind, "on": AudioServer.is_bus_effect_enabled(index, i)}
		for key: String in [
			"cutoff_hz",
			"resonance",
			"db",
			"pan",
			"volume_db",
			"ceiling_db",
			"pre_gain_db",
			"release"
		]:
			var value: Variant = effect.get(key)
			if value != null:
				row[key] = snappedf(value, 0.0001)
		effects.append(row)
	var state := {
		"send": String(AudioServer.get_bus_send(index)),
		"db": snappedf(AudioServer.get_bus_volume_db(index), 0.001),
		"effects": effects,
	}
	if state != _known.get(name):
		_known[name] = state
		changes.append([frame, name, state])


func _stream(stream: AudioStream) -> int:
	var id := stream.get_instance_id()
	if not streams.has(id):
		var wav := stream as AudioStreamWAV
		if wav == null:
			printerr("herd_steps_proof: %s cannot be tapped" % stream.get_class())
			return -1
		var number := streams.size()
		var error := wav.save_to_wav(folder.path_join("%d.wav" % number))
		if error != OK:
			printerr("herd_steps_proof: stream %d not saved" % number)
		streams[id] = {
			"number": number,
			"hash": str(hash(wav.data)),
			"loop": wav.loop_mode,
			"begin": wav.loop_begin,
			"end": wav.loop_end,
			# Gardé : un numéro d'objet rendu peut resservir.
			"hold": wav,
		}
	return streams[id]["number"]


func save(marks: Array, heard: Array, names: Dictionary) -> void:
	var list: Array = []
	for id: int in streams:
		var row: Dictionary = streams[id].duplicate()
		row.erase("hold")
		row["name"] = names.get(row["hash"], "")
		list.append(row)
	var file := FileAccess.open(folder.path_join("releve.json"), FileAccess.WRITE)
	(
		file
		. store_string(
			(
				JSON
				. stringify(
					{
						"fps": FPS,
						"changes": changes,
						"plays": plays,
						"streams": list,
						"marks": marks,
						"heard": heard,
					}
				)
			)
		)
	)
