extends Node3D
## Survivre dans le monde ouvert : ce nœud réunit la règle (`WildSim`, en Rust), l'affichage, les
## gestes, les plantes, le gîte, l'heure et la mort. Aucune règle ici
## (`docs/systemes/vivre-dans-le-monde.md`). Sans `WildSim`, il ne fait rien et le monde reste celui
## d'avant.
##
## `ShoreFeeding` (la bouche de la rive) lit ce nœud comme il lit la rive : `player`, `land`, `now`,
## `state`, `solids`, `_mounds`, `_ambience`, `_contact`, `_time`, `_say`.
##
## `--life=<dossier>` : pilote de preuve (`open_life_proof.gd`).

## Chaque événement de la règle, tel quel : la Strate les compte (`open_strate.gd`).
signal happened(event: Dictionary)

const Bindings := preload("res://ui/bindings.gd")
const Chips := preload("res://game/chips.gd")
const Creature := preload("res://locomotion/creature.gd")
const Den := preload("res://shore/den.gd")
const Fonts := preload("res://ui/fonts.gd")
const HerdStance := preload("res://world/herd_stance.gd")
const Mounds := preload("res://shore/shore_mounds.gd")
const OpenBite := preload("res://world/open_bite.gd")
const OpenDen := preload("res://world/open_den.gd")
const OpenEvening := preload("res://world/open_evening.gd")
const OpenFlesh := preload("res://world/open_flesh.gd")
const OpenMark := preload("res://world/open_mark.gd")
const OpenTable := preload("res://world/open_table.gd")
const ShoreHud := preload("res://shore/shore_hud.gd")
const Stage := preload("res://shore/shore_stage.gd")
const Undergrowth := preload("res://landscape/undergrowth.gd")
const Veil := preload("res://game/death_veil.gd")

const THEME := preload("res://ui/membrane_theme.tres")
const Proof := preload("res://world/open_life_proof.gd")
## Une sauvegarde dont la vie ne se lit plus est gardée à côté, sous ce nom.
const SPOILED := ".abimee"
## Une vie d'une autre planète (`_on_this_planet`), ou sans place qui vaille (`_check_place`).
const MOVED := "Le monde a changé : tu repars de ton lieu de naissance."
const ASTRAY := "On ne sait plus où tu étais : tu repars de ton lieu de naissance."
## Le gîte gardé n'est nulle part (`den_lost` de `WildSim`) : la vie, elle, reprend où elle était.
const DEN_LOST := "Ton gîte était introuvable : tu retrouves celui de ta naissance."
const DESIGN_HEIGHT := 1080.0
## Rayon où les plantes existent, et au-delà duquel on les rend (m).
const SEEN := 90.0
const LOST := 130.0
## Plantes toutes semées à cette distance avant d'ouvrir (m).
const LAID := 45.0
## On ouvre sans les plantes qui manquent si aucune n'arrive pendant tant de temps (ms).
const PATIENCE := 5000
const ROOTS := 5
const FORMS := ["berry", "shoot", "cap"]
const SHAPES := 3
## Sous cette part, la soif montre l'eau.
const DRY := 0.45
## Sous cette part, l'eau se cherche chaque seconde : le repère est prêt avant d'être montré.
const THIRSTY := 0.5
## Ce que le repère montre jusqu'à ce que ce soit fait (`_lead`) : à la naissance, ce qui se mange
## ou se boit le plus près ; à la reprise, ce qui manque.
const FIRST := &"first"
const EAT := &"eat"
const DRINK := &"drink"
## Le but de ce repère (`_sought`) quand ce n'est pas le numéro d'une plante.
const NOTHING := -2
const WATER := -1
## Il ne change de but que pour un autre bien plus proche : tant de fois, et tant de mètres.
const STEADY := 1.5
const STEADY_ROOM := 10.0
## L'eau que la bouche atteint (`now.water`), et jusqu'où l'eau douce se cherche (m).
const FRESH := 1
const FAR_SPRING := 4000.0
## Au-dessus de cette part, on ne rappelle ni de manger ni de boire.
const PLENTY := 0.7
const REST := 3
## `now.home` : le gîte est trop loin pour ce soir (`docs/specs/050-la-nuit-loin-du-gite.md`).
const TOO_FAR := 2
## À l'arrêt depuis tant de temps, la halte se propose : l'invite ne clignote pas au pas près (s).
const HALT := 0.4
## Le manche poussé se dit encore pendant un pas de la règle, et un peu plus (s). La nuit, les
## images de rattrapage ne le lisent pas : sans ce reste, le pas pourrait toujours tomber sur elles.
const PUSHED := 0.05
const FOOD := "À manger"
const HOME := "Gîte"
const SPRING := "Eau"
const SPARED := " Pour cette fois, tu te relèves."
## Une phrase reste le temps de la lire : tant par lettre, et jamais moins (s).
const PER_LETTER := 0.14
const TOLD := 7.0
## Durée minimale d'une phrase quand une autre attend (s).
const LEAST := 2.0
## Allure tapie, en part de la marche ; attente avant de pouvoir se relever (s).
const LOW_PACE := 0.6
const FALLEN := 1.6
## Un corps reposé ailleurs touche le sol : pendant ce temps, ce choc n'est pas une chute (s).
const SETTLING := 1.5
## Un arbre à moins de tant met à couvert (m) : ni pluie ni soleil, et moins froid.
const SHADE := 2.4
const CAUSES := [
	"Une chasseuse t'a rattrapée.",
	"La faim t'a emportée. Des plantes poussent partout où le sol est vivant.",
	"La soif t'a emportée. Le repère « Eau » mène à la plus proche.",
	"Le froid t'a emportée. Un gîte garde la chaleur jusqu'à l'aube.",
	"À bout de souffle, tu as coulé.",
	"Une bête t'a prise au bord de l'eau.",
	"Une bête est tombée du ciel.",
	"La chute était trop haute pour ce corps.",
	"La chaleur t'a emportée. L'ombre et l'eau rafraîchissent.",
	"La maladie t'a emportée. Les pousses et le repos la soignent.",
	"Une bête t'a tuée.",
]


