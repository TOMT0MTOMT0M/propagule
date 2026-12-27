extends SceneTree
## Preuve du silence sous le danger et des bruits fins selon la taille
## (`docs/son/danger-et-taille.md`). Sans affichage, puis `danger_measure.py` :
##   godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/danger_proof.gd --
##     --out=<dossier> --mode=<danger|taille|table|cas|boucles> [--place=prairie] [--seed=1]
##     [--mute] [--with=<dossier>] [--still] [--at=herbe:12.5,sauterelles:4]
## `danger` : une bête nous repère, annonce, charge, touche, renonce. Le fond, les pas de la bête,
## les nôtres, les cris et la musique sont gardés à part. `--mute` : sans l'appel `danger`.
## La courbe de chaque retrait va dans `<prise>.courbe.json`.
## `--still` : le joueur ne bouge pas. `--at` : où en est chaque boucle à l'annonce (s).
## `boucles` : écrit l'herbe et les sauterelles nues, pour choisir ces instants.
## `taille` : le même lieu et les mêmes tirages, écoutés par des corps de plus en plus lourds.
## `cas` : les défauts déjà corrigés, chacun rejoué ; sans enregistrement. Verdict : `CAS: PASS`.
## `--with` : prend les scripts de `SWAPPED` dans ce dossier au lieu du jeu.

const Buses := preload("res://audio/sound_buses.gd")
const FineSize := preload("res://audio/ambience/fine_size.gd")
const Levels := preload("res://audio/levels_proof.gd")

const SWAPPED: Array[String] = [
	"music/conductor.gd", "ambience/world_ambience.gd", "ambience/open_world_sound.gd"
]
const FPS := 60
## La scène d'une charge, aujourd'hui et avant.
const CHARGE_SCENES: Array[StringName] = [&"open_alarm", &"danger"]
## [parts {rang du biome: part}, arbres, mer (m)]
const PLACES := {
	"prairie": [{5: 1.0}, Vector3(0.0, 0.04, 0.0), INF],
	"maquis": [{6: 0.9, 10: 0.1}, Vector3(0.1, 0.0, 0.85), INF],
	"cote": [{10: 0.8, 5: 0.2}, Vector3.ZERO, 25.0],
	"marais": [{9: 1.0}, Vector3(0.0, 0.1, 0.0), INF],
}
const WIND := 0.35
const OWN_KG := 18.0
const BEAST_KG := 90.0
## L'histoire (s) : la bête nous repère, annonce à 25 m, part, arrive, frappe, puis renonce.
const SPOTS := 6.0
const WARNS := 9.0
const CHARGES := 10.6
const HITS := 13.4
const CALMS := 14.6
const ENDS := 40.0
const FAR_M := 25.0
## Couches gardées à part, avant le volume du fond : [prise, couches].
const LAYERS := {"insectes": ["sauterelles", "cigales"], "herbe": ["herbe"]}
## Une foulée de la bête (s), un pas du joueur qui recule puis fuit.
const BEAST_STRIDE := 0.11
const OWN_STRIDE := 0.3
const SIZES: Array[float] = [0.5, 4.0, 18.0, 60.0, 230.0]
const SIZE_SECONDS := 13.0
const DETAILS := [
	[1.5, "life_peep"],
	[3.5, "life_buzz"],
	[5.5, "life_rustle"],
	[7.5, "life_plop"],
	[9.5, "scurry"],
	[11.5, "brush"],
]

var _options := {"mode": "danger", "place": "prairie", "seed": "1", "out": "user://danger"}
var _tape: Levels.Tape
var _sound: Node
## Ce qui est gardé à part : nom -> bus.
var _taps := {}
## Dix fois par seconde : [s, vent, mer, appels lointains, vie proche, insectes, part du fond que
## la tension laisse], en dB.
var _curve: Array = []
## Les pas gardés à part ne passent plus par `World` : son volume leur est rendu ici.
var _echo: Array[AudioEffectAmplify] = []
## Les scripts d'un autre dossier, tenus en vie tant qu'ils remplacent ceux du jeu.
var _swapped: Array[Script] = []
var _failed := 0


