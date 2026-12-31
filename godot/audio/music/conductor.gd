extends Node
## Branche la musique sur le jeu sans que le jeu la connaisse : un seul ajout dans `game.gd`
## (`add_child(Conductor.new(self))`), et un autre dans `world/open_world.gd`, avec `true` : là,
## seule `_open_scene` choisit. Ce nœud lit l'état affiché (écran, ouverture, cellule, rive)
## et ne le modifie pas ; il choisit la scène, l'horloge (`sequencer.gd`) fait le reste.
## Il déclenche seul les signatures de la portée, du choix du petit et de la première inspiration.

const AmbienceBank := preload("res://audio/ambience/ambience_bank.gd")
const Bank := preload("res://audio/music/music_bank.gd")
const Buses := preload("res://audio/sound_buses.gd")
const CreatureVoice := preload("res://audio/voice/creature_voice.gd")
const Ebb := preload("res://game/ebb.gd")
const Opening := preload("res://audio/ambience/opening_soundtrack.gd")
const Instruments := preload("res://audio/music/instruments.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Mixing := preload("res://audio/music/mixing.gd")
const Motif := preload("res://audio/music/motif.gd")
const Score := preload("res://audio/music/score.gd")
const Sequencer := preload("res://audio/music/sequencer.gd")
const WorldAmbience := preload("res://audio/ambience/world_ambience.gd")

const BUS := &"Score"
const VOICES := 48
## Événements du pont (`game_world.gd`).
const TIER_UP := 2
const DIED := 4
const DIVIDED := 6
const DRAFTED := 8
## Heures de la règle de la rive : 1 crépuscule, 2 nuit.
const DUSK_HOUR := 0.85
const NIGHT_HOUR := 1.8
## Danger de la cellule : entre ces deux seuils, rien ne change (pas de va-et-vient).
const CELL_DANGER_ON := 0.6
const CELL_DANGER_OFF := 0.3
## La sortie de l'eau va jusqu'au bout de sa phrase. Le vol, lui, n'a plus de délai : la mesure
## suffit à amortir les petits bonds (voir `sequencer.gd`).
const EMERGENCE_HOLD := 5 * Motif.BAR_BEATS * Motif.BEAT
## Secondes de l'ouverture où les premières notes tombent dans la goutte.
const OPENING_CUES := [[47.6, 1], [53.8, 2]]
const PAUSE_DB := Buses.PAUSE_DB
## Pluie (0 à 1, celle du son d'ambiance) au-delà de laquelle la musique se raréfie, et en deçà de
## laquelle elle revient.
const RAIN_ON := 0.55
const RAIN_OFF := 0.4
## Scènes où la musique se retire d'elle-même.
const ALARMS: Array[StringName] = [&"danger", &"charge", &"open_alarm"]
## Bus de la rive qui reculent sous la voix.
const SHORE_BUSES: Array[StringName] = [&"World", &"WorldRiver"]
## Niveau de ces bus dans la table, puis celui de la partition.
const SHORE_DB: Array[float] = [Buses.LEVELS[&"World"], Buses.LEVELS[&"WorldRiver"]]
const SCORE_DB: float = Buses.LEVELS[BUS]
## Cris du monde ouvert qui effacent le son : alerte, fuite, menace, charge, et les réponses d'une
## bête touchée. Un contact ne compte pas.
const URGENT_CALLS: Array[String] = [
	"alert", "flight", "threat", "charge", "hurt", "reopened", "death"
]
## Effacement entier sous `x` m, nul au-delà de `y` m.
const CALL_M := Vector2(15.0, 60.0)
## Tenue après le dernier cri, puis retour (s) : plus lent que sur la rive, pour ne pas pomper.
const CALL_HOLD_S := 2.5
const CALL_RELEASE_S := 3.5
## Danger du monde ouvert (`open_world_sound.gd`, `danger_level`) : au-delà du premier seuil une
## bête annonce, et la musique se tait ; au-delà du second elle charge, et le coeur de peau bat.
const OPEN_ALARM := Vector2(0.25, 0.75)
## On monte d'un cran tout de suite ; on n'en redescend qu'après tant de secondes plus bas (de la
## charge à l'annonce, puis de l'annonce au calme) : deux charges de suite ne font qu'une alarme.
const OPEN_ALARM_FALL_S := Vector2(2.5, 6.0)

## L'effacement en cours sous les cris (0 à 1), sa profondeur visée et le temps qu'il reste tenu.
static var call_env := 0.0
static var _call_depth := 0.0
static var _call_left := 0.0
static var _call_frame := -1
## Un chef vit : c'est lui qui écrit les bus.
static var _leading := false
## Numéros des bus de la partition et de la rive (-1 : pas encore né), justes tant qu'il y a
## `_bus_count` bus.
static var _bus_count := -1
static var _score_bus := -1
static var _shore_buses := PackedInt32Array()

var _game: Node
## Le monde ouvert : ni écran, ni cellule, ni signature ; `_game` est alors `open_world.gd`.
var _open := false
## `--music-trace` : chaque scène et chaque note dans le journal.
var _trace := "--music-trace" in OS.get_cmdline_user_args()
var _bank := Bank.new()
var _sequencer := Sequencer.new()
var _playback: AudioStreamPlaybackPolyphonic
var _voices: Array[Dictionary] = []
## Notes hors partition, à lancer plus tard : [secondes restantes, note].
var _later: Array = []
var _world: Node
var _opening := -1.0
var _hold := 0.0
## La partition tourne (elle ne part que quand sa première mesure est rendue).
var _playing := false
var _fading_in := true
var _logged := false
var _silent := 0.0
var _mourning := 0.0
var _in_danger := false
## Monde ouvert : 0 calme, 1 une bête annonce, 2 elle charge ; et depuis quand c'est retombé.
var _alarm := 0
var _alarm_low := 0.0
## La correction de niveau du lieu (`Buses.CELL_TRIM_DB`, `OPEN_TRIM_DB`), vide ailleurs.
var _place_trim := {}
var _was_passing := false
var _was_dawn := false
var _transpose := 0
var _tracked := false
## Volume de la partition avant effacement : fondu d'entrée et pause.
var _level := Mixing.FADE_FROM_DB
var _duck := 0.0
var _callers: Array[AudioStreamPlayer] = []
var _warmed := false
## Secondes pendant lesquelles la partition se tait (signature en cours).
var _hush := 0.0
var _ebb: Node
var _ebb_step := 0
var _was_brooding := false
var _was_chosen := false
var _was_home := true
## La première inspiration vient de sonner : le passage qui suit ne redit pas le motif.
var _born := false


func _init(game: Node, open := false) -> void:
	_game = game
	_open = open


func _ready() -> void:
	_leading = true
	Mix.bus(BUS)
	var player := AudioStreamPlayer.new()
	var polyphonic := AudioStreamPolyphonic.new()
	polyphonic.polyphony = VOICES
	player.stream = polyphonic
	player.bus = BUS
	add_child(player)
	player.play()
	_playback = player.get_stream_playback()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), Buses.LEVELS[BUS] + _level)
	# Muette, pas absente : les cris effacent toujours l'ambiance, le jeu sonne comme avec elle.
	if "--no-music" in OS.get_cmdline_user_args():
		AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS), true)
	if not _open:
		get_tree().node_added.connect(_on_node_added)
	Bank.close_with.call_deferred(get_tree().root)
	_bank.start(_open)
	if _open:
		_place_trim = Buses.OPEN_TRIM_DB
		_bank.want([&"danger"])
	if not _open and _game.get("_shore") != null:
		_bank.want(Bank.SHORE)


