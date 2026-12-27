extends Node
## Voler et plonger dans le monde ouvert, avec les touches de la rive (`shore/shore_stage.gd`) et
## ses leçons : tenir « bondir » ouvre les voiles en l'air, puis bat, et remonte dans l'eau ; « se
## baisser » pique ou plonge ; relâcher tout, planer. Ce qu'un corps peut faire vient du pont ;
## aucune règle ici. Page : `docs/systemes/vivre-dans-le-monde.md`, « Voler et plonger ».

const Controls := preload("res://shore/controls.gd")
const Creature := preload("res://locomotion/creature.gd")
const Lines := preload("res://shore/shore_lines.gd")
const Stage := preload("res://shore/shore_stage.gd")

## Les leçons attendent ce moment après l'ouverture, comme sur la rive (s).
const FIRST := 5.0
## Une leçon qui n'a plus cours, sans que son geste soit fait, reste encore lisible ce temps-là (s).
const PAUSE := 1.2
## Leçon sans invite à elle : celle du geste qu'elle demande. À bout de souffle : relâcher.
const CHIPS := {"spent": "glide"}
## La pastille « Plonger » : air qu'il faut (le pont en demande 0,7), et eau sous les pieds (m).
const AIR := 0.72
const ROOM := 0.1
## Contre un versant, l'élan perd la moitié au choc, puis encore la moitié par tant de temps (s).
const SHOCK := 0.1
## Tenues pendant tant de secondes, battre et planer sont appris.
const LEARNT := 2.5
## Un versant plus raide emporte un corps posé dessus ; un appui se cherche sous la seconde
## (degrés).
const TOO_STEEP := 37.0
const GENTLE := 28.0
## Recherche d'un appui : pas entre deux cercles, et nombre de cercles.
const APART := 1.5
const RINGS := 50

## Leçon en cours, vide sinon, et combien de fois chacune a été vue ou dite ; pour la preuve aussi.
var showing := ""
var taught := {}

var _world: Node3D
## Le dernier appareil touché : les phrases nomment ses boutons.
var _pad := false
## Réglage « en vol, pousser en avant fait piquer » : pris une fois le manche revenu au centre.
var _leaning := false
var _lesson := ""
## La leçon en cours : depuis quand elle se voit ou se lit (s), sa phrase tant qu'elle attend son
## tour, puis la même une fois confiée à `open_life.gd` ; `_text` : la même, toujours.
var _age := 0.0
var _seen := false
var _words := ""
var _spoken := ""
var _text := ""
## `_told_until` de la dernière phrase affichée d'ici : elle se laisse remplacer, une autre non.
var _mine := -INF
var _since_shock := INF
var _flapped := 0.0
var _glided := 0.0
var _stooped := false
var _dived := false
## Le corps à l'image d'avant, pour ses sons.
var _was_air := false
var _was_flying := false
var _was_under := false
var _was_tuck := 0.0
var _was_beat := 0.0
var _was_pace := 0.0
var _was_sink := 0.0


func _init(world: Node3D) -> void:
	_world = world


func _input(event: InputEvent) -> void:
	var tilted := event is InputEventJoypadMotion and absf(event.axis_value) > 0.5
	if event is InputEventJoypadButton or tilted:
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false


# --- Les commandes ---


## Donne au corps ses ordres de vol, de plongée et de frein ; rend sa poussée dans le plan.
func steer(stick: Vector2, yaw: float) -> Vector2:
	var player: Creature = _world.player
	var able := player.motor
	var low := _held("creature_crouch")
	var carried := able.flying or able.swimming or able.under
	# Au sol, se tapir freine ; porté, il pique ou plonge, sans se cabrer.
	player.brake = low and not carried
	player.flap = can_act() and able.flight != "None" and _held("creature_jump")
	player.climb = 0.0
	if not can_act():
		return Vector2.ZERO
	# Sans retourner l'élan du décollage.
	if not able.flying or not Controls.option("invert_y_flight", false):
		_leaning = false
	elif absf(stick.y) < 0.2:
		_leaning = true
	var climb := float(_held("creature_jump")) - float(low and carried)
	player.climb = clampf(climb + (stick.y if _leaning else 0.0), -1.0, 1.0)
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(cos(yaw), -sin(yaw)) * stick.x
	# L'avant et l'arrière pilotent alors la hauteur : le corps garde son élan devant.
	return side + ahead * (stick.length() if _leaning else -stick.y)


