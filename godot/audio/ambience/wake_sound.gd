extends Node
## Le sillage d'un corps qui file sous la surface vers la berge. Autonome : l'ajouter tôt (ses sons
## se calculent dans des fils), puis
##   start()              l'eau commence à se fendre
##   set_progress(t)      0 au large, 1 à la berge : le son s'approche
##   set_speed(v)         0..1, facultatif : des remous plus pressés
##   landfall()           le contact avec la terre, puis plus rien
##   stop()               fondu de sortie si la séquence est coupée

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")

const AIR := &"World"
## Son bus : passe-bas qui s'ouvre avec l'approche, puis le bus de l'air (volumes du joueur).
const WAKE := &"WorldWake"
const EDDIES := 4
const LANDS := 3
## Au large, puis à la berge : boucle (dB), remous (dB), coupure (Hz), attente entre remous (s).
const LOOP_DB := Vector2(-30.0, -24.0)
const EDDY_DB := Vector2(-33.0, -25.0)
const OPEN_HZ := Vector2(1300.0, 4200.0)
const EDDY_WAIT := Vector2(1.3, 0.45)
const LAND_DB := -20.0
## Part de l'attente entre remous retirée à pleine vitesse.
const HASTE := 0.5
## Vitesses des fondus : entrée, coupure, contact avec la terre.
const RISE := 2.0
const FADE := 3.0
const LAND_FADE := 9.0

var _bank := Bank.new()
var _filter: AudioEffectLowPassFilter
var _loop: AudioStreamPlayer
var _running := false
var _landing := false
var _progress := 0.0
var _speed := 0.5
var _next_eddy := 0.0
var _last_eddy := -1
var _fade := FADE


func _ready() -> void:
	Mix.bus(AIR)
	_filter = Mix.bus(WAKE)
	var index := AudioServer.get_bus_index(WAKE)
	AudioServer.set_bus_send(index, AIR)
	var names: Array[String] = ["wake_loop"]
	for i in EDDIES:
		names.append("wake_eddy_%d" % i)
	for i in LANDS:
		names.append("wake_land_%d" % i)
	_bank.start(names)


func _exit_tree() -> void:
	_bank.cancel()


## Vrai quand tous les sons sont calculés.
func is_ready() -> bool:
	return _bank.is_complete()


func start() -> void:
	_running = true
	_landing = false
	_progress = 0.0
	_next_eddy = 0.3


func set_progress(t: float) -> void:
	_progress = clampf(t, 0.0, 1.0)


func set_speed(v: float) -> void:
	_speed = clampf(v, 0.0, 1.0)


## Sans effet si le sillage ne court pas : le contact ne se joue qu'une fois.
func landfall() -> void:
	if not _running:
		return
	_running = false
	_fade = LAND_FADE
	# Le contact s'entend net, même si le filtre suivait encore le large.
	_filter.cutoff_hz = OPEN_HZ.y
	_landing = true
	Mix.shot(self, _bank.fetch("wake_land_%d" % (randi() % LANDS)), WAKE, LAND_DB)


func stop() -> void:
	_running = false
	_fade = FADE


func _process(delta: float) -> void:
	if not _landing:
		var hz := OPEN_HZ.x * pow(OPEN_HZ.y / OPEN_HZ.x, _progress)
		_filter.cutoff_hz = lerpf(_filter.cutoff_hz, hz, 1.0 - exp(-delta * 4.0))
	if _loop == null:
		var stream := _bank.fetch("wake_loop") if _running else null
		if stream == null:
			return
		_loop = Mix.loop(self, stream, WAKE)
	var goal := db_to_linear(lerpf(LOOP_DB.x, LOOP_DB.y, _progress)) if _running else 0.0
	Mix.glide(_loop, goal, delta, RISE if _running else _fade)
	_loop.pitch_scale = lerpf(0.94, 1.08, _progress)
	if not _running:
		if db_to_linear(_loop.volume_db) < 0.001:
			_loop.queue_free()
			_loop = null
		return
	_next_eddy -= delta
	if _next_eddy <= 0.0:
		_eddy()


func _eddy() -> void:
	var wait := lerpf(EDDY_WAIT.x, EDDY_WAIT.y, _progress) * (1.0 - HASTE * (_speed - 0.5))
	_next_eddy = wait * randf_range(0.7, 1.35)
	_last_eddy = (_last_eddy + 1 + randi() % (EDDIES - 1)) % EDDIES
	var db := lerpf(EDDY_DB.x, EDDY_DB.y, _progress)
	Mix.shot(self, _bank.fetch("wake_eddy_%d" % _last_eddy), WAKE, db, randf_range(0.9, 1.12))