## Ce que la bouche demande au paysage de la rive, répondu avec les lacs du monde ouvert.
class Scene:
	extends Node3D

	var ground: Node3D
	var trail: Node
	var _land: Node3D
	var _lakes: Node3D

	func _init(land: Node3D, lakes: Node3D) -> void:
		_land = land
		_lakes = lakes
		ground = land.ground
		trail = land.trail

	func level_at(at: Vector2) -> float:
		return maxf(_land.water_level(at.y), _lakes.level_at(at))

	func depth_at(at: Vector2) -> float:
		return maxf(level_at(at) - ground.height(at.x, at.y), 0.0)


## Rien à déterrer, à noter ni à contourner pour l'instant : les appels de la rive sans effet.
class Idle:
	var held := false

	func tuber() -> Vector3:
		return Vector3.INF

	func bitten() -> void:
		pass

	func chewed(_part: float) -> void:
		pass

	func gone() -> void:
		pass

	func note(_what: StringName, _value: float) -> void:
		pass

	func blocks(_body: Creature, _spot: Vector2) -> bool:
		return false


## L'herbe absente (`--no-grass`) n'a pas de liste de matières vivantes.
class Bare:
	extends Node3D
	var living: Array[ShaderMaterial] = []


var player: Creature
var land: Scene
## Dernier état rendu par la règle ; vide sans partie.
var now := {}
var state := {}
var options := {}
var solids := Idle.new()
## Touche tenue par le pilote de preuve.
var held := false
## Sous un couvert, comme la règle vient de l'entendre.
var shaded := false
## Codes des événements déjà vus, pour la preuve.
var heard := {}
## Appelé à chaque image avec la place et le couvert dits à la règle, pour la preuve.
var witness := Callable()
## La phrase de l'arrivée, qu'une leçon pressée retire.
var first_words := ""
## Il se noie, et la noyade monte : le panneau est seul à parler (`open_mark.gd`).
var sinking := false
## Le panneau de noyade est là, souffle qui revient compris : lui seul demande un geste.
var peril := false
## Au moins une bête menace, charge ou chasse ; la même sans la menace. Dit à la règle à chaque
## image.
var threatened := false
var chased := false

