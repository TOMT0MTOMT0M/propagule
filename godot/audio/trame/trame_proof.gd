extends SceneTree
## Export hors ligne du son de la Trame : chaque recette en WAV, les gestes de l'écran, une
## construction complète et une construction interrompue, avec les mêmes lois que le nœud.
## godot --headless --path godot --script res://audio/trame/trame_proof.gd -- --out=<dossier>

const Mix := preload("res://audio/trame/trame_mix.gd")
const Voices := preload("res://audio/trame/trame_voices.gd")
const BREATH_PATH := "res://audio/ambience/ambience_voices.gd"

const OUT_RATE := 32000
const FRAME := 1.0 / 60.0
## Gain du bus Game, pour écouter au niveau du jeu (échos et réverbération non simulés).
const GAME_DB := 3.5

var _bank := {}
var _out := ""


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if _out.is_empty():
		_out = ProjectSettings.globalize_path("res://").path_join("../out/studio/son/wav")
	DirAccess.make_dir_recursive_absolute(_out)
	for key in Voices.names():
		_bank[key] = Voices.render(key)
	for key: String in _bank:
		# Les os ne diffèrent d'un panoramique à l'autre que par la place : le centre suffit.
		if not key.begins_with("bone_") or key.split("_")[2] == "2":
			_bank[key].save_to_wav(_out.path_join("trame_%s.wav" % key))
	_gestures()
	_construction("trame_construction", false)
	_construction("trame_interrompue", true)
	quit()


func _gestures() -> void:
	var calls := [["open", []]]
	for kind in Voices.GESTURES:
		for cost: float in [0.0, 0.5, 1.0]:
			calls.append(["gesture", [kind, cost]])
	calls.append_array([["refuse", []], ["refuse", []], ["close", []]])
	var mix := Mix.new()
	mix.rng.seed = 7
	var track := PackedVector2Array()
	var at := 0.1
	for call: Array in calls:
		mix.callv(call[0], call[1])
		for cue: Array in mix.cues:
			_add(track, cue, at)
			at += _bank[cue[0]].get_length() + 0.6
		mix.cues.clear()
	_save(track, "trame_gestes", at)


## Déroulé : [étape, durée, de, à]. L'interruption recule les muscles une seconde.
func _construction(title: String, broken: bool) -> void:
	var mix := Mix.new()
	mix.rng.seed = 11
	var steps := [[&"bones", 1.8, 0.0, 1.0]]
	if broken:
		(
			steps
			. append_array(
				[
					[&"muscles", 0.75, 0.0, 0.5],
					[&"muscles", 1.0, 0.5, 0.08],
					[&"muscles", 1.25, 0.08, 1.0],
				]
			)
		)
	else:
		steps.append([&"muscles", 1.5, 0.0, 1.0])
	steps.append_array([[&"parts", 1.0, 0.0, 1.0], [&"skin", 1.7, 0.0, 1.0]])

	var bones := _bone_times(mix.rng, 1.8)
	var lengths := [0.55, 0.3, 0.24, 0.1, 0.42, 0.18, 0.14, 0.05, 0.36, 0.2, 0.08, 0.06]
	var parts := [[0.18, &"mouth"], [0.55, &"eye"], [0.66, &"eye"]]
	var track := PackedVector2Array()
	var state := {"t": 0.0, "low": PackedFloat32Array([0, 0, 0, 0]), "heads": {}}
	var current := &""
	for step: Array in steps:
		var id: StringName = step[0]
		if id != current:
			if current != &"":
				mix.stage_finished(current)
			mix.stage_started(id)
			current = id
		var elapsed := 0.0
		while elapsed < float(step[1]):
			elapsed += FRAME
			var x := clampf(elapsed / float(step[1]), 0.0, 1.0)
			mix.stage(id, lerpf(step[2], step[3], lerpf(x, smoothstep(0.0, 1.0, x), 0.5)))
			while id == &"bones" and not bones.is_empty() and elapsed >= bones[0]:
				var i := 12 - bones.size()
				var side := mix.rng.randf_range(-0.3, 0.3)
				mix.bone_set(lengths[i], Vector3(side, 0.0, 0.0))
				bones.remove_at(0)
			while id == &"parts" and not parts.is_empty() and elapsed >= float(parts[0][0]):
				mix.part_set(parts.pop_front()[1])
			_frame(mix, track, state)
	mix.stage_finished(current)
	mix.stage_started(&"breath")
	var asked := false
	while not asked:
		asked = _frame(mix, track, state)
	var total: float = state.t + 0.3
	var breath: Script = load(BREATH_PATH)
	if breath != null and breath.can_instantiate():
		_bank["breath"] = breath.render("first_breath_0")
		_add(track, ["breath", -9.0, 1.0], state.t)
		total = state.t + _bank["breath"].get_length()
	_save(track, title, total)