func _exit_tree() -> void:
	_playback = null
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
	# Le chef vit autant que le jeu : la banque d'ambiance partagée s'arrête avec lui. Dans le monde
	# ouvert, c'est `open_world_sound.gd` qui l'arrête.
	if not _open:
		AmbienceBank.shutdown()
	Buses.voice_duck_db = 0.0
	forget_calls()
	_leading = false


func _process(delta: float) -> void:
	_bank.pump()
	if not _open:
		_follow_events()
	_silent = maxf(_silent - delta, 0.0)
	_mourning = maxf(_mourning - delta, 0.0)
	_hold = maxf(_hold - delta, 0.0)
	_hush = maxf(_hush - delta, 0.0)
	if _open:
		_follow_rain(_game._sound.ambience())
		_follow_danger(delta)
	else:
		_follow_ebb()
		_follow_shore()
	_ask(_scene())
	if _playing:
		var step := _sequencer.advance(delta)
		if step.cut:
			for voice in _voices:
				voice.fading = voice.cuttable
		if _trace and step.switched >= 0.0:
			print("MUSIC: %.1f s, scene %s" % [Time.get_ticks_msec() / 1000.0, _sequencer.scene])
		if _hush <= 0.0:
			for note: Dictionary in step.notes:
				_sing(note)
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= delta
		if _later[i][0] <= 0.0:
			_sing(_later[i][1])
			_later.remove_at(i)
	_fade(delta)
	_mix(delta)
	_warm()


