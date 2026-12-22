extends RefCounted
## La construction du corps dans l'écran de la Trame (spec 011) : à l'ouverture, le corps hérité se
## monte ; pendant « Inspirer » tenu, le corps composé. Rien ici ne fait attendre le joueur.

const Stage := preload("res://editor/trame_stage.gd")
const Sound := preload("res://audio/trame/trame_sound.gd")
const BodyBuild := preload("res://creature/build/body_build.gd")
## La construction commence là où des os se voient déjà.
const FROM := 0.14
## Durée de la construction à l'ouverture ; un appui l'abrège.
const INTRO := 2.6
## Au-delà, la construction d'ouverture est abandonnée.
const PATIENCE := 12.0
const SIGNALS: Array[StringName] = [
	&"stage_started", &"stage", &"stage_finished", &"bone_set", &"part_set"
]

## La construction d'ouverture joue.
var opening := false

var _stage: Stage
var _sound: Sound
var _begun := false
var _age := 0.0
## La construction finie reste à l'écran le temps que le corps vivant soit posé.
var _handing_over := false
var _growing := false
## Où la construction tenue s'est arrêtée : une reprise repart de là.
var _reached := 0.0
var _idle := 0.0


func _init(stage: Stage, sound: Sound) -> void:
	_stage = stage
	_sound = sound


func open(recipe: PackedByteArray) -> void:
	# L'ouverture se contente de l'ébauche : la première image du corps vient plus tôt.
	if not _stage.prepare_build(recipe, true):
		return
	opening = true
	_begun = false
	_age = 0.0
	_stage.hold_pose = true
	_stage.show_build(true)


## Le corps composé change : ce qui était commencé ne vaut plus.
func changed() -> void:
	_reached = 0.0
	_idle = 0.0


## Une image. `held` : « Inspirer » est tenu ; `recipe` : le corps composé.
func advance(delta: float, held: bool, recipe: PackedByteArray) -> void:
	if _handing_over and _stage.is_settled():
		_handing_over = false
		_stage.show_build(false)
	if opening:
		_play(delta)
	# La peau d'un corps resté à l'écran se calcule d'avance : « Inspirer » la trouve prête.
	var calm := not held and not opening and not _handing_over and _stage.is_settled()
	_idle = _idle + delta if calm else 0.0
	if _idle > 0.8:
		_stage.prepare_build(recipe)


func _play(delta: float) -> void:
	_age += delta
	var build := _stage.building
	if build == null or _age > PATIENCE:
		abridge()
		return
	if not build.is_ready():
		return
	if not _begun:
		_begun = true
		_start(build, INTRO, FROM)
		return
	build.advance(delta)
	if build.t >= 1.0:
		_end_opening()


## Finit la construction d'ouverture tout de suite.
func abridge() -> void:
	if not opening:
		return
	if _begun and _stage.building != null:
		_stage.building.seek(1.0)
		_end_opening()
		return
	opening = false
	_stage.hold_pose = false
	_stage.show_build(false)


func _end_opening() -> void:
	opening = false
	_stage.hold_pose = false
	_handing_over = true


## Pendant « Inspirer » tenu (`left` : secondes restantes), le corps composé se monte.
func inhale(delta: float, left: float, recipe: PackedByteArray) -> void:
	if _growing:
		_stage.building.advance(delta)
		return
	abridge()
	_handing_over = false
	if not _stage.prepare_build(recipe):
		return
	_stage.show_build(true)
	if _stage.building.is_ready() and left > 0.6:
		_growing = true
		_start(_stage.building, left, maxf(FROM, _reached))


## Relâché avant le bout : le corps vivant revient.
func release() -> void:
	if _growing:
		_growing = false
		var reached := _stage.building.t
		_reached = reached if reached < 0.9 else 0.0
	_stage.show_build(false)


## La sortie de l'eau : la construction tenue se termine.
func finish() -> void:
	if _growing:
		_stage.building.seek(1.0)


## Où une reprise repartirait, 0 à 1.
func reached() -> float:
	return _reached


func _start(build: BodyBuild, seconds: float, from: float) -> void:
	for event in SIGNALS:
		var heard := Callable(_sound, event)
		if build.is_connected(event, heard):
			build.disconnect(event, heard)
	build.seek(from)
	# Branché après le saut : le son ne prend pas ce saut pour un geste.
	for event in SIGNALS:
		build.connect(event, Callable(_sound, event))
	build.duration = seconds / maxf(1.0 - from, 0.05)
	build.rate = 1.0