## Un corps mort n'obéit plus : il plane, retombe ou flotte.
func can_act() -> bool:
	return not _world._life.now.get("over", false)


func _held(action: String) -> bool:
	return Input.get_action_strength(action) > Stage.PRESS


## Avant `advance` : en vol, le relief arrête le corps au lieu de le laisser entrer dedans. L'élan
## perdu suit le temps passé contre le versant, pas le nombre d'images.
func meet_ground(delta: float) -> void:
	var player: Creature = _world.player
	var able := player.motor
	_since_shock += delta
	if not able.flying:
		return
	var under: float = _world.land.ground.height(able.position.x, able.position.y)
	if able.height < under - 0.05:
		player.body.bump(pow(0.5, minf(_since_shock / SHOCK, 1.0)), under)
		_since_shock = 0.0


## Où reprendre une vie quittée en l'air ou sur un versant : la même place si le corps y tient ou y
## flotte, sinon la plus proche. Le sol doit être posé autour.
func foothold(at: Vector2) -> Vector2:
	var leg := maxf(_world.player.body.capabilities()["leg_length"], 0.5)
	if _bears(at, leg, TOO_STEEP):
		return at
	for ring in range(1, RINGS):
		for k in ring * 6:
			var spot := at + Vector2.from_angle(TAU * k / (ring * 6)) * ring * APART
			if _bears(spot, leg, GENTLE):
				return spot
	return at


func _bears(at: Vector2, leg: float, most: float) -> bool:
	var ground: Node3D = _world.land.ground
	var level := maxf(_world.land.water_level(at.y), _world._lakes.level_at(at))
	if level - ground.height(at.x, at.y) > leg:
		return true
	# Sous le corps, puis plus large : un ressaut ne retient pas sur un versant raide.
	for reach: float in [leg, leg * 3.0]:
		var rise := Vector2(
			ground.height(at.x + reach, at.y) - ground.height(at.x - reach, at.y),
			ground.height(at.x, at.y + reach) - ground.height(at.x, at.y - reach)
		)
		if rise.length() > 2.0 * reach * tan(deg_to_rad(most)):
			return false
	return true


# --- Les leçons et les sons ---


## Une image, après la vie.
func follow(delta: float) -> void:
	_voice()
	var life: Node3D = _world._life
	if life._sim == null or life.now.is_empty():
		return
	if life.peril:
		_hush()
	var due := _due(delta) if can_act() and not life.peril else ""
	_teach(delta, due)
	if not showing.is_empty() or due.is_empty() or due == _lesson:
		return
	if taught.get(due, 0) >= Lines.LINES[due]["times"]:
		return
	# Une action à portée passe avant toute leçon. Au sol, rien ne presse : le décollage s'apprend
	# quand plus rien d'autre n'est dit ni montré à manger.
	if life.offered() != 0:
		return
	if due in ["wings", "sail"] and (not _quiet() or _shows_food()):
		return
	# La touche paraît avec sa phrase, jamais à côté d'une phrase qui demande autre chose.
	if due == "dive" and (not _quiet() or life._mark.rescue):
		return
	# Sous l'eau l'air est compté : les mots de l'arrivée cèdent la place.
	if due == "under":
		life.unsay(life.first_words)
	showing = due
	_age = 0.0
	_seen = false
	_text = Lines.text(due, _pad)
	_words = _text
	life._hud.coach(CHIPS.get(due, due), _pad)