## Joue une signature : `brood`, `chosen`, `first_breath` (la partition s'éteint et se tait), ou
## `organelle`, `division`, `deposit`, `night` (par-dessus la musique).
func signature(name: StringName) -> void:
	if name not in Score.SIGNATURES:
		_sing({"name": "sig_%s" % name})
		return
	var written: Dictionary = Score.signature(name)
	_fade_all()
	_hush = written.hush
	_transpose = 0
	_born = _born or name == &"first_breath"
	for note: Dictionary in written.notes:
		note.keep = true
		_later.append([written.wait + note.beat * Motif.BEAT, note])


func _fade_all() -> void:
	_later.clear()
	for voice in _voices:
		voice.fading = true


## L'Étiage : la musique se tait pendant qu'on gonfle, puis vient la première inspiration.
func _follow_ebb() -> void:
	if not is_instance_valid(_ebb):
		return
	var step: int = _ebb.get("_step")
	if step == Ebb.Step.BREATH:
		if _ebb_step != step:
			_fade_all()
		_hush = maxf(_hush, 0.2)
	elif step == Ebb.Step.BORN and _ebb_step != step:
		signature(&"first_breath")
	_ebb_step = step


## La rive : la pluie, la portée et le choix du petit.
func _follow_shore() -> void:
	var shore: Node = _game.get("_shore")
	if shore != null:
		_bank.want(Bank.SHORE)
	var brooding: bool = shore != null and shore.get("_brooding") == true
	if brooding and not _was_brooding:
		signature(&"brood")
	_was_brooding = brooding
	var chosen: bool = brooding and int(shore.get("_heir")) >= 0
	if chosen and not _was_chosen:
		signature(&"chosen")
	_was_chosen = chosen
	_follow_rain(shore.get("_ambience") if shore != null else null)


func _follow_rain(ambience: Node) -> void:
	var rain: float = ambience.get("_rain") if ambience != null else 0.0
	_sequencer.heavy_rain = rain > (RAIN_OFF if _sequencer.heavy_rain else RAIN_ON)


## Le danger du monde ouvert, avec sa mémoire. Mort, plus d'alarme : la phrase de mort va au bout.
func _follow_danger(delta: float) -> void:
	if _game._life.now.get("over", false):
		_alarm = 0
		_alarm_low = 0.0
		return
	var told: Variant = _game._sound.get("danger_level")
	var level: float = told if told is float else 0.0
	var now := int(level >= OPEN_ALARM.x) + int(level >= OPEN_ALARM.y)
	if now >= _alarm:
		if _alarm == 0 and now > 0:
			_fall_silent()
		_alarm = now
		_alarm_low = 0.0
		return
	_alarm_low += delta
	if _alarm_low >= (OPEN_ALARM_FALL_S.x if _alarm == 2 else OPEN_ALARM_FALL_S.y):
		if _alarm == 2:
			_fall_silent()
		_alarm -= 1
		_alarm_low = 0.0


