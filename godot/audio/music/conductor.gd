extends Node
## Branche la musique sur le jeu sans que le jeu la connaisse : un seul ajout dans `game.gd`
## (`add_child(Conductor.new(self))`). Ce nœud lit l'état affiché (écran, ouverture, cellule, rive)
## et ne le modifie pas ; il choisit la scène, l'horloge (`sequencer.gd`) fait le reste.

const Bank := preload("res://audio/music/music_bank.gd")
const Instruments := preload("res://audio/music/instruments.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Mixing := preload("res://audio/music/mixing.gd")
const Motif := preload("res://audio/music/motif.gd")
const Sequencer := preload("res://audio/music/sequencer.gd")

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
const PAUSE_DB := -8.0

var _game: Node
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
var _was_passing := false
var _was_dawn := false
var _transpose := 0
var _tracked := false


func _init(game: Node) -> void:
	_game = game


func _ready() -> void:
	Mix.bus(BUS)
	var player := AudioStreamPlayer.new()
	var polyphonic := AudioStreamPolyphonic.new()
	polyphonic.polyphony = VOICES
	player.stream = polyphonic
	player.bus = BUS
	add_child(player)
	player.play()
	_playback = player.get_stream_playback()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), Mixing.FADE_FROM_DB)
	_bank.start()


func _exit_tree() -> void:
	_playback = null
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
	_bank.cancel()


func _process(delta: float) -> void:
	_bank.pump()
	_follow_events()
	_silent = maxf(_silent - delta, 0.0)
	_mourning = maxf(_mourning - delta, 0.0)
	_hold = maxf(_hold - delta, 0.0)
	_ask(_scene())
	if _playing:
		var step := _sequencer.advance(delta)
		if step.cut:
			for voice in _voices:
				voice.fading = voice.cuttable
		for note: Dictionary in step.notes:
			_sing(note)
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= delta
		if _later[i][0] <= 0.0:
			_sing(_later[i][1])
			_later.remove_at(i)
	_fade(delta)
	var paused: bool = _game.get("_ui").screen in [&"pause", &"options"]
	var bus := AudioServer.get_bus_index(BUS)
	var goal := PAUSE_DB if paused else 0.0
	var rate := Mixing.FADE_IN_DB_PER_S if _fading_in else 20.0
	if _playing:
		var db := move_toward(AudioServer.get_bus_volume_db(bus), goal, delta * rate)
		AudioServer.set_bus_volume_db(bus, db)
		_fading_in = _fading_in and db < goal


## Ne demande une scène à l'horloge que lorsque sa première mesure est rendue : au premier
## lancement, on attend en silence plutôt que d'entrer au milieu d'une phrase.
func _ask(scene: StringName) -> void:
	if scene == _sequencer.wanted or not _bank.has_all(Bank.opening_names(scene, _sequencer.tier)):
		return
	_sequencer.wanted = scene
	_playing = true


## La scène que le jeu demande à cet instant.
func _scene() -> StringName:
	var screen: StringName = _game.get("_ui").screen
	var passage: CanvasItem = _game.get("_passage")
	var shore: Node = _game.get("_shore")
	var stage: Node = _game.get("_stage")
	var passing := passage != null and passage.visible
	if passing and not _was_passing:
		_hold = EMERGENCE_HOLD
		_transpose = 0
	_was_passing = passing
	if _hold > 0.0 and screen != &"home":
		if shore == null or shore.get("now").get("mood", 0) < 3:
			return &"emergence"
	if passing:
		return &"emergence"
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
	var signature: bool = note.has("name")
	var name: String = (
		note.name if signature else Instruments.name_of(note.inst, note.midi, note.beats)
	)
	var stream := _bank.fetch(name)
	if stream == null or _playback == null:
		return
	var db: float = (Mixing.SIGNATURE_DB if signature else note.db) + Mixing.MASTER_DB
	var id := _playback.play_stream(
		stream, 0.0, db, pow(2.0, _transpose / 12.0), AudioServer.PLAYBACK_TYPE_DEFAULT, BUS
	)
	if id != AudioStreamPlaybackPolyphonic.INVALID_ID:
		if not _logged:
			_logged = true
			print("MUSIC: first note after %.2f s" % (Time.get_ticks_msec() / 1000.0))
		var cuttable: bool = not signature and note.inst != "skin"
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