var _mounds := Idle.new()
var _contact := Idle.new()
var _ambience: Node
var _time := 0.0
var _world: Node3D
var _sim: RefCounted
var _place := {}
## Le but du repère (mm).
var _goal := Vector2i.MAX
var _den: OpenDen
var _site := {}
var _table: OpenTable
## Manger une carcasse, et mordre ; nuls tant que la vie n'est pas ouverte.
var _flesh: OpenFlesh
var _bite: OpenBite
var _layer := CanvasLayer.new()
var _root := Control.new()
var _hud: Stage.KeyHud
var _invite := OpenEvening.Invite.new([&"act"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
## Jusque-là, la halte tout juste proposée ne s'affiche pas.
var _halt_at := 0.0
## La dernière fois que le joueur a poussé le manche, même couché.
var _pushed_at := -INF
var _notice := Chips.new([&"notice"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _veil := Veil.new()
var _told_until := 0.0
var _queue: Array[String] = []
var _mark: OpenMark
var _evening: OpenEvening
var _told := ""
## Phrase -> l'heure où elle a fini de se lire, écrite par `_show` seule : coupée ne compte pas.
var _read := {}
var _cut := false
## La phrase qui nomme la touche d'action, et l'action proposée alors.
var _key_words := ""
var _key_act := 0
## Numéro de carré -> ses plantes ; numéro de plante -> nœud dessiné, et place dans le monde (mm).
var _squares := {}
var _wanted := PackedInt32Array()
var _plants := {}
var _places := {}
var _kinds := {}
var _meshes := {}
var _skins := {}
var _since_look := INF
var _water := Vector2i.ZERO
var _water_gap := INF
var _water_sought := false
## Une recherche court sur le fil du pont ; d'ici sa réponse, le repère garde son but.
var _seeking := false
## Le repère du moment (`FIRST`, `EAT`, `DRINK` ou rien), et son but : une plante, `WATER` ou
## `NOTHING`.
var _lead := &""
## Il est déjà passé une fois à l'autre besoin.
var _chained := false
var _sought := NOTHING
## La première phrase attend l'état de la règle ; `_newborn` : une vie neuve ; `_back` : un retour.
var _opening := false
var _newborn := false
var _back := ""
var _dead_since := -1.0
## À dire sous le voile à une vie morte pendant que le monde changeait.
var _news := ""
var _rising := false
var _settled_at := SETTLING
## L'eau dite à la règle à la dernière image (m), voir `water_kept`.
var _stood_in := 0.0


## `home` : le lieu de naissance (mm) ; `kept` : la vie sauvée, en base64, ou vide.
func open(world: Node3D, home: Vector2i, kept: String) -> void:
	if world.country == null or not ClassDB.class_exists("WildSim"):
		push_warning("OPEN LIFE: the bridge has no country or no life, nothing to survive")
		return
	_world = world
	options = world.options
	player = world.player
	var source: RefCounted = world.land.ground.source
	var sim: RefCounted = ClassDB.instantiate("WildSim")
	_site = sim.call("den_site", source, home)
	_place = _body_told(world.get("build"))
	var bytes := Marshalls.base64_to_raw(kept) if not kept.is_empty() else PackedByteArray()
	# Une seule fois : la vie relue ensuite est déjà de cette planète.
	var moved: bool = world._moved > 0 and not bytes.is_empty()
	var place := _place.merged({"moved": moved})
	var sound: bool = sim.call("open", source, world.country, place, bytes)
	if not sim.call("is_open"):
		push_warning("OPEN LIFE: the life did not open, nothing to survive")
		return
	if not kept.is_empty() and (not sound or bytes.is_empty()):
		# Une vie illisible gardée plus tôt n'est jamais recouverte.
		world.spare_spoiled("life", "a new one begins")
	# Un pont d'avant le 01/01/2027 ne sait pas le dire. Comme pour une place (`_check_place`),
	# l'ancien fichier est copié avant la première écriture.
	var den_lost: bool = sim.has_method("den_lost") and sim.call("den_lost")
	world._crowded = world._crowded or den_lost
	_sim = sim
	land = Scene.new(world.land, world._lakes)
	add_child(land)
	_ambience = world._sound.ambience()
	_table = OpenTable.new(self)
	_flesh = OpenFlesh.new(self)
	_bite = OpenBite.new(self)
	_den = OpenDen.new(world.land, world._den)
	add_child(_den)
	_grow_forms()
	_show_layer()
	now = _sim.call("state")
	await _sow_around()
	_raise_den()
	world._light.runs = true
	_hud.day = _sim.call("day")
	_opening = true
	_newborn = bytes.is_empty() or not sound
	if _newborn:
		_lead = FIRST
		_aim()
		_evening.turn_to_lead()
	if options.has("life"):
		add_child(Proof.new(self, options["life"]))
	print("OPEN LIFE: open, day %d, den at %s" % [_sim.call("day"), _sim.call("den")])
	if moved and sound:
		_back = ASTRAY if world._moved == world.planet() else MOVED
		_news = _back if now["over"] else ""
		print("OPEN LIFE: back to its birthplace, from planet %d" % world._moved)
	elif den_lost:
		_back = DEN_LOST
		_news = _back if now["over"] else ""


## Ce que la règle doit savoir du corps et de son gîte. `build` : ce que la phase cellule a donné à
## la lignée, si le monde le porte ; il ne vaut que pour son corps.
func _body_told(build: Variant = null) -> Dictionary:
	var able: Dictionary = player.body.capabilities()
	var told := {
		"home": _site["at"],
		"walk": able.get("walk", player.motor.walk_speed),
		"cruise": able.get("cruise", player.motor.cruise_speed),
		# L'allure la plus vive qui n'essouffle pas : le temps de rentrer s'en tire.
		"trot": able.get("cruise", player.motor.cruise_speed),
		"safe_fall": able.get("safe_fall", 0.0),
		"senses": able.get("senses", {}),
	}
	if build is Dictionary:
		for key: String in ["senses", "upkeep", "temper"]:
			if build.has(key):
				told[key] = build[key]
	return told


## Le corps vient d'être reposé ailleurs.
func settle() -> void:
	_settled_at = _time + SETTLING
	_quiet_jaws()
	# Ce qui entourait l'ancienne place ne sert plus : on cherche dès l'image suivante.
	_wanted = PackedInt32Array()
	_since_look = INF
	_seeking = false


## Menu de debug : la même vie dans un autre corps, avec ses allures et sa bouche.
func wear(fresh: Creature) -> void:
	if _sim == null:
		return
	_table.stop()
	# Sur l'ancien corps, encore là jusqu'à la fin de l'image.
	_quiet_jaws()
	player = fresh
	_place = _body_told()
	# L'allure est à la partie, pas au corps : les bêtes ont gardé la leur.
	if _world.build.has("temper"):
		_place["temper"] = _world.build["temper"]
	var source: RefCounted = _world.land.ground.source
	_sim.call("open", source, _world.country, _place, _sim.call("save"))
	_table = OpenTable.new(self)
	if _flesh != null:
		_flesh.wear()
	if _bite != null:
		_bite.wear()
	settle()
	# La règle relue ne connaît plus les plantes déjà dessinées.
	for square: int in _squares:
		_sim.call("plants", square)
	_refresh_plants()


## L'heure de la règle, de 0 à 3 ; 0 sans partie.
func hour() -> float:
	return now.get("hour", 0.0)


## Fin d'après-midi passée. C'est la règle qui le dit ; son heure n'est gardée ici que pour un pont
## d'avant la halte.
func _late() -> bool:
	return now.get("late", hour() >= 0.75)


## Le gîte est trop loin pour ce soir : plus rien n'y envoie.
func _far() -> bool:
	return now.get("home", 0) == TOO_FAR


## Vie relue ou corps changé : jusqu'à son premier pas, la règle n'a pas jugé si l'on peut rentrer.
func _is_judged() -> bool:
	return now.get("home", -1) != 0 or not _late() or now["sheltered"]


## Elle dort, au gîte comme à la halte.
func is_resting() -> bool:
	return now.get("resting", false)


## Couchée à la halte, même tenue éveillée par le froid.
func _camping() -> bool:
	return now.get("camping", false)


## Le mot de l'invite pour dormir dehors ; vide au gîte. Tenue éveillée par le froid, elle ne dort
## pas, mais la touche la tient couchée.
func _halt_words() -> String:
	if _camping():
		return OpenEvening.ASLEEP if is_resting() else OpenEvening.GET_UP
	return OpenEvening.LIE_DOWN if now.get("camping_offered", false) else ""


## Elle dort au gîte : la caméra y a son cadrage.
func is_denned() -> bool:
	return is_resting() and not _camping()


## Couchée, où que ce soit.
func is_lying() -> bool:
	return is_resting() or _camping()


## La vie en base64, pour la sauvegarde du monde.
func saved() -> String:
	return Marshalls.raw_to_base64(_sim.call("save")) if _sim != null else ""


func acting() -> bool:
	return held or Input.is_action_pressed("creature_act")


## Après la poussée du joueur, avant que le corps avance.
func drive(delta: float) -> void:
	if _sim == null or now.is_empty():
		return
	# Avant que le corps couché l'ignore : la règle, elle, doit le voir.
	if player.wish != Vector2.ZERO:
		_pushed_at = _time
	if now["over"] or (is_lying() and acting()):
		player.wish = Vector2.ZERO
		player.wish_speed = 0.0
		leave_meal()
		return
	# Dans l'eau, la touche plonge : elle ne ralentit pas.
	var wet := player.motor.swimming or player.motor.under
	if Input.is_action_pressed("creature_crouch") and not wet:
		player.wish_speed = minf(player.wish_speed, player.motor.walk_speed * LOW_PACE)
	player.wish_speed *= float(now.get("pace", 1.0))
	# La bouche peut retenir le corps : la poussée se lit avant elle.
	var push := player.wish
	if _bite != null:
		_bite.drive()
	_table.drive(delta, acting(), push)
	if _flesh != null:
		_flesh.drive(acting(), push)


## La mâchoire mord : le corps se jette, le temps de sa pose. Juste avant qu'il avance, puis juste
## après : la règle ne lit que sa vraie place.
func lunge(delta: float) -> void:
	if _bite != null:
		_bite.lunge(delta)


func unlunge() -> void:
	if _bite != null:
		_bite.jaws.show()


## Le coup de dents, senti dans la caméra : elle vient d'être posée.
func jolt(camera: Camera3D, delta: float) -> void:
	if _bite != null:
		_bite.jolt(camera, delta)


## Après les bêtes : leurs plaies, ce que la gueule du joueur tient, et l'invite « Mordre ».
func dine(delta: float) -> void:
	if _flesh != null:
		_flesh.dine(delta)
	if _bite != null:
		_bite.teach()


func is_biting() -> bool:
	return _bite != null and _bite.is_biting()


## La gueule mord, ou elle est à une carcasse : `open_table.gd` se retire.
func has_jaws_taken() -> bool:
	return is_biting() or (_flesh != null and (_flesh.is_on() or _flesh.is_offered()))


## Plante, eau ou chair : la bouche s'arrête.
func leave_meal() -> void:
	_table.stop()
	if _flesh != null:
		_flesh.drop()


## Mort, voyage, corps changé : rien de ce que la gueule faisait ne s'entend ni ne se voit après.
func _quiet_jaws() -> void:
	if _flesh != null:
		_flesh.drop()
		_flesh.hush()
	if _bite != null:
		_bite.forget()


## Ce que les bêtes font peser, pour le son (`open_world_sound.gd`, `danger`) : 0 rien, 0,5 une
## menace, 1 une charge ou une chasse.
func danger() -> float:
	var safe: bool = now.get("over", false) or now.get("sheltered", false)
	if _sim == null or safe or is_resting():
		return 0.0
	if chased:
		return 1.0
	return 0.5 if threatened else 0.0


## Une image, après le corps.
func follow(delta: float) -> void:
	if _sim == null:
		return
	_time += delta
	now = _sim.call("tick", _senses(), delta)
	if now.is_empty():
		return
	_mark.heed()
	if not now.get("camping_offered", false):
		_halt_at = _time + HALT
	for event: Dictionary in _sim.call("events"):
		_hear(event)
	_since_look += delta
	if _hear_spring():
		_aim()
	if _since_look > 1.0:
		_since_look = 0.0
		_look_around()
		_aim()
	_sow_one()
	_den.follow(player.motor.position, _world._light.night)
	if _opening:
		_evening.say_opening()
	_evening.watch_night()
	_show()
	var herds: Node3D = _world._herds
	herds.night = _world._light.night
	if herds._sim != null:
		tell_herds(herds._sim, now)
	if now["over"]:
		_lie(delta)


## L'état du joueur que les bêtes retiennent, tel que la vie le rend (`WildSim.tick`) : à l'abri,
## blessé, dans l'eau. Sans vie ouverte, rien n'est dit : il compte pour dehors, entier et au sec.
static func tell_herds(sim: RefCounted, state: Dictionary) -> void:
	var hurt: bool = state["wounded"] or state["limping"]
	sim.call("set_prey", state["safe"], hurt, state["in_water"])


## L'origine a bougé.
func recentre() -> void:
	if _sim == null:
		return
	# Le but de la descente est un point de l'écran, donné une fois : il serait décalé.
	leave_meal()
	_den.recentre()
	_want(_wanted)
	# Une plante garde sa place dans le monde, donc sa hauteur : seul le repère a glissé.
	for id: int in _plants:
		var local := _den.to_local_place(_places[id])
		_plants[id].position = Vector3(local.x, _plants[id].position.y, local.y)


func _senses() -> Dictionary:
	var able := player.motor
	# Pas encore de météo dans le monde ouvert : ciel clair.
	var sky: Node = _world.land.weather.sky
	var air: RefCounted = sky.director.state if sky != null else null
	var cloud: float = air.cloud if air != null else 0.0
	var deep := land.depth_at(able.position)
	var fall: float = player.body.take_fall()
	var shade := false
	if _world._trunks != null:
		shade = _world._trunks.shelters(able.position, SHADE)
	elif _world.land.woods != null:
		shade = not _world.land.woods.obstacles(able.position, SHADE).is_empty()
	shaded = shade
	if witness.is_valid():
		witness.call(able.position, shade)
	_read_beasts()
	var aloft := able.air == Creature.Motor.Air.FLIGHT
	_stood_in = water_kept(deep, _stood_in, aloft, able.flying)
	return {
		"player": _world.place_mm(),
		"speed": able.speed,
		"running": able.speed > able.cruise_speed * 1.05,
		"airborne": able.air == Creature.Motor.Air.FLIGHT,
		"flying": able.flying,
		"crouching": Input.is_action_pressed("creature_crouch"),
		"depth": _stood_in,
		"swimming": able.swimming,
		"under": able.under,
		"spring": _knows_spring(),
		"winded": able.winded,
		"acting": acting(),
		"moving": _time - _pushed_at < PUSHED,
		"raining": air != null and air.rain > 0.25,
		"cover": shade,
		# L'eau amortit ; la terre, non.
		"fall": fall if deep < 0.3 and _time >= _settled_at else 0.0,
		"sun": (1.0 - clampf(cloud, 0.0, 1.0)) * (1.0 - _world._light.night),
		"chased": chased,
		"threatened": threatened,
	}


## L'eau où est le corps pour la règle (m). En vol, l'eau survolée ne mouille ni ne cache. Un bond,
## lui, garde l'eau d'où il part, sans en gagner : on ne quitte pas un refuge en sautant sur place,
## et sauter une mare depuis le sec ne mouille pas.
static func water_kept(deep: float, was: float, aloft: bool, flying: bool) -> float:
	if not aloft:
		return deep
	return 0.0 if flying else minf(deep, was)


## Ce que les bêtes montrées veulent au joueur, d'après leur dernière fiche (`Beast.told`). Coupées
## ou figées par le menu de debug, elles ne veulent rien.
func _read_beasts() -> void:
	threatened = false
	chased = false
	var herds: Node3D = _world.get("_herds")
	if herds == null or herds._sim == null or herds.off or herds.frozen:
		return
	for beast: RefCounted in herds._beasts.values():
		if not beast.placed or beast.unseen:
			continue
		var posture: int = beast.told.get("posture", 0)
		var presses := posture in [HerdStance.CHARGE, HerdStance.HUNT]
		chased = chased or presses
		threatened = threatened or presses or posture == HerdStance.THREATEN


func _hear(event: Dictionary) -> void:
	var kind: int = event["type"]
	heard[kind] = heard.get(kind, 0) + 1
	happened.emit(event)
	match kind:
		0:
			# La chair a ses propres bruits.
			if event.get("detail", -1) != OpenFlesh.FLESH:
				_table.ate()
			_done(EAT)
		1:
			_table.drank()
			_done(DRINK)
		5:
			if _flesh != null:
				_flesh.drop()
			_hud.hurt()
			player.cry("pain")
		6:
			_evening.turn("Le soir tombe.", "Rentre à ton gîte.")
		7:
			_evening.turn("La nuit est là.", "Rentre dormir à ton gîte.")
		8:
			if hour() >= 1.0:
				_say_words("À l'abri. Tiens %s pour dormir jusqu'à l'aube." % _key())
		9:
			_die(event["detail"], event["by"])
		10:
			_refresh_plants()
			_hud.day = _sim.call("day")
			_say_words("Jour %d. %s" % [event["detail"], _evening.dawn_words()])
			_world._write()  # En dernier : si elle échoue, c'est cela qu'il faut lire.
		11:
			_say_words(_cause(event["detail"], event["by"]) + SPARED)
		12:
			_say_words("La chute t'a blessée. Mange, bois et repose-toi.")
		13:
			_say_words("Tu as trop chaud. Cherche l'ombre ou l'eau.")
		14:
			_say_words("Cette eau est sale : elle peut rendre malade.")
		15:
			_say_words("Tu es malade. Les pousses et le repos soignent.")
		16:
			_say_words("Tu es guérie.")
		19:
			_show_plant(event["detail"])
		20:
			_say_words("L'eau est salée : elle donne soif.")
		26:
			_evening.rouse(event["detail"])


func _key() -> String:
	return "%s ou %s" % [Bindings.key_name("creature_act"), Bindings.pad_name("creature_act")]


# --- Les premiers pas et la reprise ---


## La phrase ne promet que ce qui est là : l'action à portée, un but connu, ou chercher.
func _need_words(need: StringName) -> String:
	var target: int = now.get("target", 0)
	if need == EAT:
		if target == 1:
			return "Tu as faim. Tiens %s pour manger." % _key()
		var known := _nearest_plant() != NOTHING
		return "Tu as faim. " + ("Le repère mène à une plante." if known else "Cherche une plante.")
	if _drink_offered():
		return "Tu as soif. Tiens %s pour boire." % _key()
	var found := is_finite(_water_gap)
	return (
		"Tu as soif. " + ("Le repère mène à l'eau douce." if found else "Cherche de l'eau douce.")
	)


## Mangé ou bu : le repère passe une fois à l'autre besoin s'il est le plus bas, puis s'efface.
func _done(what: StringName) -> void:
	if not _lead in [FIRST, what]:
		return
	var next := _need()
	var calls := next != what and minf(now["hunger"], now["thirst"]) < PLENTY
	_lead = next if calls and not _chained else &""
	_chained = true
	_sought = NOTHING
	_aim()


## Le besoin le plus bas, choisi par la règle (`Wild::needs_water`).
func _need() -> StringName:
	return DRINK if now["need"] == 1 else EAT


## Il s'efface aussi quand autre chose presse plus : le soir, ou la soif devant une plante.
func _outrun() -> bool:
	var least := minf(now["hunger"], now["thirst"])
	# Trop loin du gîte, il reste le temps de manger et de boire jusqu'au crépuscule.
	var turns := hour() >= 1.0 if _far() or not _is_judged() else _late()
	var evening: bool = turns and not now["sheltered"] and least > ShoreHud.URGENT
	var dry: bool = now["thirst"] < minf(ShoreHud.LOW, now["hunger"])
	return evening or (dry and _sought != WATER)


## Choisit le but du repère du moment, une fois par seconde.
func _aim() -> void:
	if _lead.is_empty():
		return
	if _lead == DRINK:
		_sought = WATER
		return
	var best := _nearest_plant()
	if _lead == FIRST and _gap_to(WATER) < _gap_to(best):
		best = WATER
	if _gap_to(_sought) > _gap_to(best) * STEADY + STEADY_ROOM:
		_sought = best


## Loin comment (m) ; `INF` si ce but n'est plus là.
func _gap_to(goal: int) -> float:
	if goal == WATER:
		return player.motor.position.distance_to(spring_place())
	if not _plants.has(goal) or not _plants[goal].visible:
		return INF
	var at: Vector3 = _plants[goal].position
	return player.motor.position.distance_to(Vector2(at.x, at.z))


func _nearest_plant() -> int:
	var best := NOTHING
	var gap := INF
	for id: int in _plants:
		var far := _gap_to(id)
		if far < gap:
			gap = far
			best = id
	return best


## L'action que l'invite propose, 0 sinon. Dormir attend le crépuscule. Couchée dehors, c'est
## toujours la même, le temps que le froid la tient éveillée compris.
func offered() -> int:
	var target: int = now.get("target", 0)
	if peril or now.get("over", false) or (target == REST and hour() < 1.0):
		return 0
	if _camping():
		return REST
	if target == REST and now.get("camping_offered", false) and _time < _halt_at:
		return 0
	# Une carcasse où la tête n'a pas de place, ou qui tombe encore : rien à proposer.
	if target == 1 and _flesh != null and _flesh.is_offered() and not _flesh.is_ready():
		return 0
	return target


## « Boire » est proposé, dans de l'eau douce. Croupie, salée, ou douce mais vue du ciel : le repère
## reste.
func _drink_offered() -> bool:
	return now.get("target", 0) == OpenTable.DRINK and now.get("water", 0) == FRESH


## Connaît-on de l'eau douce ? La règle ne propose alors plus la mer. C'est la dernière réponse du
## fil, même pendant qu'il cherche à nouveau ; avant la première, on suppose que oui.
func _knows_spring() -> bool:
	return is_finite(_water_gap) or not _water_sought


## La place de l'eau douce connue ; `INF` s'il n'y en a pas.
func spring_place() -> Vector2:
	return _den.to_local_place(_water) if is_finite(_water_gap) else Vector2.INF


# --- Les coups et la mort ---


## Une bête vient de toucher (`open_herds.gd`).
func _on_struck(species: int, _id: int) -> void:
	_sim.call("strike", species, _beast(species).get("gap", 0))


func _beast(species: int) -> Dictionary:
	var herds: RefCounted = _world._herds._sim
	return herds.call("body", species) if herds != null and species >= 0 else {}


func _cause(cause: int, by: int) -> String:
	var beast := _beast(by)
	if beast.is_empty():
		return CAUSES[cause]
	var mass := roundi(beast["mass_g"] / 1000.0)
	var who: String = beast.get("name", "bête")
	return "Une %s t'a eue : %d pattes, %d kg." % [who, beast["legs"], mass]


func _die(cause: int, by: int) -> void:
	player.cry("pain")
	_table.stop()
	_quiet_jaws()
	_queue.clear()
	_told_until = 0.0
	_lead = &""
	_dead_since = _time
	var told := _cause(cause, by) if _news.is_empty() else _cause(cause, by) + "\n" + _news
	_news = ""
	_veil.fall(told, "%s : te relever à ton gîte" % _key())
	_veil._title.text = "Morte au jour %d" % _sim.call("day")
	_world._write()  # On peut partir d'ici : la partie reprend sur cette mort, pas avant.


func _lie(_delta: float) -> void:
	if _dead_since < 0.0:
		_die(now["cause"], now["killer"])  # Une partie relue après une mort.
	var act: bool = Input.is_action_just_pressed("creature_act") and _world.hears("creature_act")
	if _time - _dead_since > FALLEN and not _rising and act:
		rise()


## Se relever au gîte ; le monde, lui, n'a pas reculé.
func rise() -> void:
	_rising = true
	if _sim.call("retry"):
		var way: float = _site["mouth"]
		await _world.travel(Vector2(_sim.call("den")) / 1000.0, PI * 0.5 - way)
		_raise_den()
	_dead_since = -1.0
	now = _sim.call("state")
	_since_look = INF
	_rising = false
	_veil.lift("De retour au gîte.")
	_world._write()


# --- Le gîte ---


## Le gîte se pose quand le sol est là, une seule fois.
func _raise_den() -> void:
	if _den.den.get_parent() == null:
		var local := _den.to_local_place(_site["at"])
		var ground: Node3D = land.ground
		if not ground._under(local.x, local.y).is_empty():
			_den.build(_site["at"], _site["mouth"])


# --- Les plantes ---


func _grow_forms() -> void:
	var maker := Undergrowth.new()
	maker._ground = land.ground
	var cover: Node3D = _world.land._cover
	var bare := Bare.new()
	maker._cover = cover if "living" in cover else bare
	maker._rng.seed = 7300
	for kind in FORMS.size():
		var made: Array[ArrayMesh] = []
		for i in SHAPES:
			made.append(maker._with_lods(maker._food(FORMS[kind], i)))
		_meshes[kind] = made
	var berry := maker._material(-1, 0.25, 0.15)
	berry.shader = load("res://props/plant.gdshader")
	berry.set_shader_parameter("bloom", 1.0)
	var cap := maker._material(-1, 0.0, 0.35)
	cap.shader = load("res://props/toadstool.gdshader")
	_skins = {0: berry, 1: maker._material(-1, 0.3, 0.45), 2: cap}
	_meshes[ROOTS] = [Mounds._tuft_mesh()] as Array[ArrayMesh]
	_meshes[&"heap"] = Mounds._heap_mesh()
	maker.free()
	bare.free()


func _look_around() -> void:
	_raise_den()
	var here: Vector2i = _world.place_mm()
	var seen: PackedInt32Array = _sim.call("squares", here, SEEN)
	if seen != _wanted:
		_want(seen)
	var near := {}
	for square: int in _sim.call("squares", here, LOST):
		near[square] = true
	for square: int in _squares.keys():
		if not near.has(square):
			for id: int in _squares[square]:
				_plants[id].queue_free()
				_plants.erase(id)
				_places.erase(id)
			_squares.erase(square)
	if _seeking or (_water_sought and now["thirst"] >= THIRSTY):
		return
	_seeking = _sim.call("seek_water", here, FAR_SPRING)


## La réponse du fil, quand elle arrive. Le repère ne change d'eau que pour une autre bien plus
## proche, comme de plante. Un fil mort (`false`) ne répondra pas : `_look_around` en relance un.
func _hear_spring() -> bool:
	var found: Variant = _sim.call("spring") if _seeking else null
	if found == null:
		return false
	_seeking = false
	if found is not Dictionary:
		push_warning("OPEN LIFE: the search for water died, starting it again")
		return false
	_water_sought = true
	var gap: float = found.get("gap", INF)
	var kept := _gap_to(WATER)
	if is_finite(gap) and kept <= gap * STEADY + STEADY_ROOM:
		_water_gap = kept
	else:
		_water_gap = gap
		_water = found.get("at", Vector2i.ZERO)
	return true


## Les carrés à semer, du plus proche au plus lointain, dits au fil du pont. Le redire jette ce
## qu'il préparait.
func _want(squares: PackedInt32Array) -> void:
	_wanted = squares
	# Un pont d'avant le fil sème dans `plants`.
	if _sim.has_method("sow"):
		_sim.call("sow", squares)


## Dessine un carré au plus par image, quand le fil l'a semé. Vrai tant qu'il en manque : un carré
## qui tarde ne retient pas les suivants.
func _sow_one() -> bool:
	var late := false
	for square in _wanted:
		if _squares.has(square):
			continue
		var sown: Variant = _sim.call("plants", square)
		if sown == null:
			late = true
			continue
		var ids: Array[int] = []
		for plant: Dictionary in sown:
			var id: int = plant["id"]
			ids.append(id)
			_places[id] = plant["at"]
			_kinds[id] = plant["kind"]
			_plants[id] = _draw_plant(id, plant["kind"])
			_seat(id)
			_show_plant(id)
		_squares[square] = ids
		return true
	return late


func _sow_around() -> void:
	_look_around()
	var all := _wanted
	_want(_sim.call("squares", _world.place_mm(), LAID))
	var count := _squares.size()
	var since := Time.get_ticks_msec()
	while _sow_one():
		if _squares.size() > count:
			count = _squares.size()
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since > PATIENCE:
			push_error("OPEN LIFE: some plants never came, opening without them")
			break
		await get_tree().process_frame
	# Une vie neuve regarde vers l'eau ou une plante : il faut la réponse avant d'ouvrir.
	while not _hear_spring() and _seeking and Time.get_ticks_msec() - since < PATIENCE:
		await get_tree().process_frame
	_want(all)


func _draw_plant(id: int, kind: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shapes: Array[ArrayMesh] = _meshes.get(kind, _meshes[1])
	node.mesh = shapes[id % shapes.size()]
	node.material_override = _skins.get(kind)
	node.rotation.y = fmod(id * 2.39996, TAU)
	node.scale = Vector3.ONE * (1.0 + 0.2 * sin(id * 1.7))
	node.visibility_range_end = LOST
	if kind == ROOTS:
		var heap := MeshInstance3D.new()
		heap.mesh = _meshes[&"heap"]
		heap.position.y = -0.12
		node.add_child(heap)
	add_child(node)
	return node


func _seat(id: int) -> void:
	var at: Vector2i = _places[id]
	var local := _den.to_local_place(at)
	var level: float = land.ground.source.call("height_mm", at.x, at.y) / 1000.0
	var lift := 0.12 if _kinds[id] == ROOTS else 0.0
	_plants[id].position = Vector3(local.x, level + lift, local.y)


func _show_plant(id: int) -> void:
	if _plants.has(id):
		_plants[id].visible = _sim.call("bites_left", id) > 0


func _refresh_plants() -> void:
	for id: int in _plants:
		_show_plant(id)


## La plante la plus proche que la bouche atteint, comme `ShoreFeeding._food`.
func food_at_hand() -> Array:
	var here := player.motor.position
	var gap: float = _sim.call("mouth_reach") + 0.05
	var best: Array = []
	for id: int in _plants:
		var node: MeshInstance3D = _plants[id]
		var far := here.distance_to(Vector2(node.position.x, node.position.z))
		if node.visible and far <= gap:
			gap = far
			best = [id, &"tendre", node.position, node]
	return best


# --- L'écran ---


func _show_layer() -> void:
	Fonts.dress(THEME)
	_layer.layer = 19
	_root.theme = THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.add_child(_root)
	_hud = Stage.KeyHud.new()
	_hud.add_child(_invite)
	_hud.move_child(_invite, _hud._prompt.get_index())
	_hud._prompt.free()
	_hud._prompt = _invite
	for part: Control in [_veil, _hud, _notice]:
		_root.add_child(part)
	_notice.steady()
	_mark = OpenMark.new(self)
	add_child(_mark)
	_evening = OpenEvening.new(self)
	add_child(_evening)
	get_viewport().size_changed.connect(_fit)
	_fit()
	if _world._herds.has_signal("struck"):
		_world._herds.connect("struck", _on_struck)


func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	var part := size.y / DESIGN_HEIGHT
	_root.scale = Vector2.ONE * part
	_root.size = size / part


func _show() -> void:
	_hud.visible = not now["over"]
	_invite.halt = _halt_words()
	# En plein repas, l'invite couvrirait la plaie ; elle revient avec la touche relâchée.
	var eats := _flesh != null and _flesh.is_eating()
	var told := now.merged({"target": 0 if eats else offered()}, true)
	_hud.show_state(told, player.motor.breath, player.motor.lungs)
	player.shiver = clampf((0.65 - now["heat"]) / 0.5, 0.0, 1.0)
	player.parched = clampf((0.6 - now["thirst"]) / 0.5, 0.0, 1.0)
	player.glow(clampf(now["hunger"] / 0.6, 0.2, 1.0))
	if not _key_words.is_empty() and _evening.is_done_with(_key_act):
		unsay(_key_words)
	if _time > _told_until and not peril:
		# Une heure remise à zéro d'ailleurs la coupe aussi.
		if not (_told.is_empty() or _cut) and _told_until > 0.0 and _layer.visible:
			_read[_told] = _time
		_cut = false
		_told = _queue.pop_front() if not _queue.is_empty() else ""
		_notice.say(&"notice", _told)
		if not _told.is_empty():
			_told_until = _time + maxf(TOLD, _told.length() * PER_LETTER)
	_notice.position = Vector2((_root.size.x - _notice.size.x) * 0.5, 34.0)


## Où mène le repère, et son mot : celui du moment, sinon le gîte dès que le soir vient, s'il n'est
## pas trop loin, sinon l'eau quand la soif monte. Rien sur place : l'action s'affiche alors. Rien
## non plus pour qui dort dehors.
func _sight() -> Array:
	if _camping():
		return []
	var water := [] if _drink_offered() or not is_finite(_water_gap) else [_water, SPRING]
	if not _lead.is_empty() and _sought == WATER:
		return water
	if not _lead.is_empty() and _places.has(_sought):
		return [] if now.get("target", 0) == 1 else [_places[_sought], FOOD]
	if _late() and _is_judged() and not now["sheltered"] and not _far():
		return [_site["at"], HOME]
	return water if now["thirst"] < DRY else []


## La dernière nouvelle passe devant : une phrase en retard dirait la nuit en plein jour.
func _say_words(words: String) -> void:
	_queue = [words]
	_cut = _cut or _time + LEAST < _told_until
	_told_until = minf(_told_until, _time + LEAST)
	# Une phrase qui nomme la touche ne vaut que tant que l'invite propose la même action ; celle du
	# coucher dehors, d'après lui seul, quoi qu'on ait fait quand elle est née.
	if words.contains(_key()):
		_key_words = words
		_key_act = REST if words.contains(OpenEvening.LIE) else offered()


## Une phrase qui ne presse pas : elle ne se dit que si aucune autre ne s'affiche ni n'attend. Faux
## sinon, à redemander.
func say_last(words: String) -> bool:
	if peril or not _told.is_empty() or not _queue.is_empty():
		return false
	_queue.append(words)
	return true


## Retire une phrase qui n'est plus vraie, en attente ou déjà affichée.
func unsay(words: String) -> void:
	_queue.erase(words)
	if words == _key_words:
		_key_words = ""
	if not words.is_empty() and _told == words:
		_told = ""
		_told_until = -INF
		_notice.say(&"notice", "")


## La bouche n'atteint pas : la seule phrase que `ShoreFeeding` demande.
func _say(_id: String) -> void:
	_say_words("Trop loin pour ta bouche : approche-toi encore.")