## La leçon en cours : sa phrase attend la fin de la précédente ; elle ne compte qu'une fois vue ou
## dite, et la suivante attend qu'elle soit finie.
func _teach(delta: float, due: String) -> void:
	if showing.is_empty():
		return
	var life: Node3D = _world._life
	var busy: bool = life.offered() != 0
	if _is_done(showing):
		_hush()
		return
	_retune()
	if due != showing and (busy or not _seen or _age >= PAUSE or not _fits(showing)):
		_hush()
		return
	if busy:
		# L'action a pris l'invite : la phrase se retire aussi, et se redira en entier.
		life.unsay(_text)
		_spoken = ""
		_words = _text
		_age = 0.0
		return
	life._hud.coach(CHIPS.get(showing, showing), _pad)
	if not _spoken.is_empty() and life._queue.is_empty():
		_mine = life._told_until
		_spoken = ""
		_age = 0.0
		_count()
	elif not _spoken.is_empty() and life._queue[0] != _spoken:
		# Une nouvelle est passée devant : la phrase reprend son tour.
		_words = _spoken
		_spoken = ""
	if not _words.is_empty() and _quiet():
		life._say_words(_words)
		_spoken = _words
		_words = ""
	if _chip_shows():
		_count()
	if _seen:
		_age += delta
	if _age >= Stage.LINE_SECONDS and _words.is_empty() and _spoken.is_empty():
		_hush()


## L'appareil en main a changé : la phrase nomme aussitôt ses touches, où qu'elle en soit.
func _retune() -> void:
	var words := Lines.text(showing, _pad)
	if words == _text:
		return
	var life: Node3D = _world._life
	var place: int = life._queue.find(_text)
	if place >= 0:
		life._queue[place] = words
	elif life._told == _text:
		life._told = words
		life._notice.say(&"notice", words)
	_words = words if _words == _text else _words
	_spoken = words if _spoken == _text else _spoken
	_text = words


func _count() -> void:
	if not _seen:
		_seen = true
		_lesson = showing
		taught[showing] = taught.get(showing, 0) + 1


func _hush() -> void:
	var life: Node3D = _world._life
	life.unsay(_text)
	showing = ""
	_words = ""
	_spoken = ""
	_text = ""
	if life._hud != null:
		life._hud.coach("", _pad)


## Le repère du moment mène à une plante.
func _shows_food() -> bool:
	var life: Node3D = _world._life
	return life._lead in [life.FIRST, life.EAT] and life._places.has(life._sought)


## Rien d'autre à lire : ni nouvelle en attente, ni phrase affichée, sauf une leçon finie.
func _quiet() -> bool:
	var life: Node3D = _world._life
	return life._queue.is_empty() and (life._time > life._told_until or life._told_until == _mine)


## La pastille cède la place à une action à portée, et l'affichage se retire à la mort.
func _chip_shows() -> bool:
	var life: Node3D = _world._life
	return life._hud.visible and life.offered() == 0


## Le geste de cette leçon est fait : elle s'en va aussitôt, phrase comprise.
func _is_done(lesson: String) -> bool:
	var able: Creature.Motor = _world.player.motor
	var done := {
		"wings": able.air == Creature.Motor.Air.FLIGHT,
		"sail": able.flying,
		"flap": _flapped >= LEARNT,
		"glide": _glided >= LEARNT,
		"stoop": _stooped,
		"dive": _dived,
		"under": not able.under,
	}
	return done.get(lesson, false)


## Ce corps, ici, peut encore faire le geste de cette leçon.
func _fits(lesson: String) -> bool:
	if not can_act():
		return false
	if lesson == "dive":
		return _can_dive()
	return lesson == "under" or _world.player.motor.flight != "None"