## Tout s'éteint et l'horloge est neuve : la musique repart par du silence, sans le motif à la harpe
## que `sequencer.gd` ramène d'un coup après un danger. Ici, le monde revient d'abord.
func _fall_silent() -> void:
	_fade_all()
	var rain := _sequencer.heavy_rain
	_sequencer = Sequencer.new()
	_sequencer.heavy_rain = rain


## Fondu d'entrée, pause, et effacement sous un cri ou en danger.
func _mix(delta: float) -> void:
	var paused: bool
	if _open:
		paused = _game.get("paused") == true
	else:
		paused = _game.get("_ui").screen in [&"pause", &"options"]
	var goal := PAUSE_DB if paused else 0.0
	if _playing:
		var rate := Mixing.FADE_IN_DB_PER_S if _fading_in else 20.0
		_level = move_toward(_level, goal, delta * rate)
		_fading_in = _fading_in and _level < goal
	var calling := false
	for voice in _callers:
		calling = calling or voice.playing
	var alarm := _sequencer.wanted in ALARMS
	if calling or alarm or _duck != 0.0:
		_duck = _ducked(_duck, Buses.MUSIC_DUCK_DB, calling or alarm, delta)
	var near := _ease_calls(delta)
	# Deux raisons de reculer ne s'ajoutent pas : la plus forte l'emporte.
	if AudioServer.bus_count != _bus_count:
		_find_buses()
	var back := minf(_duck, Buses.MUSIC_DUCK_DB * near)
	AudioServer.set_bus_volume_db(_score_bus, SCORE_DB + _level + back)
	var voice := Buses.voice_duck_db
	if calling or voice != 0.0:
		voice = _ducked(voice, Buses.VOICE_DUCK_DB, calling, delta)
		Buses.voice_duck_db = voice
	_duck_shore(minf(voice, Buses.VOICE_DUCK_DB * near))


## Une bête du monde ouvert crie à `metres` du joueur (`herd_voices.gd`).
static func heard_call(kind: String, metres: float) -> void:
	var weight := 1.0 - smoothstep(CALL_M.x, CALL_M.y, metres)
	if kind not in URGENT_CALLS or weight < 0.05:
		return
	# Jamais moins profond que ce qui est déjà là : une salve ne fait ni marche ni pompage. Un cri
	# bien plus lointain que le précédent ne prolonge pas sa tenue.
	if weight >= 0.5 * call_env:
		_call_left = CALL_HOLD_S
	_call_depth = maxf(weight, call_env)


static func forget_calls() -> void:
	call_env = 0.0
	_call_depth = 0.0
	_call_left = 0.0


## Sans chef (monde ouvert en `--no-music`, pilotes) : le même effacement, écrit par celui qui
## porte l'ambiance. La partition suit si son bus existe.
static func duck_for_calls(delta: float) -> void:
	if _leading:
		return
	var near := _ease_calls(delta)
	if AudioServer.bus_count != _bus_count:
		_find_buses()
	if _score_bus != -1:
		AudioServer.set_bus_volume_db(_score_bus, SCORE_DB + Buses.MUSIC_DUCK_DB * near)
	_duck_shore(Buses.VOICE_DUCK_DB * near)


static func _ease_calls(delta: float) -> float:
	if Engine.get_process_frames() != _call_frame:
		_call_frame = Engine.get_process_frames()
		if call_env == 0.0 and _call_left <= 0.0:
			return 0.0
		_call_left = maxf(_call_left - delta, 0.0)
		var on := _call_left > 0.0
		call_env = _ducked(call_env, _call_depth, on, delta, Buses.DUCK_ATTACK_S, CALL_RELEASE_S)
	return call_env