func _bone_times(rng: RandomNumberGenerator, length: float) -> Array:
	var times := []
	for i in 12:
		times.append((i + rng.randf_range(0.1, 0.9)) * length / 12.5)
	times.sort()
	return times


## Une image du jeu : sons brefs, puis les couches continues avec leur volume et leur filtre.
func _frame(mix: Mix, track: PackedVector2Array, state: Dictionary) -> bool:
	var from := {}
	for layer in Voices.LAYERS:
		from[layer] = _level(mix, layer)
	var asked := mix.update(FRAME)
	for cue: Array in mix.cues:
		_add(track, cue, state.t)
	mix.cues.clear()
	var first := int(state.t * OUT_RATE)
	var count := int((state.t + FRAME) * OUT_RATE) - first
	if track.size() < first + count:
		track.resize(first + count)
	var w := TAU * minf(mix.skin_hz, OUT_RATE * 0.45) / OUT_RATE
	var alpha := sin(w) / (2.0 * 0.6)
	var b1 := (1.0 - cos(w)) / (1.0 + alpha)
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	for layer in Voices.LAYERS:
		var to := _level(mix, layer)
		if maxf(from[layer], to) <= 0.0:
			continue
		var stream: AudioStreamWAV = _bank["loop_%s" % layer]
		var data := stream.data
		var frames := data.size() / 4
		var head: float = state.heads.get(layer, 0.0)
		var low: PackedFloat32Array = state.low
		for i in count:
			var v := _read(data, frames, head)
			head = fposmod(head + float(stream.mix_rate) / OUT_RATE, frames)
			if layer == &"skin":  # même passe-bas que le bus, forme directe II transposée
				for c in 2:
					var y := v[c] * b1 * 0.5 + low[c * 2]
					low[c * 2] = v[c] * b1 - a1 * y + low[c * 2 + 1]
					low[c * 2 + 1] = v[c] * b1 * 0.5 - a2 * y
					v[c] = y
			track[first + i] += v * lerpf(from[layer], to, float(i) / count)
		state.heads[layer] = head
		state.low = low
	state.t += FRAME
	return asked


func _level(mix: Mix, layer: StringName) -> float:
	var gain: float = mix.gains[layer]
	return 0.0 if gain < 0.001 else gain * db_to_linear(Mix.LAYER_DB[layer])


static func _read(data: PackedByteArray, frames: int, head: float) -> Vector2:
	var i := int(head)
	var j := (i + 1) % frames
	var x := head - i
	var l := lerpf(data.decode_s16(i * 4), data.decode_s16(j * 4), x)
	var r := lerpf(data.decode_s16(i * 4 + 2), data.decode_s16(j * 4 + 2), x)
	return Vector2(l, r) / 32768.0


func _add(track: PackedVector2Array, cue: Array, at: float) -> void:
	var stream: AudioStreamWAV = _bank[cue[0]]
	var data := stream.data
	var frames := data.size() / 4
	var step: float = float(stream.mix_rate) / OUT_RATE * cue[2]
	var first := int(at * OUT_RATE)
	var count := int(frames / step)
	if track.size() < first + count:
		track.resize(first + count)
	var gain := db_to_linear(cue[1])
	for i in count:
		track[first + i] += _read(data, frames, minf(i * step, frames - 1.001)) * gain


func _save(track: PackedVector2Array, title: String, seconds: float) -> void:
	track.resize(int(seconds * OUT_RATE))
	var gain := db_to_linear(GAME_DB) * 32767.0
	var data := PackedByteArray()
	data.resize(track.size() * 4)
	for i in track.size():
		data.encode_s16(i * 4, clampi(int(track[i].x * gain), -32767, 32767))
		data.encode_s16(i * 4 + 2, clampi(int(track[i].y * gain), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = OUT_RATE
	stream.stereo = true
	stream.data = data
	stream.save_to_wav(_out.path_join(title + ".wav"))
	print("%s : %.2f s" % [title, seconds])
