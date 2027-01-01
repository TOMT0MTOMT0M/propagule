extends RefCounted
## La touche « Mordre » dans le monde ouvert (spec 026, règles 18, 19 et 26) : un appui, une
## morsure. La règle dit si l'on peut (`WildSim.provoke`, `HerdSim.bite`) et ce que les dents ont
## fait (`bitten` d'`open_herds.gd`) ; ici, le geste (`open_jaws.gd`), ses sons, la caméra qui part
## avec le coup, et l'invite des premières fois. Aucune règle (`docs/systemes/mordre-et-manger.md`).
##
## À chaque image : `drive`, puis `lunge` et `jaws.show` autour de l'avance du corps, `jolt` après
## la caméra, `teach` après les bêtes. `_life` est `open_life.gd`.

const BiteSound := preload("res://audio/ambience/bite_sound.gd")
const Creature := preload("res://locomotion/creature.gd")
const OpenBodies := preload("res://world/open_bodies.gd")
const OpenJaws := preload("res://world/open_jaws.gd")
const Settings := preload("res://ui/settings.gd")

## Ce que les dents ont fait, comme le dit la règle (`open_herds.gd`, `bitten`).
enum { MISSED, SLIPPED, WOUNDED, KILLED, STRUGGLED }

## Devant le museau (m) : la bête que vise le geste et qui fait paraître l'invite, et jusqu'où
## l'invite reste. Pour l'écran seulement : la règle tranche au contact.
const AHEAD := 0.5
const STILL_AHEAD := 0.8
## Le joueur est encore auprès d'une morte à moins de tant de ses longueurs, en plus de ce qu'elle
## tient au sol. Pour la caméra seulement.
const BESIDE := 1.5
## Morsures qui portent avant que l'invite se taise, jusqu'à la fermeture du jeu.
const LEARNT := 3
## Force du son à l'arrêt ; à pleine allure, 1.
const AT_REST := 0.4

## Le coup de caméra, à son plein : avance, en part du bras, et plongée (degrés).
const FORTH := 0.08
const DIVE := 1.5
## Il part avec la tête et va le plus vite quand les dents arrivent (s) ; cette part faite, il
## avance encore, lentement, tant qu'elles cherchent.
const STRIKE := 0.10
const STRUCK := 0.8
const SEARCH := 0.20
## Les dents prennent : arrêt net, tenu, puis retour (s).
const HELD := 0.05
const BACK_HELD := 0.20
## Elles glissent : renvoyé d'un coup, un peu trop loin (en part du plein), puis en place (s).
const REBOUND := 0.2
const BACK_SLIPPED := 0.07
const SETTLED := 0.12
## Elles ratent : rien n'arrête, il revient mollement (s). Sans nouvelle de l'issue après `SILENT`,
## pareil.
const BACK_MISSED := 0.35
const SILENT := 0.45

var jaws := OpenJaws.new()

var _life: Node3D
## Une morsure attend son issue ; elle a manqué ; les dents se sont touchées.
var _biting := false
var _missed := false
var _shut := false
## Morsures qui ont porté.
var _landed := 0
## La pastille « Mordre » est à nous.
var _ours := false
## La bête que les dents visent, celle que la caméra montre, et la morte auprès de qui le joueur
## reste, du coup qui la tue à son départ ; -1 : aucune. `_faced` : le corps montré à cette image.
var _prey := -1
var _seen := -1
var _felled := -1
var _faced: Creature
## Le coup de caméra : secondes depuis l'appui (`INF` : aucun), l'issue (-1 : pas encore), secondes
## depuis elle, et où il en était.
var _kick := INF
var _outcome := -1
var _since := 0.0
var _reached := 0.0


func _init(life: Node3D) -> void:
	_life = life
	jaws.snapped.connect(_on_snapped)
	var herds: Node3D = life._world._herds
	if herds._sim != null and herds.has_signal("bitten"):
		herds.connect("bitten", _on_bitten)
	wear()


## Le corps du joueur est neuf, ou changé : sa gueule est donnée à la règle, avec sa vie.
func wear() -> void:
	var player: Creature = _life.player
	forget()
	jaws.open(player)
	var sim: RefCounted = _life._world._herds._sim
	# Un pont d'avant la carcasse : on vit sans mordre ni manger de chair.
	if sim == null or not sim.has_method("set_player_body"):
		return
	_life._sim.call("follow_herds", sim)
	if not sim.call("set_player_body", player.body):
		push_warning("OPEN LIFE: this body has no mouth for flesh")


func is_biting() -> bool:
	return jaws.is_biting()


## Mort, corps changé, voyage : l'issue attendue ne sonnera plus, et la caméra ne doit rien.
func forget() -> void:
	_expect(false)
	_kick = INF
	_prey = -1
	_seen = -1
	_felled = -1
	_faced = null


## Le corps que la caméra montre, à cette image seulement ; nul sans lui.
func faced() -> Creature:
	if not is_instance_valid(_faced):
		_faced = null
	var body := _faced
	_faced = null
	return body