## Un bus né entre-temps a pu décaler les autres.
static func _find_buses() -> void:
	_bus_count = AudioServer.bus_count
	_score_bus = AudioServer.get_bus_index(BUS)
	_shore_buses.clear()
	for bus in SHORE_BUSES:
		_shore_buses.append(AudioServer.get_bus_index(bus))


## Après `_find_buses`.
static func _duck_shore(db: float) -> void:
	for i in SHORE_BUSES.size():
		if _shore_buses[i] != -1:
			AudioServer.set_bus_volume_db(_shore_buses[i], SHORE_DB[i] + db)


static func _ducked(
	now: float,
	depth: float,
	on: bool,
	delta: float,
	attack := Buses.DUCK_ATTACK_S,
	release := Buses.DUCK_RELEASE_S
) -> float:
	var seconds := attack if on else release
	return move_toward(now, depth if on else 0.0, delta * absf(depth) / seconds)


## Dès que la musique joue, prépare en basse priorité les sons de l'ouverture.
func _warm() -> void:
	if _warmed or not _playing or _open:
		return
	_warmed = true
	var names: Array[String] = []
	names.assign(Opening.LAYERS.keys())
	for cue: Array in Opening.CUES:
		names.append(cue[1])
	AmbienceBank.prepare(names)


## L'Étiage mène toujours à la rive : ses notes et ses boucles se préparent pendant le passage.
func _warm_shore() -> void:
	_bank.want(Bank.SHORE)
	var names: Array[String] = []
	names.assign(WorldAmbience.LOOPS.keys())
	AmbienceBank.prepare(names)


## Les voix des créatures vont sur leur bus, et la musique les écoute. Et l'Étiage, quand il vient.
func _on_node_added(node: Node) -> void:
	if node.get_script() == Ebb:
		_ebb = node
		_ebb_step = Ebb.Step.SWIM
		_warm_shore()
	if node.get_script() == CreatureVoice:
		var voice: AudioStreamPlayer = node
		voice.bus = Buses.VOICE
		_callers.append(voice)
		voice.tree_exiting.connect(func() -> void: _callers.erase(voice), CONNECT_ONE_SHOT)


## Ne demande une scène à l'horloge que lorsque sa première mesure est rendue : au premier
## lancement, on attend en silence plutôt que d'entrer au milieu d'une phrase. Une scène que
## personne n'a préparée est demandée ici, et attendue entière.
func _ask(scene: StringName) -> void:
	if scene == _sequencer.wanted:
		return
	var names: Array[String]
	if scene in Bank.START:
		names = Bank.opening_names(scene, _sequencer.tier)
	else:
		_bank.want([scene])
		names = Bank.names_of(scene)
	if not _bank.has_all(names):
		return
	_sequencer.wanted = scene
	_playing = true


## La scène que le jeu demande à cet instant.
# gdlint: disable=max-returns
func _scene() -> StringName:
	if _open:
		return _open_scene()
	_place_trim = {}
	var screen: StringName = _game.get("_ui").screen
	var passage: CanvasItem = _game.get("_passage")
	var shore: Node = _game.get("_shore")
	var stage: Node = _game.get("_stage")
	var passing := passage != null and passage.visible
	if passing and not _was_passing and not _born:
		_hold = EMERGENCE_HOLD
		_transpose = 0
	if _was_passing and not passing:
		_born = false
	_was_passing = passing
	# Retour au titre : une signature en cours ne retient pas la musique du menu.
	if screen == &"home" and not _was_home:
		_fade_all()
		_hush = 0.0
		_born = false
	_was_home = screen == &"home"
	if _hush > 0.0:
		return &"silence"
	if _hold > 0.0 and screen != &"home":
		if shore == null or shore.get("now").get("mood", 0) < 3:
			return &"emergence"
	if passing:
		return &"silence" if _born else &"emergence"
	if shore != null:
		return _shore_scene(shore)
	_was_dawn = false
	if _world != null:
		return _cell_scene()
	return _front_scene(screen, stage)