class Motor:
	extends RefCounted
	var under := false


class Player:
	extends Node
	var motor := Motor.new()


class Life:
	extends Node
	var now := {"hour": 0.0, "sheltered": false, "over": false}


## Ce que le chef d'orchestre lit du monde ouvert.
class Game:
	extends Node
	var is_open := true
	var paused := false
	var player := Player.new()
	var _life := Life.new()
	var _sound: Node


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _tape != null:
		_tape.pace()
	return false


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	# L'ambiance tire ses premières attentes dès sa création.
	seed(int(_options.seed))
	if _options.mode == "table":
		_table()
		quit()
		return
	for name in SWAPPED:
		if _options.has("with"):
			var script: Script = load(str(_options["with"]).path_join(name.get_file()))
			script.take_over_path("res://audio/" + name)
			_swapped.append(script)
	Buses.ensure()
	_sound = load("res://audio/ambience/open_world_sound.gd").new()
	root.add_child(_sound)
	_sound.setup(null, 1)
	_sound.set_process(false)
	_sound.ambience().set_process(false)
	while not _sound.is_ready():
		OS.delay_msec(20)
		await process_frame
	_sound.ambience().set_wind_level(WIND)
	_settle_in(PLACES[_options.place])
	if _options.mode == "taille":
		await _sizes()
	elif _options.mode == "boucles":
		_loops()
	elif _options.mode == "cas":
		await _cases()
	else:
		await _danger()
	_sound.queue_free()
	await process_frame
	print("DANGER: done")
	quit()


func _table() -> void:
	for mass in SIZES:
		var words := "TAILLE: %5.1f kg" % mass
		for kind: StringName in FineSize.KINDS:
			words += "  %s %+.1f dB" % [kind, FineSize.of(mass, kind).x]
		var hz := FineSize.of(mass, &"insect").y
		print(words + "  coupure %.0f Hz  hauteur %.2f" % [hz, FineSize.answer(mass)])


func _settle_in(place: Array) -> void:
	var shares := PackedFloat32Array()
	shares.resize(12)
	for biome: int in place[0]:
		shares[biome] = place[0][biome]
	_sound.hear({"biomes": shares, "sea": place[2], "sea_way": Vector2.DOWN, "altitude": 100.0})
	_sound.trees(place[1].x, place[1].y, place[1].z)


func _start(take: String) -> void:
	_sound.set_process(true)
	_sound.ambience().set_process(true)
	_tape = Levels.Tape.new()
	for name: String in _taps:
		_tape.tap(name, _taps[name])
		if name in ["betes", "nous", "fins"]:
			_echo.append(AudioEffectAmplify.new())
			AudioServer.add_bus_effect(2, _echo[-1], 0)
	for name: String in LAYERS:
		var bus := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, "Layer_" + name)
		AudioServer.set_bus_send(bus, &"WorldBed")
		_tape._taps[name] = AudioEffectRecord.new()
		AudioServer.add_bus_effect(bus, _tape._taps[name])
	seed(int(_options.seed))
	await _frames(6.0, OWN_KG)
	_tape.start()
	_tape.mark(take)


func _frames(seconds: float, mass: float) -> void:
	for i in roundi(seconds * FPS):
		_sound.follow(1.0 / FPS, 0.0, {"mass": mass, "night": 0.0})
		for effect in _echo:
			effect.volume_db = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"World"))
		if _tape != null:
			for name: String in LAYERS:
				for layer: String in LAYERS[name]:
					var player: AudioStreamPlayer = _sound._players.get(layer)
					# Jamais deux fois le même : reposer un bus à chaque image fait tomber Godot.
					if player != null and player.bus != "Layer_" + name:
						player.bus = "Layer_" + name
		await process_frame


## Pose les boucles du fond : `--at` dit où elles en seront dans `lead` secondes ; sinon, au début.
func _place_loops(lead: float) -> void:
	var wanted := {}
	for part: String in str(_options.get("at", "")).split(",", false):
		wanted[part.get_slice(":", 0)] = float(part.get_slice(":", 1))
	for players: Dictionary in [_sound._players, _sound.ambience()._players]:
		for layer: String in players:
			var length: float = players[layer].stream.get_length()
			players[layer].seek(fposmod(float(wanted.get(layer, lead)) - lead, length))