## Une morte à manger, à portée : la vue la tient comme celle qu'il vient de tuer.
func stay_by(id: int) -> void:
	_felled = id


## Après la poussée du joueur, avant la bouche. Il garde ses pas.
func drive() -> void:
	_show_prey()
	if not Input.is_action_just_pressed("creature_bite"):
		return
	var world: Node3D = _life._world
	var herds: Node3D = world._herds
	if not world.hears("creature_bite") or jaws.is_biting() or not herds.can_bite():
		return
	# Dans cet ordre, dans la même image : la règle finit d'abord le répit, puis ouvre la gueule.
	if not _life._sim.call("provoke") or not herds.bite():
		return
	_life.leave_meal()
	_expect(true)
	_kick = 0.0
	_outcome = -1
	var player: Creature = _life.player
	world._sound.bites.lunge(BiteSound.PLAYER, player.motor.mass, player.rig.mouth_at)
	_prey = herds.nearest_ahead(AHEAD)
	jaws.bite(_toward(herds))


## La mâchoire mord, et la tête suit la bête qui bouge. Juste avant que le corps avance.
func lunge(delta: float) -> void:
	if jaws.is_biting() and _prey >= 0:
		jaws.track(_toward(_life._world._herds))
	jaws.follow(delta)


## Le coup, senti de derrière : à poser sur la caméra déjà placée, que rien ne relit ensuite.
## La plongée, elle, a déjà réglé sa ligne d'eau sur cette place : à mesure qu'elle prend la vue, le coup s'éteint.
func jolt(camera: Camera3D, delta: float) -> void:
	if _kick == INF:
		return
	_kick += delta
	if _outcome >= 0:
		_since += delta
	elif _kick >= SILENT:
		_settle(MISSED)
	var part := _part()
	if Settings.value("calm_shake"):
		return
	var share: float = _life._world._camera.dive_share()
	if share >= 1.0:
		return
	part *= 1.0 - share
	var turned := camera.global_basis
	var arm: float = _life._world._camera.reach
	camera.global_position -= turned.z.normalized() * part * FORTH * arm
	camera.global_rotate(turned.x.normalized(), -deg_to_rad(DIVE) * part)


## « Mordre », tant que ce n'est pas appris. `open_moves.gd` écrit la même pastille, et passe
## devant.
func teach() -> void:
	if _life._hud == null:
		return
	var moves: Node = _life._world._moves
	var other: String = moves.showing
	if not other.is_empty():
		_ours = false
		return
	if _can_teach():
		_ours = true
		_life._hud.coach("bite", moves._pad)
	elif _ours:
		_ours = false
		_life._hud.coach("", moves._pad)


func _can_teach() -> bool:
	var herds: Node3D = _life._world._herds
	if _landed >= LEARNT or herds._sim == null or not _may_bite():
		return false
	return _may_reach(herds, herds.nearest_ahead(STILL_AHEAD if _ours else AHEAD))


func _may_bite() -> bool:
	return _life._sim.has_method("may_bite") and _life._sim.call("may_bite")


## La règle dit si cette bête pourrait venir chercher le joueur là où il est : sinon il la manquera,
## et rien ne l'y invite. Un pont plus ancien n'en dit rien : oui. Faux sans bête.
func _may_reach(herds: Node3D, id: int) -> bool:
	if id < 0:
		return false
	if not herds._sim.has_method("can_reach"):
		return true
	var beast: RefCounted = herds._beasts.get(id)
	return beast != null and herds._sim.call("can_reach", beast.told["species"])


## Une bête devant la gueule : la caméra montre les deux corps (`open_bite_view.gd`) ; celle qui
## vient de mourir, tant qu'elle tombe, puis tant que le joueur reste auprès d'elle, qu'il marche ou
## non et que l'on propose « Manger » ou pas. Une vivante devant la gueule passe avant une gisante.
func _show_prey() -> void:
	var herds: Node3D = _life._world._herds
	_faced = null
	if herds._sim != null:
		_faced = _falling(herds)
		if _faced == null:
			_faced = _ahead(herds)
		if _faced == null:
			_faced = _beside(herds)
	if _faced != null:
		_life._world._camera.bite_view.watch_beast(_faced)


## Entre deux morsures la règle dit non un instant : il suffit alors que la bête soit encore là.
func _ahead(herds: Node3D) -> Creature:
	var kept := _seen >= 0
	if not (kept or _may_bite()):
		return null
	_seen = herds.nearest_ahead(STILL_AHEAD if kept else AHEAD)
	if not _may_reach(herds, _seen):
		_seen = -1
	return _body_of(herds, _seen)


func _falling(herds: Node3D) -> Creature:
	if _felled < 0:
		return null
	var body: Creature = herds.lying_body(_felled)
	if body == null:
		# Morte pour la règle, pas encore couchée à l'écran.
		body = _body_of(herds, _felled)
	if body == null:
		_felled = -1
	elif body.is_settled():
		return null
	return body