## Avant la partie : titre, choix de lignée, globe, ouverture.
func _front_scene(screen: StringName, stage: Node) -> StringName:
	if stage != null and stage.get("cell_scene") != null:
		_follow_opening(stage.time)
		return &"silence"
	if stage != null and stage.has_signal("site_chosen"):
		_transpose = 0
		return &"globe"
	# Le titre, et tout ce qui s'ouvre par-dessus son monde de démonstration (choix de lignée).
	if screen == &"home" or stage != null:
		_transpose = 0
		return &"menu"
	return &"silence"


func _cell_scene() -> StringName:
	_place_trim = Buses.CELL_TRIM_DB
	var sound: Node = _game.get("_sound")
	if sound != null and sound.get("_root") != null:
		# La tonique change à chaque palier (décision 26) : la musique suit les sons accordés.
		_transpose = sound.get("_root")
	var me: Dictionary = _world.get("me")
	_sequencer.tier = me.get("tier", 0)
	var danger: float = _world.get("danger")
	_in_danger = danger > (CELL_DANGER_OFF if _in_danger else CELL_DANGER_ON)
	if _mourning > 0.0:
		return &"death"
	if _silent > 0.0:
		return &"silence"
	return &"danger" if _in_danger else &"germ"


func _shore_scene(shore: Node) -> StringName:
	_transpose = 0
	if shore.get("_brooding"):
		return &"silence"
	var now: Dictionary = shore.get("now")
	var player: Node = shore.get("player")
	if now.is_empty() or player == null or player.get("motor") == null:
		return &"silence"
	if shore.get("_finished"):
		if not shore.get("_won"):
			return &"death"
		if not _was_dawn:
			# L'aube : la créature chante les quatre notes, la signature les referme.
			_was_dawn = true
			player.cry("motif")
			_later.append([5.2, {"name": "sig_night"}])
		return &"dawn"
	_was_dawn = false
	var motor: RefCounted = player.motor
	var mood: int = now.get("mood", 0)
	if mood == 4:
		return &"charge"
	if mood == 3:
		return &"danger"
	if motor.under:
		return &"under"
	if motor.flying:
		return &"flight"
	var pace: float = motor.speed / maxf(motor.cruise_speed, 0.1)
	_sequencer.roam = pace > (0.45 if _sequencer.roam else 0.75)
	var hour: float = now.get("hour", 0.0)
	if now.get("sheltered", false) and hour >= DUSK_HOUR:
		return &"den"
	if hour >= NIGHT_HOUR:
		return &"night"
	return &"dusk" if hour >= DUSK_HOUR else &"day"


## Le monde ouvert : l'heure, l'abri et la mort (`_life.now`), l'eau (`player.motor`), la pluie.
## Un voyage éteint tout, une bête qui annonce aussi ; une charge laisse la scène de danger.
func _open_scene() -> StringName:
	if not _game.get("is_open"):
		_alarm = 0
		_fade_all()
		if _sequencer.scene != &"silence":
			_fall_silent()
			if _trace:
				print("MUSIC: %.1f s, silence for a journey" % (Time.get_ticks_msec() / 1000.0))
		return &"silence"
	var now: Dictionary = _game._life.now
	if now.get("over", false):
		return &"death"
	var under: bool = _game.player.motor.under
	if _alarm == 2 and not under:
		return &"open_alarm"
	# Plonger sous la charge : le battement s'arrête net, sans attendre la barre de mesure.
	if under and _sequencer.scene == &"open_alarm":
		_fall_silent()
	if _alarm > 0 or under or _sequencer.heavy_rain:
		return &"silence"
	var hour: float = now.get("hour", 0.0)
	if now.get("sheltered", false) and hour >= DUSK_HOUR:
		return &"open_den"
	if hour >= NIGHT_HOUR:
		return &"open_night"
	return &"open_dusk" if hour >= DUSK_HOUR else &"open_day"