func _loops() -> void:
	DirAccess.make_dir_recursive_absolute(_options.out)
	for layer: String in ["herbe", "sauterelles"]:
		var stream: AudioStreamWAV = _sound._bank.fetch(_sound._sound(layer))
		stream.save_to_wav(str(_options.out).path_join("boucle-%s.wav" % layer))


func _new_game() -> Game:
	var game := Game.new()
	game._sound = _sound
	game.add_child(game._life)
	game.add_child(game.player)
	root.add_child(game)
	return game


## Chargé ici seulement : il tient `world_ambience.gd`, qui peut venir d'ailleurs.
func _new_conductor(game: Game) -> Node:
	var conductor: Node = load("res://audio/music/conductor.gd").new(game, true)
	root.add_child(conductor)
	return conductor


func _danger() -> void:
	var game := _new_game()
	var conductor := _new_conductor(game)
	var herd: Node = load("res://audio/voice/herd_voices.gd").new()
	root.add_child(herd)
	herd.setup(5)
	herd.species(1, {"seed": 11, "mass_g": int(BEAST_KG * 1000.0), "legs": 4, "habitat": "land"})
	var steps: Node = load("res://audio/voice/herd_steps.gd").new()
	root.add_child(steps)
	steps.setup(_sound.ambience(), func(_at: Vector3) -> String: return "herbe")
	herd.voiced.connect(steps.make_way)
	while not (conductor._bank.is_complete() and herd.is_ready()):
		OS.delay_msec(20)
		await process_frame
	_taps = {
		"fond": [&"World"],
		"betes": [steps.ALL],
		"nous": [&"WorldMoves"],
		"cris": [Buses.VOICE],
		"musique": [&"Score"],
	}
	await _start("calme")
	_place_loops(WARNS)
	await _story(herd, steps)
	_stop("danger-%s-g%s" % [_options.place, _options.seed])
	for node: Node in [steps, herd, conductor, game]:
		node.queue_free()


func _story(herd: Node, steps: Node) -> void:
	var ear := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, 0.0))
	var quiet := _options.has("mute")
	var beast_next := CHARGES
	var own_next := 1.0
	var paw := 0
	var walked := 0.0
	var told := -1.0
	_curve = []
	for frame in roundi(ENDS * FPS):
		var now := frame / float(FPS)
		var level := 0.0
		if now >= SPOTS and now < WARNS:
			level = 0.2
		elif now >= WARNS and now < CHARGES:
			level = 0.5
		elif now >= CHARGES and now < CALMS:
			level = 1.0
		if level != told:
			told = level
			if frame > 0:
				_tape.mark({0.0: "retour", 0.2: "repere", 0.5: "annonce", 1.0: "charge"}[level])
		if not quiet:
			_sound.danger(level)
		var metres := FAR_M
		if now >= CHARGES:
			metres = lerpf(FAR_M, 1.5, clampf((now - CHARGES) / (HITS - CHARGES), 0.0, 1.0))
		var at := Vector3(0.0, 0.0, -metres)
		# La menace part d'elle-même, au changement de posture.
		var posture := 0
		if level > 0.2:
			posture = herd.THREATEN if level < 0.75 else herd.CHARGE
		var order := {"id": 0, "group": 0, "species": 1, "seed": 0, "posture": posture}
		var orders: Array[Dictionary] = [order]
		for group: Dictionary in herd._groups.values():
			group["contact_at"] = INF
		herd.follow(1.0 / FPS, orders, {0: at}, ear, 0.0)
		if now >= beast_next and now < HITS:
			beast_next += BEAST_STRIDE
			steps.contact(0, at + Vector3(0.2 * (paw % 2), 0.0, 0.0), BEAST_KG, 1.0, paw % 4)
			paw += 1
		steps.follow(1.0 / FPS, ear)
		if now >= own_next and now < HITS and not _options.has("still"):
			own_next += OWN_STRIDE if now > WARNS else 2.0 * OWN_STRIDE
			walked += 0.6
			_sound.step(&"herbe", OWN_KG, 1.0, -1, Vector3(walked, 0.0, 0.0))
		await _frames(1.0 / FPS, OWN_KG)
		if frame % 6 == 0:
			_note(now)