## Celle qui gît, tant que le joueur ne s'en est pas allé.
func _beside(herds: Node3D) -> Creature:
	if _felled < 0:
		return null
	var dead: Creature = herds.lying_body(_felled)
	if dead == null or not _is_near(dead):
		_felled = -1
		return null
	return dead


func _is_near(dead: Creature) -> bool:
	var player: Creature = _life.player
	var laid: Dictionary = dead.lying_frame()
	var front: float = laid.get("front", 0.0)
	var back: float = laid.get("back", 0.0)
	var far := BESIDE * player._length() + maxf(front, back)
	return player.motor.position.distance_to(dead.motor.position) <= far


func _body_of(herds: Node3D, id: int) -> Creature:
	var beast: RefCounted = herds._beasts.get(id)
	return beast.body if beast != null and is_instance_valid(beast.body) else null


## Le point du corps visé le plus proche du museau au repos, à sa vraie hauteur : le dos d'une bête
## basse, le flanc d'une haute. `INF` sans elle : tout droit.
func _toward(herds: Node3D) -> Vector3:
	var body := _body_of(herds, _prey)
	if body == null or body.rig.shown.is_empty():
		return Vector3.INF
	var from := jaws.muzzle()
	var plan := body.plan
	var found := Vector3.INF
	var least := INF
	var bones := Array(plan.trunk) + Array(plan.neck) + Array(OpenBodies.welded(plan)) + [plan.head]
	for i: int in bones:
		var bone := plan.bones[i]
		var pose := body.rig.shown[i]
		# Une pose porte l'orientation de repos de l'os.
		var tip := pose * (bone.rest.basis.inverse() * (bone.tail - bone.head))
		var near := Geometry3D.get_closest_point_to_segment(from, pose.origin, tip)
		var along := pose.origin.distance_to(near) / maxf(pose.origin.distance_to(tip), 0.001)
		var thick := lerpf(bone.radius_head, bone.radius_tail, along)
		var gap := near.distance_to(from) - thick
		if gap < least:
			least = gap
			found = near + near.direction_to(from) * thick
	return found


# --- L'issue ---


func _on_bitten(outcome: int, species: int, id: int) -> void:
	jaws.close()
	if outcome in [WOUNDED, KILLED, STRUGGLED]:
		_landed += 1
	if outcome == KILLED:
		_felled = id
	if not _biting:
		return
	_settle(outcome)
	if outcome == MISSED:
		_missed = true
		_clack()
		return
	_biting = false
	var player: Creature = _life.player
	var able := player.motor
	var struck: Dictionary = _life._beast(species)
	var force := clampf(able.speed / maxf(able.top_speed, 0.01), AT_REST, 1.0)
	_life._world._sound.bites.bite(
		BiteSound.OUTCOMES[outcome],
		BiteSound.PLAYER,
		id,
		able.mass,
		struck.get("mass_g", 0) / 1000.0,
		player.rig.mouth_at,
		force
	)


## Une morsure attend son issue, ou plus aucune.
func _expect(on: bool) -> void:
	_biting = on
	_missed = false
	_shut = false


func _on_snapped(_at: Vector3) -> void:
	_shut = _biting
	_clack()


## Le vide ne claque que quand les dents se touchent, et une fois : l'issue et le geste arrivent
## dans un ordre ou dans l'autre.
func _clack() -> void:
	if not (_missed and _shut):
		return
	_expect(false)
	var player: Creature = _life.player
	_life._world._sound.bites.bite(
		BiteSound.MISSED,
		BiteSound.PLAYER,
		BiteSound.NOBODY,
		player.motor.mass,
		0.0,
		player.rig.mouth_at
	)


# --- La caméra ---


func _settle(outcome: int) -> void:
	if _kick == INF or _outcome >= 0:
		return
	_reached = _going()
	_outcome = outcome
	_since = 0.0


## Tant que rien n'est dit : il part doucement, arrive vite, puis glisse encore.
func _going() -> float:
	var out := clampf(_kick / STRIKE, 0.0, 1.0)
	var search := clampf((_kick - STRIKE) / SEARCH, 0.0, 1.0)
	return STRUCK * out * out + (1.0 - STRUCK) * search


## Où en est le coup, de 0 à 1 ; un peu sous 0 quand les dents glissent.
func _part() -> float:
	if _outcome < 0:
		return _going()
	var part := 0.0
	var left := 0.0
	if _outcome == MISSED:
		part = _reached * (1.0 - smoothstep(0.0, BACK_MISSED, _since))
		left = BACK_MISSED - _since
	elif _outcome == SLIPPED:
		if _since < BACK_SLIPPED:
			part = lerpf(_reached, -REBOUND, _since / BACK_SLIPPED)
		else:
			part = -REBOUND * (1.0 - smoothstep(0.0, SETTLED, _since - BACK_SLIPPED))
		left = BACK_SLIPPED + SETTLED - _since
	else:
		part = _reached * (1.0 - smoothstep(0.0, BACK_HELD, _since - HELD))
		left = HELD + BACK_HELD - _since
	if left <= 0.0:
		_kick = INF
	return part
