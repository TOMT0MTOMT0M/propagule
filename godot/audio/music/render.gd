extends SceneTree
## Rend les démos hors ligne, avec la partition, l'horloge et les instruments du jeu :
##   godot --headless --path godot --script res://audio/music/render.gd -- --out=<dossier>
## `--only=motif,vol` n'en rend que certaines (`musique_sig_*`, `musique_pluie`) ; `--notes` écrit
## aussi chaque note seule.

const Instruments := preload("res://audio/music/instruments.gd")
const Motif := preload("res://audio/music/motif.gd")
const Bank := preload("res://audio/music/music_bank.gd")
const Sequencer := preload("res://audio/music/sequencer.gd")
const Score := preload("res://audio/music/score.gd")
const Mixing := preload("res://audio/music/mixing.gd")

const STEP := 1.0 / 60.0
## Démo : durée, puis [seconde, ordre, valeur].
const DEMOS := {
	"menu": [20.0, [[0.0, "scene", &"menu"]]],
	"globe": [20.0, [[0.0, "scene", &"globe"]]],
	"vol_danger":
	[
		30.0,
		[
			[0.0, "scene", &"day"],
			[4.5, "scene", &"flight"],
			[16.2, "scene", &"danger"],
			[22.5, "scene", &"day"],
		],
	],
	"cellule":
	[
		42.0,
		[
			[0.0, "scene", &"germ"],
			[9.0, "sig", "sig_organelle"],
			[17.0, "tier", 5],
			[24.0, "sig", "sig_division"],
		],
	],
	"rive-jour": [45.0, [[0.0, "scene", &"day"], [27.0, "roam", true]]],
	"vol": [40.0, [[0.0, "scene", &"day"], [5.5, "scene", &"flight"], [34.0, "scene", &"day"]]],
	"danger":
	[
		36.0,
		[
			[0.0, "scene", &"day"],
			[6.0, "scene", &"danger"],
			[19.0, "scene", &"charge"],
			[25.0, "scene", &"day"],
		],
	],
	"nuit": [45.0, [[0.0, "scene", &"dusk"], [17.0, "scene", &"night"]]],
	"aube": [36.0, [[0.0, "scene", &"dawn"], [0.6, "sig", "sig_night"]]],
	"musique_sig_brood": [6.5, [[0.0, "signature", &"brood"]]],
	"musique_sig_chosen": [12.0, [[0.0, "signature", &"chosen"]]],
	"musique_sig_first_breath":
	[17.0, [[0.0, "scene", &"germ"], [4.0, "signature", &"first_breath"]]],
	"musique_pluie": [30.0, [[0.0, "scene", &"day"], [0.0, "roam", true], [12.0, "rain", true]]],
	# Le monde ouvert : un tour entier du jour (pour mesurer les silences), les autres scènes, puis
	# un extrait court, jour et nuit.
	"ouvert-jour": [320.0, [[0.0, "scene", &"open_day"]]],
	"ouvert-soir": [107.0, [[0.0, "scene", &"open_dusk"]]],
	"ouvert-nuit": [134.0, [[0.0, "scene", &"open_night"]]],
	"ouvert-gite": [94.0, [[0.0, "scene", &"open_den"]]],
	"ouvert-extrait": [90.0, [[0.0, "scene", &"open_day"], [52.0, "scene", &"open_night"]]],
	"parcours":
	[
		122.0,
		[
			[0.0, "scene", &"menu"],
			[13.0, "scene", &"germ"],
			[19.0, "sig", "sig_organelle"],
			[23.0, "tier", 5],
			[26.0, "sig", "sig_division"],
			[31.0, "scene", &"emergence"],
			[45.0, "scene", &"day"],
			[55.0, "sig", "sig_deposit"],
			[58.0, "roam", true],
			[63.0, "scene", &"flight"],
			[82.0, "scene", &"under"],
			[82.0, "muffle", 700.0],
			[90.0, "muffle", 0.0],
			[90.0, "scene", &"day"],
			[93.0, "scene", &"danger"],
			[101.0, "scene", &"night"],
			[109.0, "scene", &"dawn"],
			[109.5, "sig", "sig_night"],
		],
	],
}


func _init() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var folder: String = options.get("out", "user://musique")
	DirAccess.make_dir_recursive_absolute(folder)
	var began := Time.get_ticks_msec()
	var bank := Bank.new()
	bank.start()
	while not bank.is_complete():
		OS.delay_msec(100)
	bank.cancel()
	var open := Bank.new()
	open.start(true)
	while not open.is_complete():
		OS.delay_msec(100)
	open.cancel()
	bank._streams.merge(open._streams)
	print("MUSIC: %d notes in %d ms" % [bank._streams.size(), Time.get_ticks_msec() - began])
	var only: PackedStringArray = str(options.get("only", "")).split(",", false)
	if options.has("notes"):
		DirAccess.make_dir_recursive_absolute(folder.path_join("notes"))
		for name: String in bank._streams:
			bank.fetch(name).save_to_wav(folder.path_join("notes/%s.wav" % name))
	if only.is_empty() or "motif" in only:
		_write(folder.path_join("motif.wav"), _motif(bank))
	for demo: String in DEMOS:
		if only.is_empty() or demo in only:
			var fade := not demo.begins_with("musique_sig")
			var samples := _play(bank, DEMOS[demo][0], DEMOS[demo][1], fade)
			_write(folder.path_join(demo + ".wav"), samples)
	quit()