func _follow_opening(time: float) -> void:
	for cue: Array in OPENING_CUES:
		# Un saut par-dessus un repère (ouverture raccourcie ou passée) ne le rejoue pas.
		if _opening >= 0.0 and _opening < cue[0] and time >= cue[0] and time - cue[0] < 0.5:
			for note: Dictionary in Motif.phrase("water", 0.0, -13.0, 0, 1.0, Motif.NOTES, cue[1]):
				_later.append([note.beat * Motif.BEAT, note])
	_opening = time


## S'abonne aux faits dès qu'un monde ou la Strate apparaît.
func _follow_events() -> void:
	var world: Node = _game.get("_world")
	if world != _world:
		_world = world
		if world != null:
			world.happened.connect(_on_event)
	if not _tracked:
		var progress: Node = _game.get("_progress")
		if progress != null and progress.get("tracker") != null:
			_tracked = true
			progress.tracker.unlocked.connect(_on_unlocked)


func _on_event(event: Dictionary) -> void:
	match int(event["type"]):
		DRAFTED:
			_sing({"name": "sig_organelle"})
		DIVIDED:
			_sing({"name": "sig_division"})
		TIER_UP:
			# Le passage de palier a son propre son : la musique s'efface.
			_silent = 3 * Motif.BAR_BEATS * Motif.BEAT
		DIED:
			_mourning = 3 * Motif.BAR_BEATS * Motif.BEAT


func _on_unlocked(_deposit: Dictionary) -> void:
	_sing({"name": "sig_deposit"})


## Une note de la partition, ou une signature (`name`).
func _sing(note: Dictionary) -> void:
	var short: bool = note.has("name")
	var name: String = note.name if short else Instruments.name_of(note.inst, note.midi, note.beats)
	var stream := _bank.fetch(name)
	if stream == null or _playback == null:
		if _trace:
			print("MUSIC: %s is not ready" % name)
		return
	var db: float = (Mixing.SIGNATURE_DB if short else note.db) + Mixing.MASTER_DB
	var kept: bool = short or note.get("keep", false)
	if short:
		db += _place_trim.get(&"signature", 0.0)
	elif not kept:
		var scene := _sequencer.scene
		db += Buses.SCENE_TRIM_DB.get(scene, 0.0) + _place_trim.get(scene, 0.0)
	var id := _playback.play_stream(
		stream, 0.0, db, pow(2.0, _transpose / 12.0), AudioServer.PLAYBACK_TYPE_DEFAULT, BUS
	)
	if id != AudioStreamPlaybackPolyphonic.INVALID_ID:
		if _trace:
			var told := [Time.get_ticks_msec() / 1000.0, name, db, stream.get_length()]
			print("MUSIC: %.1f s, %s at %.1f dB, %.1f s long" % told)
		if not _logged:
			_logged = true
			print("MUSIC: first note after %.2f s" % (Time.get_ticks_msec() / 1000.0))
		var cuttable: bool = not kept and note.inst != "skin"
		_voices.append(
			{"id": id, "db": db, "cuttable": cuttable, "fading": false, "left": stream.get_length()}
		)


func _fade(delta: float) -> void:
	for i in range(_voices.size() - 1, -1, -1):
		var voice := _voices[i]
		voice.left -= delta
		if voice.fading:
			voice.db -= Mixing.CUT_DB_PER_S * delta
			if _playback.is_stream_playing(voice.id):
				_playback.set_stream_volume(voice.id, voice.db)
				if voice.db < -60.0:
					_playback.stop_stream(voice.id)
		if voice.left <= 0.0 or voice.db < -60.0:
			_voices.remove_at(i)
