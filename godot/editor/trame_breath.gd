extends RefCounted
## La construction du corps dans l'écran de la Trame (spec 011), au fil des temps : les os seuls
## (l'étape « os » de `BodyBuild`, figée), la chair et la peau qui se referment dessus, puis le
## corps vivant. « Retour » rembobine. Rien ici ne fait attendre le joueur.

const Membrane := preload("res://ui/membrane.gd")
const Stage := preload("res://editor/trame_stage.gd")
const Sound := preload("res://audio/trame/trame_sound.gd")
const BodyBuild := preload("res://creature/build/body_build.gd")
## La construction commence là où des os se voient déjà.
const FROM := 0.14
## La fin de l'étape des os (`BodyBuild.EDGES[1]`) : os montés, pas encore de chair.
const BONES := 0.30
## Le corps fini.
const WHOLE := 1.0
const BONES_SECONDS := 1.2
const FLESH_SECONDS := 2.4
const BACK_SECONDS := 0.9
## Le joueur ne choisit plus depuis ce temps : la peau de ce corps commence à pousser.
const CALM := 0.3
## Au-delà, une construction qui ne vient pas est abandonnée.
const PATIENCE := 12.0
const SIGNALS: Array[StringName] = [
	&"stage_started", &"stage", &"stage_finished", &"bone_set", &"part_set"
]

## La construction bouge, ou attend sa peau pour bouger.
var opening := false

var _stage: Stage
var _sound: Sound
## Où va la construction (`BONES`, `WHOLE`) ; -1 : le corps vivant.
var _goal := -1.0
## D'où elle part ; -1 : de là où elle est.
var _from := -1.0
var _seconds := 0.0
var _begun := false
var _age := 0.0
## Depuis le dernier choix d'os.
var _quiet := 0.0
## La construction finie reste à l'écran le temps que le corps vivant soit posé.
var _handing_over := false


func _init(stage: Stage, sound: Sound) -> void:
	_stage = stage
	_sound = sound


## Temps 1 : les os. `first` : ils se montent sous les yeux du joueur ; sinon on rembobine
## depuis le corps fini.
func to_bones(recipe: PackedByteArray, first := false) -> void:
	_handing_over = false
	if first:
		_aim(recipe, BONES, FROM, BONES_SECONDS)
	elif _stage.has_bones_of(recipe):
		_aim(recipe, BONES, -1.0, BACK_SECONDS)
	else:
		change_bones(recipe)


## Un autre squelette, au temps des os : il paraît dans l'image, sa construction suit au calme.
func change_bones(recipe: PackedByteArray) -> void:
	_handing_over = false
	_goal = BONES
	_from = BONES
	_seconds = 0.0
	_begun = true
	_quiet = 0.0
	opening = false
	_stage.hold_pose = true
	_stage.bare = true
	_stage.show_bones(recipe)
	_stage.show_build(true)


## Temps 2 : la chair et la peau se referment sur les os (aussi « Revoir la construction »).
func to_flesh(recipe: PackedByteArray) -> void:
	_handing_over = false
	_aim(recipe, WHOLE, BONES, FLESH_SECONDS)


## Une autre chair, au temps de la chair : l'ancien corps reste, vivant, jusqu'au nouveau. Si sa
## peau est déjà prête, on l'échange tout de suite ; sinon une ébauche tient la place.
func change_flesh(recipe: PackedByteArray) -> void:
	if _stage.has_body(recipe):
		# Rien à construire : le corps vivant neuf prendra la place de l'ancien.
		if _goal < 0.0:
			_goal = WHOLE
		to_living()
		return
	_handing_over = false
	_aim(recipe, WHOLE, WHOLE, 0.0, false)


## Le corps vivant.
func to_living() -> void:
	if _goal < 0.0:
		return
	_goal = -1.0
	opening = false
	_stage.hold_pose = false
	_stage.bare = false
	_handing_over = true


## Une image ; `recipe` : le corps composé.
func advance(delta: float, recipe: PackedByteArray) -> void:
	if _handing_over and _stage.is_settled():
		_handing_over = false
		_stage.show_build(false)
	if _goal < 0.0:
		return
	var ready := _ready_for(recipe)
	if _goal < WHOLE and not opening:
		# La peau pousse dans son fil, mais ne se monte qu'au temps de la chair : la monter fige
		# l'image, et le joueur est en train de choisir.
		_quiet += delta
		if _quiet >= CALM:
			_stage.refresh_build(recipe, false)
	if not opening:
		return
	if not ready:
		_age += delta
		if _age > PATIENCE:
			to_living()
		return
	var build := _stage.building
	if not _begun:
		_start(build)
	else:
		build.advance(delta)
	if (build.rate > 0.0 and build.t >= _goal) or (build.rate < 0.0 and build.t <= _goal):
		_arrive()


## Finit tout de suite le mouvement en cours.
func abridge() -> void:
	if not opening:
		return
	var build := _stage.building
	if build != null and build.is_ready():
		if not _begun:
			_start(build)
		_arrive()
	elif _goal >= WHOLE:
		to_living()
	else:
		# Les os ne sont pas encore là : ils paraîtront montés.
		_from = BONES
		_seconds = 0.0


## `shown` : la construction qui est là paraît tout de suite, sans attendre d'être à jour.
func _aim(recipe: PackedByteArray, goal: float, from: float, seconds: float, shown := true) -> void:
	_goal = goal
	_from = from
	_seconds = 0.0 if Membrane.reduced else seconds
	_begun = false
	_age = 0.0
	_quiet = 0.0
	opening = true
	_stage.hold_pose = true
	# Tant que les os ne sont pas là, on ne montre pas le corps fini à leur place.
	_stage.bare = goal < WHOLE
	_ready_for(recipe)
	if shown:
		_stage.show_build(true)


## Vrai quand la construction à montrer est prête. Les os ne changent pas avec la bouche ou les
## yeux : pour eux, celle qui est là suffit.
func _ready_for(recipe: PackedByteArray) -> bool:
	var build := _stage.building
	if build != null and _goal < WHOLE:
		return build.is_ready()
	return _stage.refresh_build(recipe)


func _arrive() -> void:
	_stage.building.seek(_goal)
	opening = false
	_stage.hold_pose = false
	if _goal >= WHOLE:
		to_living()


func _start(build: BodyBuild) -> void:
	_begun = true
	_stage.show_build(true)
	for event in SIGNALS:
		var heard := Callable(_sound, event)
		if build.is_connected(event, heard):
			build.disconnect(event, heard)
	var from := build.t if _from < 0.0 else _from
	build.seek(from)
	var way := _goal - from
	# Branché après le saut : le son ne prend pas ce saut pour un geste.
	if way >= 0.0:
		for event in SIGNALS:
			build.connect(event, Callable(_sound, event))
	build.duration = maxf(_seconds, 0.01) / maxf(absf(way), 0.05)
	build.rate = -1.0 if way < 0.0 else 1.0
	if _seconds <= 0.0 or is_zero_approx(way):
		build.seek(_goal)