## Le motif seul, à la harpe, à partir de 0,5 s : dix secondes.
func _motif(bank: Bank) -> PackedFloat32Array:
	var out := _silence(10.0)
	for note: Dictionary in Motif.phrase("harp", 0.0, -8.0):
		var name := Instruments.name_of(note.inst, note.midi, note.beats)
		_add(out, bank.fetch(name), 0.5 + note.beat * Motif.BEAT, note.db, [])
	return out


func _play(bank: Bank, seconds: float, cues: Array, fade: bool) -> PackedFloat32Array:
	var out := _silence(seconds)
	var sequencer := Sequencer.new()
	# [début, fin, son, niveau, coupure] : la coupure arrive après coup.
	var voices := []
	var muffles := []
	var next := 0
	var hush_until := 0.0
	var t := 0.0
	while t < seconds:
		while next < cues.size() and cues[next][0] <= t:
			var cue: Array = cues[next]
			next += 1
			match cue[1]:
				"scene":
					sequencer.wanted = cue[2]
				"tier":
					sequencer.tier = cue[2]
				"roam":
					sequencer.roam = cue[2]
				"sig":
					voices.append([t, bank.fetch(cue[2]), Mixing.SIGNATURE_DB, -1.0, true])
				"muffle":
					muffles.append([t, cue[2]])
				"rain":
					sequencer.heavy_rain = cue[2]
				"signature":
					var written: Dictionary = Score.signature(cue[2])
					hush_until = t + written.hush
					sequencer.wanted = &"silence"
					for voice: Array in voices:
						if voice[3] < 0.0:
							voice[3] = t
					for note: Dictionary in written.notes:
						var start: float = t + written.wait + note.beat * Motif.BEAT
						var key := Instruments.name_of(note.inst, note.midi, note.beats)
						voices.append([start, bank.fetch(key), note.db, -1.0, true])
		var step: Dictionary = sequencer.advance(STEP)
		if step.cut:
			for voice: Array in voices:
				if voice[3] < 0.0 and not voice[4]:
					voice[3] = t
		if step.switched >= 0.0:
			var grid: float = step.switched * Motif.BEAT
			print(
				(
					"MUSIC: switch %s on the grid at %.3f s, played at %.3f s"
					% [sequencer.scene, grid, t]
				)
			)
		for note: Dictionary in step.notes if t >= hush_until else []:
			var name := Instruments.name_of(note.inst, note.midi, note.beats)
			var stream := bank.fetch(name)
			if stream != null:
				var db: float = note.db + Mixing.Buses.SCENE_TRIM_DB.get(sequencer.scene, 0.0)
				voices.append([t, stream, db, -1.0, note.inst == "skin"])
		t += STEP
	for voice: Array in voices:
		var release := [voice[3] - voice[0], Mixing.CUT_DB_PER_S] if voice[3] >= 0.0 else []
		_add(out, voice[1], voice[0], voice[2], release)
	_muffle(out, muffles)
	if fade:
		_fade_in(out)
	return out


## La même entrée en fondu qu'en jeu.
func _fade_in(out: PackedFloat32Array) -> void:
	var frames := int(-Mixing.FADE_FROM_DB / Mixing.FADE_IN_DB_PER_S * Instruments.RATE)
	for n in mini(frames, out.size() / 2):
		var db := Mixing.FADE_FROM_DB + Mixing.FADE_IN_DB_PER_S * n / Instruments.RATE
		var gain := db_to_linear(db)
		out[n * 2] *= gain
		out[n * 2 + 1] *= gain


func _silence(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * Instruments.RATE) * 2)
	return out


## `release` : [secondes après le début, dB perdus par seconde], ou vide.
func _add(
	out: PackedFloat32Array, stream: AudioStreamWAV, at: float, db: float, release: Array
) -> void:
	var first := int(at * Instruments.RATE) * 2
	var gain := db_to_linear(db + Mixing.MASTER_DB)
	var bytes := stream.data
	var count := mini(bytes.size() / 2, out.size() - first)
	var from := count + 1
	var fall := 1.0
	if not release.is_empty():
		from = int(release[0] * Instruments.RATE) * 2
		fall = db_to_linear(-release[1] / Instruments.RATE)
	for i in range(0, count, 2):
		if i >= from:
			gain *= fall
		out[first + i] += bytes.decode_s16(i * 2) / 32768.0 * gain
		out[first + i + 1] += bytes.decode_s16(i * 2 + 2) / 32768.0 * gain


## Imite l'étouffement du monde sous l'eau (`shore/underwater.gd`, sur le bus Master).
func _muffle(out: PackedFloat32Array, keys: Array) -> void:
	if keys.is_empty():
		return
	var next := 0
	var cutoff := 16000.0
	var goal := 16000.0
	var state := [0.0, 0.0, 0.0, 0.0]
	for n in out.size() / 2:
		if next < keys.size() and float(n) / Instruments.RATE >= keys[next][0]:
			goal = keys[next][1] if keys[next][1] > 0.0 else 16000.0
			next += 1
		cutoff += (goal - cutoff) * 0.0004
		var a := 1.0 - exp(-TAU * cutoff / Instruments.RATE)
		for side in 2:
			state[side] += a * (out[n * 2 + side] - state[side])
			state[side + 2] += a * (state[side] - state[side + 2])
			out[n * 2 + side] = state[side + 2]


func _write(path: String, samples: PackedFloat32Array) -> void:
	var error := Instruments.to_wav(samples).save_to_wav(path)
	print("MUSIC: %s -> %s" % [error_string(error), path])