## Plus pied, et assez d'air : sinon le pont refuse la plongée.
func _can_dive() -> bool:
	var able: Creature.Motor = _world.player.motor
	var bed: float = _world.land.ground.height(able.position.x, able.position.y)
	return able.swimming and not able.winded and able.lungs > AIR and able.height > bed + ROOM


## Le geste qui servirait maintenant : `_coach` et `_first_flight` de la rive.
func _due(delta: float) -> String:
	var able: Creature.Motor = _world.player.motor
	var flies := able.flight in ["Flap", "Hover", "Burst"]
	# Des voiles sans muscle : elles planent, elles ne battent pas.
	var sails := able.flight == "Glide"
	if able.flying:
		_flapped += delta * float(able.flap > 0.5)
		_glided += delta * float(able.flap < 0.2 and able.tuck < 0.3)
		_stooped = _stooped or able.tuck > 0.5
	_dived = _dived or able.under
	if able.under:
		return "under"
	if able.swimming:
		return "dive" if not _dived and _can_dive() else ""
	if not (flies or sails) or _world._life.now["sheltered"]:
		return ""
	if able.flying:
		return _due_aloft(able, flies)
	return _first_flight(able, flies)


## Pas encore volé : le décollage, puis les ailes une fois en l'air.
func _first_flight(able: Creature.Motor, flies: bool) -> String:
	if _flapped > 0.0 or _glided > 0.0:
		return ""
	if able.air == Creature.Motor.Air.FLIGHT:
		return "flap" if flies else "sail"
	if _world._life._time <= FIRST:
		return ""
	return "wings" if flies else "sail"


func _due_aloft(able: Creature.Motor, flies: bool) -> String:
	if able.breath < 0.25:
		return "spent"
	if flies and _flapped < LEARNT:
		return "flap"
	if _glided < LEARNT:
		return "glide"
	return "stoop" if not _stooped and able.altitude > 5.0 else ""


## Ceux de la rive : battements, toile qui claque, plané, surface passée, retombée.
func _voice() -> void:
	var able: Creature.Motor = _world.player.motor
	var ambience: Node = _world._sound.ambience()
	var in_air := able.air == Creature.Motor.Air.FLIGHT
	if able.under != _was_under:
		_world._sound.dive(able.under, maxf(_was_pace, absf(able.rise)))
		ambience.set_submerged(1.0 if able.under else 0.0)
	elif _was_air and not in_air and able.swimming:
		# `water_touch.gd`, s'il est là, joue déjà cette entrée.
		if _world._sound.water == null:
			var force := clampf(_was_pace / 5.0, 0.1, 1.0)
			ambience.footstep("eau", able.mass * (1.0 + 3.0 * force))
	elif _was_air and not in_air:
		ambience.land(able.mass, _was_sink)
	var pulled_out := able.flying and _was_tuck > 0.5 and able.tuck <= 0.5
	if able.flying and not _was_flying or pulled_out:
		ambience.wing(&"snap", clampf(able.airspeed / 12.0, 0.3, 1.0))
	elif able.flying and able.flap > 0.3 and floori(able.beat) > floori(_was_beat):
		ambience.wing(&"beat", able.flap)
	var gliding := able.flying and able.flap < 0.2 and able.tuck < 0.3
	if gliding or _was_flying:
		ambience.set_glide(clampf(able.airspeed / 12.0, 0.2, 1.0) if gliding else 0.0)
	_was_air = in_air
	_was_flying = able.flying
	_was_under = able.under
	_was_tuck = able.tuck
	_was_beat = able.beat
	_was_pace = Vector2(able.speed, able.rise).length()
	_was_sink = maxf(-able.rise, 0.0)


## Le corps est reposé ailleurs, changé ou quitté par le vol libre : ni plané ni eau ne sonnent
## encore, et sa leçon s'en va.
func settle() -> void:
	_hush()
	_since_shock = INF
	_was_air = false
	_was_flying = false
	_was_under = false
	_world._sound.ambience().set_glide(0.0)
	_world._sound.ambience().set_submerged(0.0)