# --- Les cas ---


## Rejoue les défauts trouvés à la relecture. Aucun ne regarde un réglage : seulement ce qui casse.
func _cases() -> void:
	_sound.set_process(true)
	_sound.ambience().set_process(true)
	var cases: Array[Callable] = [_case_watched, _case_hesitant, _case_death, _case_dive]
	cases.append_array([_case_forgotten, _case_journey, _case_lull, _case_voices])
	for case in cases:
		var game := _new_game()
		var conductor := _new_conductor(game)
		var needed: Array[StringName] = [&"danger", &"death"]
		conductor._bank.want(needed)
		while not conductor._bank.is_complete():
			OS.delay_msec(20)
			await process_frame
		await _live(2.0, 0.0)
		await case.call(game, conductor)
		_sound.danger(0.0)
		conductor.queue_free()
		game.queue_free()
		await _live(30.0, 0.0)
	print("CAS: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))


## Le jeu tourne `seconds` ; `level` < 0 : personne n'appelle `danger`. `seen` est lu chaque image.
func _live(seconds: float, level: float, seen := Callable(), night := 0.0) -> void:
	for i in roundi(seconds * FPS):
		if level >= 0.0:
			_sound.danger(level)
		_sound.follow(1.0 / FPS, 0.0, {"mass": OWN_KG, "night": night})
		await process_frame
		if seen.is_valid():
			seen.call()


func _expect(what: String, right: bool, found: String) -> void:
	_failed += 0 if right else 1
	print("CAS: %s  %s (%s)" % ["ok   " if right else "FAUX ", what, found])


func _volume(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	return AudioServer.get_bus_volume_db(index) if index != -1 else 0.0


## Repérés pendant une minute : la vie est muette, la musique ne bouge pas, le vent reste naturel.
func _case_watched(_game: Game, conductor: Node) -> void:
	var clock: RefCounted = conductor._sequencer
	var scene: StringName = clock.wanted
	var moved := [0]
	var look := func() -> void:
		moved[0] += int(conductor._sequencer != clock or clock.wanted != scene)
	await _live(60.0, 0.2, look)
	_expect("0,2 tenu, musique", moved[0] == 0, "%s, %d images ailleurs" % [clock.wanted, moved[0]])
	var wind := _volume(&"WorldBed") + linear_to_db(_sound.ambience().bed_hold())
	_expect("0,2 tenu, vent", wind > -2.5, "%.1f dB" % wind)
	var life := maxf(_volume(&"WorldFauna0"), _volume(&"WorldLife0"))
	var insects: bool = _sound._players.has("sauterelles")
	_expect("0,2 tenu, vie", life < -50.0 and not insects, "%.0f dB" % life)


## La bête hésite : 0,2 et 0 en alternance, 1 à 3 s chacun. Les insectes se taisent une seule fois.
func _case_hesitant(_game: Game, _conductor: Node) -> void:
	var loudest := [0.0, -80.0]
	var look := func() -> void:
		var player: AudioStreamPlayer = _sound._players.get("sauterelles")
		loudest[0] = maxf(loudest[0], db_to_linear(player.volume_db) if player != null else 0.0)
		loudest[1] = maxf(loudest[1], maxf(_volume(&"WorldFauna0"), _volume(&"WorldLife0")))
	await _live(1.0, 0.2)
	var spent := 0.0
	var on := false
	while spent < 20.0:
		var span := randf_range(1.0, 3.0)
		await _live(span, 0.2 if on else 0.0, look)
		spent += span
		on = not on
	await _live(1.0, 0.2, look)
	var found := "insectes %.4f, vie %.0f dB au plus" % [loudest[0], loudest[1]]
	_expect("la bête hésite", loudest[0] < 0.002 and loudest[1] < -40.0, found)
	# Le retour repart du début : muets 3 s, revenus au bout de 24.
	loudest[0] = 0.0
	await _live(3.0, 0.0, look)
	var early: float = loudest[0]
	await _live(24.0, 0.0, look)
	_expect("puis ils reviennent", early < 0.002 and loudest[0] > 0.05, "%.3f" % loudest[0])


## Tué sous la charge : la phrase de mort sonne une fois, entière.
func _case_death(game: Game, conductor: Node) -> void:
	await _live(5.0, 1.0)
	var before: StringName = conductor._sequencer.scene
	game._life.now.over = true
	await _live(4.0, 1.0)
	var clock: RefCounted = conductor._sequencer
	var dying: bool = clock.scene == &"death"
	await _live(12.0, 0.0)
	var same: bool = conductor._sequencer == clock
	var kept := "gardée" if same else "refaite"
	var found := "scène %s puis %s, horloge %s" % [before, clock.scene, kept]
	_expect("tué sous la charge", before in CHARGE_SCENES and dying and same, found)


## Plonger sous la charge : aucune note de harpe. En ressortant, la charge est toujours là.
func _case_dive(game: Game, conductor: Node) -> void:
	await _live(5.0, 1.0)
	var before: StringName = conductor._sequencer.scene
	var harps := [0]
	var look := func() -> void:
		for note: Dictionary in conductor._sequencer._pending:
			harps[0] += int(note.get("inst", "") == "harp")
	game.player.motor.under = true
	await _live(4.0, 1.0, look)
	var under: StringName = conductor._sequencer.scene
	game.player.motor.under = false
	await _live(2.0, 1.0, look)
	var after: StringName = conductor._sequencer.scene
	var right: bool = harps[0] == 0 and under == &"silence"
	right = right and before in CHARGE_SCENES and after in CHARGE_SCENES
	var found := "%s, %s, %s ; harpe en attente %d images" % [before, under, after, harps[0]]
	_expect("plongée sous la charge", right, found)


## Une charge dont personne n'annonce la fin : tenue 1 s, puis levée, et le fond revient.
func _case_forgotten(_game: Game, _conductor: Node) -> void:
	await _live(3.0, 1.0)
	var near_db := _volume(&"WorldNear")
	_expect("rien ne vole près de l'oreille", near_db < -60.0, "%.0f dB" % near_db)
	await _live(0.8, -1.0)
	var held: float = _sound.danger_level
	await _live(0.4, -1.0)
	var left: float = _sound.danger_level
	await _live(12.0, -1.0)
	var bed := _volume(&"WorldBed")
	var found := "%.1f à 0,8 s, %.1f à 1,2 s, fond %.1f dB à 13 s" % [held, left, bed]
	_expect("appel oublié", held == 1.0 and left == 0.0 and bed > -0.5, found)


## Voyager sous la charge : le fond remonte sans marche.
func _case_journey(game: Game, _conductor: Node) -> void:
	await _live(3.0, 1.0)
	var bus := AudioServer.get_bus_index(&"WorldBed")
	# [volume de l'image d'avant, plus grande marche]
	var climb := [AudioServer.get_bus_volume_db(bus), 0.0]
	var from: float = climb[0]
	game.is_open = false
	_sound.quiet()
	for i in roundi(0.7 * FPS):
		await process_frame
		var now := AudioServer.get_bus_volume_db(bus)
		climb = [now, maxf(climb[1], now - climb[0])]
	var found := "de %.1f à %.1f dB, %.2f dB par image au plus" % [from, climb[0], climb[1]]
	_expect("voyage sous la charge", from < -4.0 and climb[0] > -0.1 and climb[1] < 1.0, found)


## La nuit, 60 s après une alerte, l'accalmie prend les insectes en fondu, pas d'un coup.
func _case_lull(_game: Game, _conductor: Node) -> void:
	await _live(2.0, 1.0)
	await _live(55.0, 0.0, Callable(), 1.0)
	var ambience: Node = _sound.ambience()
	ambience._lull = 0.0
	ambience._lull_left = INF
	ambience._lull_due = INF
	await _live(5.0, 0.0, Callable(), 1.0)
	var insects: AudioStreamPlayer = _sound._players["sauterelles"]
	var full := db_to_linear(insects.volume_db)
	ambience._lull = ambience.LULL_DB
	await _live(0.3, 0.0, Callable(), 1.0)
	var goal: float = _sound.goals()["sauterelles"]
	var fallen := (full - db_to_linear(insects.volume_db)) / (full - goal)
	ambience._lull_left = 0.0
	ambience._lull_due = 20.0
	_expect("accalmie de nuit", fallen < 0.6, "%.0f %% de la chute en 0,3 s" % (100.0 * fallen))


## Le cri d'une charge efface la musique au calme ; sous la charge, il ne la creuse pas deux fois.
func _case_voices(_game: Game, conductor: Node) -> void:
	var still := _volume(&"Score")
	conductor.heard_call("charge", 10.0)
	await _live(0.5, 0.0)
	var under_cry := _volume(&"Score") - still
	await _live(8.0, 0.0)
	await _live(4.0, 1.0)
	var beating := _volume(&"Score")
	conductor.heard_call("charge", 10.0)
	await _live(0.5, 1.0)
	var deeper := _volume(&"Score") - beating
	var found := "%.1f dB au calme, %.1f dB de plus sous la charge" % [under_cry, deeper]
	_expect("cri de charge et musique", under_cry < -4.0 and absf(deeper) < 0.1, found)


func _note(now: float) -> void:
	var row: Array = [snappedf(now, 0.01)]
	for bus: StringName in [&"WorldBed", &"WorldSea", &"WorldFauna0", &"WorldLife0"]:
		var index := AudioServer.get_bus_index(bus)
		row.append(snappedf(AudioServer.get_bus_volume_db(index), 0.1))
	var insects: AudioStreamPlayer = _sound._players.get("sauterelles")
	row.append(snappedf(insects.volume_db, 0.1) if insects != null else -80.0)
	row.append(snappedf(linear_to_db(_sound.ambience().bed_hold()), 0.1))
	_curve.append(row)


func _sizes() -> void:
	var ambience: Node = _sound.ambience()
	# Le monde ouvert ne les demande pas encore : ici, si.
	ambience.Bank.prepare(ambience.sounds_of(["scurry", "brush"]))
	while ambience._bank.fetch("brush_3") == null or ambience._bank.fetch("scurry_3") == null:
		OS.delay_msec(20)
		await process_frame
	var fine: Array = [&"WorldMoves"]
	for i: int in ambience.LIFE_SLOTS:
		fine.append(StringName("WorldLife%d" % i))
	for i: int in ambience.SCURRY_SLOTS:
		fine.append(StringName("WorldScurry%d" % i))
	_taps = {"fins": fine}
	await _start("lieu")
	for mass in SIZES:
		# Mêmes tirages pour chaque corps : seule sa masse change ce qu'on entend.
		ambience._next_life = INF
		ambience._next_animal = INF
		_tape.mark("%.1f" % mass)
		seed(int(_options.seed))
		_place_loops(0.0)
		ambience._gust = 1.0
		ambience._gust_goal = 1.0
		ambience._gust_left = 0.0
		var at := 0.0
		for detail: Array in DETAILS:
			await _frames(detail[0] - at, mass)
			at = detail[0]
			seed(hash(detail[1]) + int(_options.seed))
			ambience._last = {}
			ambience._life_slot = 0
			match detail[1]:
				"scurry":
					ambience.scurry(3.0, 0.3, 0.3)
				"brush":
					ambience.brush(3.0)
				_:
					ambience._sound_life(detail[1])
		await _frames(SIZE_SECONDS - at, mass)
	_stop("taille-%s-g%s" % [_options.place, _options.seed])


func _stop(take: String) -> void:
	var path := str(_options.out).path_join(take)
	_tape.stop(path)
	if not _curve.is_empty():
		var file := FileAccess.open(path + ".courbe.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(_curve))
