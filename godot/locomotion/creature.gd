# gdlint: disable=max-public-methods,max-file-lines
extends Node3D
## Une créature à l'écran, à partir d'une seule recette. Rust (`CreatureBody`) donne les os, la
## peau pondérée, les capacités et le mouvement ; `rig.gd` calcule la pose ; la matière vient de
## `creature/`, la voix de `audio/voice/`. Rien ici ne choisit une vitesse ni une hauteur de saut.

## Instants visibles d'un repas : `bite`, `chew`, `lap`, `swallow`, `lift`, et `miss` quand il
## renonce à une cible hors d'atteinte (spec 015, lot 3).
signal fed(step: StringName, at: Vector3)

const Plan := preload("body_plan.gd")
const Motor := preload("motor.gd")
const Rig := preload("rig.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const VeilSheet := preload("res://creature/scripts/veil_sheet.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const SoftFlesh := preload("soft_flesh.gd")
const VeilRig := preload("veil_rig.gd")
const Clock := preload("clock.gd")
const RigTrace := preload("rig_trace.gd")
const Weather := preload("res://weather/weather_director.gd")
const Voice := preload("res://audio/voice/creature_voice.gd")
const Feeding := preload("feeding.gd")
const Carcass := preload("carcass.gd")
## Le tonus de chaque os, borné par la taille du tableau du shader.
const TONES := 80
## Un corps qui n'est pas celui du joueur passe en régime allégé au-delà de `FAR_AWAY` mètres de
## la caméra, ou hors de son champ au-delà de `UNSEEN_AWAY` : ni voiles hors champ, ni organes. Sans
## le pont, la pose y passe aussi à une image sur deux, jamais à plus de `LONG_STEP` secondes d'écart.
const FAR_AWAY := 30.0
const UNSEEN_AWAY := 12.0
const LONG_STEP := 1.0 / 30.0
## Repas : petit pas qu'une prise admet et profondeur d'eau où le corps s'avance seul, en hauteurs
## de hanche ; angle au-delà duquel il se tourne d'abord ; allure de ses pas, en part de la marche.
const FEED_SMALL := 0.25
const FEED_WADE := 0.35
const FEED_FRONT := PI / 3.0
const FEED_PACE := 0.45
## Pas de la recherche d'un endroit que la bouche atteint, en hauteurs de hanche.
const FEED_SEEK := 0.04
## Repas de chair : ce que le corps avance ou recule sur ses pattes posées, en hauteurs de hanche, au plus
## (à 0,18 une patte reste à côté), et à quelle vitesse il s'y met (1/s).
const FEED_LEAN := 0.14
const FEED_LEND := 12.0
## Une couronne qui tient la peau la suit de plus près (1/s). Son corps est à sa place à tant près (hanches), penché
## d'avance de tant vers sa prise (hanches) : il lui reste de quoi reculer en tirant.
const FEED_GRIP := 30.0
const FEED_OFF := 0.03
const FEED_FORE := 0.035
## La bouche ne suit plus la peau qu'elle tient (en part du contact) : il se penche moins, puis tire moins loin,
## jusqu'à la fin de la prise, à cette vitesse (1/s).
const FEED_SLIP := 0.3
const FEED_YIELD := 4.0
## Une prise moins basse que cela sous sa bouche (hanches) : il lève la tête pour mâcher.
const FEED_HIGH := 0.4
## Une tête en couronne se tourne d'un bloc vers sa prise, d'autant au plus (radians) : ce qu'elle fait déjà au repos.
const FEED_TURN := 0.5

## `--unseen=all` : un corps hors de l'écran est calculé comme s'il y était (pour comparer).
static var skip_unseen := true
static var _asked := false
## Champ de chaque caméra, lu une fois par image pour tous les corps : identifiant de la caméra
## -> [image, faces].
static var _fields := {}
## Toutes les caméras de l'arbre (écran, portraits, aperçus), tenues à jour à leur entrée.
static var _cameras: Array[Camera3D] = []
static var _listening := false
## Soleils qui portent une ombre, cherchés de loin en loin.
static var _suns: Array[DirectionalLight3D] = []
static var _suns_at := -100000

## La météo de la scène, cherchée une fois pour tous les corps.
static var _weather_found: Node
## Vrai après une fouille sans météo, jusqu'à ce qu'il en entre une dans l'arbre.
static var _no_weather := false
static var _awaiting_weather := false

var title := ""
## Fichier où enregistrer la pose image par image (`rig_trace.gd`), à donner avant `setup`.
var trace_path := ""
var body := CreatureBody.new()
var plan: Plan
var motor := Motor.new()
var rig := Rig.new()
var wish := Vector2.ZERO
var wish_speed := 0.0
## Ordres de vol et de plongée, tenus d'une image à l'autre : 1 monter, -1 piquer ou plonger ;
## `flap` ouvre les voiles en l'air puis bat, relâché le corps plane ; `brake` se cabre.
var climb := 0.0
var flap := false
var brake := false
## Surface et fond de l'eau sous le corps, donnés par le décor ; `-INF` : pas d'eau connue.
var water_level := -INF
var bed_level := -INF
## Ce que le corps laisse voir de ses réserves, de 0 à 1 : il grelotte, il halète.
var shiver := 0.0
var parched := 0.0
## Identité de la voix, à poser avant `setup` : l'espèce, puis l'individu.
var species_seed: int = 0
## La recette est refusée, ou la peau est revenue vide : ce corps ne tiendra pas debout. À lire une
## fois `is_grown` vrai, avant `setup`, qui ne pose alors rien.
var has_failed := false
var individual_seed: int = 0
## Marche redressée au pas et au trot (décision 325), à poser avant `setup`. La faune seule la prend
## (`open_herds.gd`). Le mettre à vrai ici l'ouvre au joueur, aux autres joueurs et à l'éditeur ; le
## bestiaire (`_tall` de `sheet_stage.gd`) pose le sien.
var stands_tall := false
## Genou et jarret arrière pliés ensemble (décision 351), à poser avant `setup` : toute la faune, pas encore le joueur.
var links_hocks := false

## Vent dans le monde, en m/s, senti par les voiles. Sans météo dans la scène, à donner soi-même.
var wind := Vector3.ZERO
## Corps mouillé, de 0 (sec) à 1 (trempé). Monte dans l'eau et sous la pluie, redescend ensuite.
var soak := 0.0
## Pluie donnée par le décor (`set_rain`) ; négatif : lue sur la météo de la scène.
var _rain_given := -1.0
var _night := 0.0
## Nuit donnée par le décor (`set_night`) ; négatif : lue sur le ciel, plus bas.
var _night_given := -1.0
## Froid donné par le décor (`set_cold`) ; négatif : lu sur la météo de la scène.
var _cold_given := -1.0
## L'effort récent : le souffle reste court un moment après la course.
var _winded := 0.0
var _airborne := false
var _fall := 0.0
var _squash := 0.0
var _squash_pace := 0.0
## Ébranlement des chairs à la réception : un ressort peu amorti, et sa force qui s'éteint.
var _jolt := 0.0
var _jolt_pace := 0.0
var _jolt_force := 0.0
var _span := -1.0

var _look := {}
var _recipe := PackedByteArray()
## Le geste de manger et de boire ; nul tant que le corps n'a rien pris.
var _feeding: Feeding
## La mort (spec 034) ; nul sur un vivant.
var _carcass: Carcass
## Place où le corps se porte pour que sa bouche atteigne la cible (x, z), `INF` : aucune ; cible
## pour laquelle elle a été cherchée ; départ de la prise, dont il ne s'éloigne pas de plus d'une
## longueur de corps ; vitesse de ces pas, en m/s ; pas laissé à l'appelant, nul sinon.
var _feed_place := Vector2.INF
var _feed_at := Vector3.INF
var _feed_for := Vector3.INF
var _feed_from := Vector2.INF
var _feed_flow := Vector2.ZERO
var _feed_left := Vector2.ZERO
var _feed_turning := false
var _was_turning := false
## Chair ou non, et l'élan prêté au corps pour sa pose (x, z du monde) : la simulation garde sa place.
var _feed_meat := false
var _feed_lent := Vector2.ZERO
## Ce que ce corps garde de sa traction ; la hauteur de sa bouche, debout (m).
var _feed_ease := 1.0
var _feed_stands := 0.0
var _head_turned := false
var _veils := VeilRig.new()
var _flesh := SoftFlesh.new()
## Maillage en pose de repos, gardé pour la forme des empreintes (`landscape/footprints.gd`).
var feet_mesh := {}
## Vitesse du corps à l'image d'avant, à la nuque : ses à-coups font balancer les organes.
var _nape := Vector3.ZERO
var _sheet: VeilSheet
var _weather: Node
var _skeleton := Skeleton3D.new()
var _skin: LivingSkin
## La peau prise d'avance, et le billet de sa préparation en fond (`LivingSkin.prepare_ahead`).
var _taken := {}
var _ticket := {}
## La peau de ce corps a été prise, pleine ou vide : elle ne se prend qu'une fois.
var _is_taken := false
var _voice := Voice.new()
var _breath := 0.0
var _pooled := false
var _watched := Vector3.INF
var _tone := PackedFloat32Array()
## Le souffle montré à la dernière image de près, en mètres ; `INF` : jamais vu de près.
var _sigh := INF
## Le rayon du sol sous le corps, réutilisé d'une image à l'autre.
var _ray := PhysicsRayQueryParameters3D.new()
## Temps pas encore donné à la pose.
var _owed := 0.0
## Vrai tant que ni le corps ni son ombre ne peuvent toucher l'écran : rien de ce qui ne sert
## qu'à l'image n'est alors calculé (chair, os écrits, voiles, peau) ; la pose, elle, continue.
var _hidden := false
## D'où ce corps voit : un point au repos (repère du corps) et l'os qui le porte ; -1, corps pas encore posé.
var _sight := Vector3.ZERO
var _sight_bone := -1


## Un corps rendu avant d'être posé garde hors de l'arbre son squelette et sa voix : ils ne partent
## pas avec lui.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	# Un par un : l'éditeur les a parfois déjà rendus, et une liste refuse un objet rendu.
	if is_instance_valid(_skeleton) and _skeleton.get_parent() == null:
		_skeleton.free()
	if is_instance_valid(_voice) and _voice.get_parent() == null:
		_voice.free()


## Lit la recette et lance le calcul de la peau ; `setup` termine le travail.
func grow(recipe: PackedByteArray, look: Dictionary) -> bool:
	has_failed = not body.load(recipe)
	if has_failed:
		push_error("Creature: invalid recipe")
		# Aucune peau ne viendra : que personne ne l'attende.
		_is_taken = true
		_ticket = {"ready": true}
		return false
	_look = look
	_recipe = recipe
	_is_taken = false
	_taken = {}
	title = look["title"]
	plan = Plan.read(body)
	body.grow_skin(look["pattern"])
	return true


## Vrai quand `setup` n'a plus rien de long à calculer : à demander à chaque image jusque-là. Une
## fois vrai, le reste pour tous ceux qui demandent, corps déjà posé et corps raté (`has_failed`)
## compris.
func is_grown() -> bool:
	if not _is_taken:
		if not body.skin_ready():
			return false
		_take()
		# Les os d'une aile sont réécrits par `add_bones` : son maillage attend `dress`.
		_ticket = LivingSkin.prepare_ahead(_taken, _look, plan.wings.is_empty())
	return _ticket["ready"]


func _take() -> void:
	_is_taken = true
	_ticket = {"ready": true}
	_taken = _skin_made()
	has_failed = _taken.is_empty()
	if has_failed:
		push_error("Creature: the skin of species %d came back empty" % species_seed)


## À part : un essai y met une peau ratée.
func _skin_made() -> Dictionary:
	return body.take_skin()


## Pose la créature dans le monde. Attend la peau si elle n'est pas prête ; ne pose rien si elle est
## ratée (`has_failed`).
func setup(at: Vector2, heading: float) -> void:
	Clock.start()
	if not _is_taken:
		_take()
	if has_failed:
		push_error("Creature: species %d has no skin, nothing to set up" % species_seed)
		return
	motor.setup(body, at, heading)
	var skin := _taken
	_taken = {}
	Clock.mark(&"setup.take_skin")
	_find_mast(skin["eyes"])
	_find_sight(skin["eyes"])
	rig.flesh.setup(plan, skin)
	motor.float_with(plan, rig.flesh)
	feet_mesh = {
		"vertices": skin["vertices"],
		"bones": skin["bones"],
		"weights": skin["weights"],
		"indices": skin["indices"],
		"coat": skin["coat"], # le motif, pour le morceau qu'on arrache
		"normals": skin["normals"], # et la corne : pour la peau où l'on mord (`carcass.gd`)
		"horn": skin.get("horn", skin["vertices"].size()),
	}
	if not trace_path.is_empty():
		var trace := RigTrace.new()
		if trace.open(trace_path):
			trace.head(_recipe, plan, motor, rig.flesh)
			rig.trace = trace
	rig.stands_tall = stands_tall
	rig.links_hocks = links_hocks
	rig.setup(plan, motor, get_world_3d().direct_space_state)
	Clock.mark(&"setup.rig")
	var veils := body.veils()
	_sole_webs(veils)
	# Rien n'y est une place du monde : `rebase.gd` saute ce qui est en lecture seule.
	feet_mesh.make_read_only()
	if not rig.wings.folds.is_empty() and not veils.is_empty():
		_veils.setup(plan, rig, VeilSheet.blocks(veils).filter(_is_wing))
	Clock.mark(&"setup.veils")
	_build_skeleton()
	_veils.add_bones(_skeleton, skin)
	_tone.resize(TONES)
	_skin = LivingSkin.new()
	_skeleton.add_child(_skin)
	Clock.mark(&"setup.skeleton")
	_skin.dress(skin, _skeleton, _look, plan)
	Clock.mark(&"setup.dress")
	_fit_mouth()
	_skin.girth(plan, rig.flesh.thick, rig.flesh.taper)
	if not veils.is_empty():
		_sheet = VeilSheet.new()
		_skeleton.add_child(_sheet)
		_sheet.dress(veils, _skeleton, _look, _veils.cloths)
	Clock.mark(&"setup.sheet")
	_flesh.setup(plan, body)
	_find_weather()
	Clock.mark(&"setup.weather")
	_build_voice()
	Clock.mark(&"setup.voice")
	_write_pose()


func _is_wing(block: Dictionary) -> bool:
	return block["wing"]


func _find_weather() -> void:
	if is_instance_valid(_weather_found) and _weather_found.is_inside_tree():
		_weather = _weather_found
		return
	if _no_weather:
		return
	for node in get_tree().root.find_children("*", "Node", true, false):
		if is_instance_of(node, Weather):
			_weather = node
			_weather_found = node
			return
	# Aucune : inutile de refouiller toute la scène à chaque naissance, tant qu'il n'en entre pas.
	_no_weather = true
	if not _awaiting_weather:
		_awaiting_weather = true
		get_tree().node_added.connect(
			func(node: Node) -> void:
				if is_instance_of(node, Weather):
					_no_weather = false
		)


## Pluie sur ce corps, de 0 à 1, pour un décor qui la connaît mieux que la scène (abri, rive).
## Négatif : on revient à la météo trouvée dans la scène.
func set_rain(amount: float) -> void:
	_rain_given = minf(amount, 1.0)


## La nuit autour de ce corps, de 0 à 1. Négatif : on revient à celle lue sur le ciel, fausse quand le décor
## garde de l'énergie au fond pour l'éclairage global (`weather/open_sky.gd`).
func set_night(amount: float) -> void:
	_night_given = minf(amount, 1.0)


## Froid de l'air autour de ce corps, de 0 à 1 : la buée se voit à la narine. Négatif : on
## revient à la température de la météo trouvée dans la scène.
func set_cold(amount: float) -> void:
	_cold_given = minf(amount, 1.0)


func _cold() -> float:
	if _cold_given >= 0.0:
		return _cold_given
	if is_instance_valid(_weather) and _weather.director != null:
		return clampf((9.0 - _weather.director.state.temperature) / 9.0, 0.0, 1.0)
	return 0.0


## Pluie, vent et mouillure de ce corps, avec ou sans ailes. Rend la pluie.
func _weather_step(delta: float) -> float:
	var rain := 0.0
	if is_instance_valid(_weather) and _weather.director != null:
		wind = _weather.director.state.wind()
		rain = clampf(_weather.director.state.rain * 1.5, 0.0, 0.8)
	if _rain_given >= 0.0:
		rain = _rain_given
	if motor.swimming or motor.under:
		soak = move_toward(soak, 1.0, delta * 2.5)
	elif rain > soak:
		soak = move_toward(soak, rain, delta * 0.08)
	else:
		soak = move_toward(soak, rain, delta * 0.022)
	# Sans nuit donnée, elle se lit sur le ciel que le décor a assombri.
	var air := get_world_3d().environment
	if _night_given >= 0.0:
		_night = _night_given
	elif air != null:
		_night = clampf((1.0 - air.background_energy_multiplier) / 0.9, 0.0, 1.0)
	return rain


## La réception : les chairs tombent encore, s'étalent, rebondissent.
func _land(delta: float) -> void:
	var airborne := motor.air == Motor.Air.FLIGHT
	if airborne:
		_fall = motor.rise
	elif _airborne and not motor.swimming and not motor.under:
		var speed := maxf(-_fall, 0.0)
		_flesh.impact(speed)
		var hit := clampf(speed / 2.0, 0.7, 1.4)
		_squash_pace += hit * plan.hip_height * 4.0
		_jolt_pace -= hit * plan.hip_height * 2.8
		_jolt_force = maxf(_jolt_force, minf(hit, 1.0))
	_airborne = airborne
	var dt := clampf(delta, 0.002, 0.034)
	_squash_pace += (-_squash * 520.0 - _squash_pace * 9.0) * dt
	_squash = clampf(_squash + _squash_pace * dt, -0.07 * plan.hip_height, 0.12 * plan.hip_height)
	# Trois rebonds à 3 Hz environ, assez lents pour se voir à la distance de jeu.
	_jolt_pace += (-_jolt * 360.0 - _jolt_pace * 5.5) * dt
	var reach := 0.12 * plan.hip_height
	_jolt = clampf(_jolt + _jolt_pace * dt, -reach, reach)
	_jolt_force = move_toward(_jolt_force, 0.0, dt * 1.1)


## Les voiles après le corps : elles se posent contre lui.
func _drape(rain: float, delta: float) -> void:
	if _sheet == null:
		return
	var space := get_world_3d().direct_space_state
	rig.catch_wings()
	_veils.advance(rig, motor, wind, rain, bed_level, space, delta)
	Clock.mark(&"veil.solve")
	var shake := 0.0007 * motor.airspeed * plan.hip_height if motor.flying else 0.0
	var at := Vector3(motor.position.x, rig.root_at().y - 1.0, motor.position.y)
	# La toile se mouille avec le corps (la simulation garde sa propre charge d'eau).
	_sheet.drape(_veils.texels(), _veils.origin - at, shake, maxf(soak, _veils.soak))
	Clock.mark(&"veil.drape")


## Pires défauts des voiles à cette image, en mètres (voir `VeilCloth.faults`).
func veil_faults() -> Dictionary:
	return _veils.faults()


## Tronçons de rayon qui percent une autre aile ; lent, pour les essais.
func veil_crossings() -> int:
	return _veils.crossings()


## Repose la créature ailleurs, reposée et immobile. Le squelette de calcul repart de zéro ; ceux
## qui écoutaient ses pas les entendent encore. Faux, et rien ne bouge, pour un corps entamé : ses plaies ne
## se referment pas, l'appelant en fait pousser un neuf.
func move_to(at: Vector2, heading: float) -> bool:
	if _carcass != null and _carcass.is_bitten():
		return false
	if _carcass != null:
		_carcass.close()
	var fresh := Rig.new()
	for link: Dictionary in rig.footfall.get_connections():
		fresh.footfall.connect(link["callable"])
	fresh.flesh = rig.flesh
	fresh.trace = rig.trace
	fresh.stands_tall = stands_tall
	fresh.links_hocks = links_hocks
	rig = fresh
	motor = Motor.new()
	motor.float_with(plan, rig.flesh)
	motor.setup(body, at, heading)
	rig.setup(plan, motor, get_world_3d().direct_space_state)
	_fit_mouth()
	_feeding = null
	if _carcass != null:
		# Un corps réemployé revit, les yeux ouverts.
		_carcass = null
		_skin.lie_still(0.0)
	_feed_flow = Vector2.ZERO
	_feed_lent = Vector2.ZERO
	_head_turned = false
	_skin.jaw(0.0, 0.0)
	_skin.gulp(0.0, 0.0)
	_veils.rebind(rig)
	_write_pose()
	return true


## La place de la bouche au repos, pour la pose.
func _fit_mouth() -> void:
	var mouth := _skin.mouth_shape()
	if mouth.z <= 0.0:
		var skull := plan.bones[plan.head]
		mouth = Vector4(skull.tail.z, skull.tail.y, 0.0, 0.0)
	rig.mouth_rest = Vector3(0.0, mouth.y, mouth.x)
	rig.mouth_bone = LivingSkin.mouth_bone_of(plan, mouth)


## À appeler à chaque image tant que le corps mange ou boit : `kind` parmi `&"tendre"`, `&"dur"`,
## `&"chair"`, `&"eau"` ; `at` : le point visé dans le monde.
func feed(kind: StringName, at: Vector3) -> void:
	_feed(kind, at, false)


## Une bouchée de carcasse que mène la règle (`mouthful.gd`) : la gueule descend en `at`, dit `touch` quand les dents
## touchent, puis attend `hold_feeding`, `give_feeding` ou `refuse_feeding`. Elle ne mime rien d'elle-même.
func feed_flesh(at: Vector3) -> void:
	_feed(&"chair", at, true)


func _feed(kind: StringName, at: Vector3, ruled: bool) -> void:
	if _carcass != null:
		return
	if _feeding == null:
		var neck := 0.0
		for i in plan.neck:
			neck += plan.bones[i].length()
		var senses: Dictionary = body.capabilities().get("senses", {})
		_feeding = Feeding.new().setup(
			motor.mass,
			plan.hip_height,
			neck,
			int(senses.get("diet", 0)),
			_skin.sucks(),
			species_seed * 31 + individual_seed * 7919 + plan.bones.size()
		)
		_feeding.fed.connect(_on_fed)
	if not _feeding.active():
		_feed_from = motor.position
		_feed_for = Vector3.INF
		_feed_stands = maxf(_feed_stands, rig.mouth_at.y - motor.floor_height)
	_feeding.feed(kind, at, ruled)
	_feeding.lifted = at.y - motor.floor_height > _feed_stands - FEED_HIGH * plan.hip_height
	_feed_at = at
	_feed_meat = kind == &"chair"


func _on_fed(step: StringName, at: Vector3) -> void:
	if step == &"miss":
		_feed_for = Vector3.INF
	if step == &"bite" or step == &"touch" or step == &"lap":
		_feed_from = motor.position
	fed.emit(step, at)


## Finit la mastication et relève la tête.
func stop_feeding() -> void:
	if _feeding != null:
		_feeding.stop()


## Une prise de la règle tient : à chaque image dès le signal `touch`. `tip` : la peau pincée, dans le monde ;
## `part` : à quel point on tire, de 0 à 1. La bouche y reste, le corps tire.
func hold_feeding(tip: Vector3, part: float) -> void:
	if _feeding == null:
		return
	var at := _feed_within(tip) if _feeds_whole() else _feed_at.lerp(tip, minf(_feed_ease * 2.0, 1.0))
	_feeding.hold(at, part)


## La chair a cédé : la tête part avec le morceau, puis mâche.
func give_feeding() -> void:
	if _feeding != null:
		_feeding.give()


## La règle a refusé : la tête se relève, sans bruit ni mastication.
func refuse_feeding() -> void:
	if _feeding != null:
		_feeding.refuse()


## Lâche tout dans l'image, sans finir de tirer ni de mâcher ; la tête remonte d'où elle est, le temps que
## demande sa masse. Un second appel ne fait rien. La règle n'en sait rien : l'appelant fait `HerdSim.let_go`.
func drop_feeding() -> void:
	if _feeding != null:
		_feeding.drop()


## Sans cou, des organes en couronne autour de la bouche. Une bouche qui vise les rabat en arrière, et ils
## rentrent dans le poitrail : pour mordre, cette tête se tourne d'un bloc (`_turn_head`), l'élan du corps la porte.
func is_crowned() -> bool:
	return plan.neck.is_empty() and Array(plan.carried).any(func(i: int) -> bool: return plan.bones[i].petal)


func _feeds_whole() -> bool:
	return _feed_meat and is_crowned()


## La gueule sert à autre chose dans l'image même (mordre une bête) : plus rien du repas ne la vise.
func hush_feeding() -> void:
	if _feeding == null:
		return
	_feeding = null
	rig.mouth_target = Vector3.INF
	rig.mouth_weight = 0.0
	rig.mouth_brace = false
	_skin.jaw(0.0, 0.0)
	_skin.gulp(0.0, 0.0)


func is_feeding() -> bool:
	return _feeding != null and _feeding.active()


## La tête est libre et n'a pas de place en vue.
func jaws_free() -> bool:
	return _feeding == null or _feeding.idle()


## Les dents touchent ou tiennent la peau d'une carcasse.
func jaws_on_skin() -> bool:
	return _feeding != null and _feeding.on_skin()


func jaws_chew() -> bool:
	return _feeding != null and _feeding.chews()


## La chair est en bouche, pas encore avalée.
func jaws_full() -> bool:
	return _feeding != null and _feeding.full()


## Ce que le corps doit se déplacer pour que sa gueule atteigne ce point de chair (m) ; `INF` : plus que de petits
## pas, ou jamais. Cherche la pose : au geste, pas à chaque image.
func flesh_away(at: Vector3) -> float:
	var far := Vector2(at.x - rig.mouth_at.x, at.z - rig.mouth_at.z).length()
	if far > _length() + plan.hip_height:
		return INF
	var was := _feed_meat
	_feed_meat = true
	var shift := _feed_shift(at)
	var tall := _feed_tall(at)
	_feed_meat = was
	if not shift.is_finite() or shift.length() >= _length() or tall > 0.0:
		return INF
	return shift.length()


## Ce qui manque en hauteur à une tête en couronne, même tournée (m).
func _feed_tall(at: Vector3) -> float:
	if not _feeds_whole():
		return 0.0
	var band := _head_band()
	var short := maxf(band.x - at.y, at.y - band.y)
	return maxf(short - 0.4 * Feeding.contact_of(plan.hip_height), 0.0)


## Les hauteurs du monde que touche une bouche en couronne, tête tournée : de la plus basse à la plus haute.
func _head_band() -> Vector2:
	var arm := _head_arm()
	var long := arm.length()
	var rise := asin(clampf(arm.y / long, -1.0, 1.0))
	var neck := rig.shown[plan.head].origin.y
	return Vector2(
		neck + long * sin(maxf(rise - FEED_TURN, -1.4)), neck + long * sin(minf(rise + FEED_TURN, 1.4))
	)


## Jusqu'où une tête en couronne suit la peau qu'elle tient : la plus grande part de la traction que sa bouche atteint.
func _feed_within(tip: Vector3) -> Vector3:
	var most := maxf(_feed_lacks(_feed_at), FEED_SLIP * Feeding.contact_of(plan.hip_height))
	if _feed_lacks(tip) <= most:
		return tip
	var good := 0.0
	var bad := 1.0
	for k in 8:
		var middle := (good + bad) * 0.5
		if _feed_lacks(_feed_at.lerp(tip, middle)) <= most:
			good = middle
		else:
			bad = middle
	return _feed_at.lerp(tip, good)


## Ce qui manque à une bouche en couronne pour toucher `at` sans bouger les pieds, tête tournée et buste penché au
## mieux (m).
func _feed_lacks(at: Vector3) -> float:
	var long := _head_arm().length()
	var neck := rig.shown[plan.head].origin - Vector3(_feed_lent.x, 0.0, _feed_lent.y)
	var lean := _feed_lent
	var off := Vector3.ZERO
	for k in 8:
		var from := neck + Vector3(lean.x, 0.0, lean.y)
		off = at - from - _head_way(from, at) * long
		lean = (lean + Vector2(off.x, off.z)).limit_length(plan.hip_height * FEED_LEAN)
	return off.length()


## De l'articulation de la tête à la bouche, au repos.
func _head_arm() -> Vector3:
	var arm := rig.mouth_rest - plan.bones[plan.head].head
	return arm if arm.length() > 0.01 else Vector3(0.0, 0.0, 0.01)


## Vers où la bouche se tend pour `at`, depuis l'articulation `neck` : pas plus loin de l'avant que `FEED_TURN`.
func _head_way(neck: Vector3, at: Vector3) -> Vector3:
	var rest := Basis(Vector3.UP, motor.heading) * _head_arm().normalized()
	var way := (at - neck).normalized()
	var off := rest.angle_to(way)
	return way if off <= FEED_TURN else rest.slerp(way, FEED_TURN / off).normalized()


## Après la pose, avant d'écrire les os : la tête en couronne et tout ce qu'elle porte tournent ensemble vers la
## prise. Le coup d'œil du repos, que la pose ajoute toujours, y disparaît : il promenait la bouche de dix centimètres.
func _turn_head() -> void:
	_head_turned = false
	if _feeding == null or not _feeds_whole():
		return
	var share := _feeding.mouth_weight
	if share <= 0.0 or not _feeding.mouth_target.is_finite():
		return
	var shown := rig.shown
	var neck := shown[plan.head].origin
	var arm := rig.mouth_at - neck
	if arm.length() < 0.001:
		return
	var whole := Quaternion(arm.normalized(), _head_way(neck, _feeding.mouth_target))
	var turn := Basis(Quaternion.IDENTITY.slerp(whole, share))
	var held := PackedByteArray()
	held.resize(plan.bones.size())
	for i in range(plan.head, plan.bones.size()):
		var parent: int = plan.bones[i].parent
		if i != plan.head and (parent < 0 or held[parent] == 0):
			continue
		held[i] = 1
		shown[i] = Transform3D(turn * shown[i].basis, neck + turn * (shown[i].origin - neck))
	rig.mouth_at = neck + turn * arm
	_head_turned = true


## Direction (x, z) où l'appelant doit mener le corps pour que la bouche touche ; nulle quand le
## corps s'en charge (petits pas, demi-tour), quand il y est, et sans repas.
func feed_step() -> Vector2:
	return _feed_left if _feeding != null and _feeding.placing() else Vector2.ZERO


## Le point le plus proche de `near`, à la même hauteur, que la bouche atteint sans bouger les pieds
## de plus d'un petit pas. `near` si ce corps n'atteint cette hauteur nulle part.
func feed_spot(near: Vector3) -> Vector3:
	var shift := _feed_shift(near)
	var small := FEED_SMALL * plan.hip_height
	if not shift.is_finite() or shift.length() <= small:
		return near
	var short := shift - shift.normalized() * small
	return near - Vector3(short.x, 0.0, short.y)


## Déplacement du corps (x, z du monde), cap gardé, pour que sa bouche atteigne `at` ; `INF` : de
## nulle part. On cherche, dans le repère du corps, l'endroit atteint le plus proche de `at`, le long
## du cap puis dans l'axe, et on s'écarte du bord de ce qui est atteint.
func _feed_shift(at: Vector3) -> Vector2:
	var hip := plan.hip_height
	if _feeds_whole():
		# La tête tournée à la hauteur voulue, la bouche s'arrête devant ; l'élan fait le reste. Compté depuis le corps
		# d'aplomb : au repos son poids passe d'une patte à l'autre, et la tête va de côté avec lui. Une place lue
		# pendant qu'il penche d'un côté est fausse du double quand il penche de l'autre.
		var high := at.y - rig.shown[plan.head].origin.y
		var long := _head_arm().length()
		var flat := maxf(sqrt(maxf(long * long - high * high, 0.0)), 0.5 * long)
		flat += plan.bones[plan.head].head.z - plan.center.z + FEED_FORE * hip
		return Vector2(at.x, at.z) - motor.position - _ahead() * flat
	var spot := at - Vector3(motor.position.x, 0.0, motor.position.y)
	spot = spot * Basis(Vector3.UP, motor.heading)
	var front := rig.mouth_rest.z - plan.center.z + 0.6 * hip
	var step := FEED_SEEK * hip
	var from := clampf(spot.z, 0.0, front)
	for x: float in [clampf(spot.x, -0.3 * hip, 0.3 * hip), 0.0]:
		var there := func(z: float) -> bool: return _feed_reaches(Vector3(x, spot.y, z))
		for k in 2 * ceili(front / step) + 1:
			var way := 1.0 if k % 2 == 0 else -1.0
			var z := from + way * step * ceilf(k / 2.0)
			if z < 0.0 or z > front or not there.call(z):
				continue
			if k == 0:
				# Déjà atteint : un pas de moins ou de plus seulement si c'est au ras du bord.
				var less: bool = there.call(z - step)
				var more: bool = there.call(z + step)
				z += step * (float(more) - float(less))
			else:
				var deep := 0
				while deep < 4 and there.call(z + way * step * (deep + 1)):
					deep += 1
				# Venu de l'arrière, il s'arrête au bord et tend le cou ; s'il recule, il se dégage.
				# Une place étroite, ou un corps qui doit écarter les pattes : au milieu.
				var inside := deep / 2.0
				if deep == 4 and not rig.would_spread(motor, at):
					inside = 0.5 if way < 0.0 else 4.0
				z += way * step * inside
			var off := Vector2(spot.x - x, spot.z - z).rotated(-motor.heading)
			return off
	return Vector2.INF


## La bouche atteint-elle `spot`, dans le repère du corps ? Un peu plus près que le contact.
func _feed_reaches(spot: Vector3) -> bool:
	var at := Basis(Vector3.UP, motor.heading) * spot
	at += Vector3(motor.position.x, 0.0, motor.position.y)
	return rig.foresee(motor, at).distance_to(at) < 0.6 * Feeding.contact_of(plan.hip_height)


## Longueur du corps, de la croupe au bout de la tête.
func _length() -> float:
	return plan.bones[plan.head].tail.z - plan.bones[plan.trunk[0]].head.z


## Cherche où placer le corps pour cette prise, et qui l'y mène. Rend ce qui reste à parcourir (m).
func _feed_seek() -> float:
	var to := Vector2(_feed_at.x, _feed_at.z) - motor.position
	var error := absf(angle_difference(motor.heading, atan2(to.x, to.y)))
	# Une cible sur le côté ou derrière : il se tourne d'abord. Sous le ventre, il recule.
	_feed_turning = to.length() > _length() * 0.6
	_feed_turning = _feed_turning and error > (0.3 if _was_turning else FEED_FRONT)
	_was_turning = _feed_turning
	_feed_left = Vector2.ZERO
	if _feed_turning:
		_feed_for = Vector3.INF
		return error * plan.hip_height
	if _feed_for.distance_to(_feed_at) > 0.02 * plan.hip_height:
		_feed_for = _feed_at
		var shift := _feed_shift(_feed_at)
		# Hors d'atteinte d'où qu'il soit : il se tend quand même vers elle, puis renonce.
		_feed_place = motor.position + (shift if shift.is_finite() else Vector2.ZERO)
	var left := _feed_place - motor.position
	if left.length() < _feed_near():
		return 0.0
	if not _feed_ground(_feed_place):
		_feed_left = left.normalized()
		# L'appelant mène le corps : la place se cherche de nouveau à mesure.
		_feed_for = Vector3.INF
	return left.length()


## À combien de sa place le corps y est (m). La tête d'une couronne rattrape un centimètre.
func _feed_near() -> float:
	return (FEED_OFF if _feeds_whole() else 0.004) * plan.hip_height


## Le corps va seul jusqu'à `to` : moins d'une longueur de corps depuis le début de la prise, sur un
## sol sans marche, hors de l'eau profonde.
func _feed_ground(to: Vector2) -> bool:
	var hip := plan.hip_height
	if to.distance_to(_feed_from) > _length() or motor.flying or motor.swimming or motor.under:
		return false
	for part: float in [0.5, 1.0]:
		var floor_at := _floor_under(motor.position.lerp(to, part))
		if absf(floor_at - motor.floor_height) > 0.3 * hip * part + 0.05 * hip:
			return false
		if water_level - floor_at > FEED_WADE * hip:
			return false
	return true


## Les petits pas du repas : le corps glisse vers sa place, cap gardé, et ses pieds suivent.
func _feed_walk(delta: float) -> void:
	var goal := Vector2.ZERO
	var own := _feeding != null and _feeding.placing()
	own = own and _feed_for.distance_to(_feed_at) <= 0.02 * plan.hip_height
	if own and wish == Vector2.ZERO and not _feed_turning and _feed_left == Vector2.ZERO:
		var left := _feed_place - motor.position
		var pace := FEED_PACE * motor.walk_speed
		goal = left.limit_length(1.0) * 4.0
		goal = goal.limit_length(pace)
		if left.length() < _feed_near():
			goal = Vector2.ZERO
		elif goal.length() < 0.15:
			# Plus lent, les pieds ne suivraient plus.
			goal = goal.normalized() * minf(0.15, left.length() / delta)
	_feed_flow = _feed_flow.move_toward(goal, delta * 2.5 * sqrt(plan.hip_height))
	if goal == Vector2.ZERO and _feed_flow.length() < 0.15:
		_feed_flow = Vector2.ZERO
	rig.mouth_step = _feed_flow
	if _feed_flow == Vector2.ZERO:
		return
	var step := _feed_flow * delta
	var rest := _feed_place - motor.position
	if goal != Vector2.ZERO and step.dot(rest) >= rest.length_squared():
		# Ce pas atteindrait sa place ou la dépasserait : il s'y arrête, sans élan.
		step = rest
		rig.mouth_step = rest / delta
		_feed_flow = Vector2.ZERO
	motor.position += step
	body.shift_to(motor.position)


## Le geste donne à la pose où mettre la bouche.
func _feed_pose(delta: float) -> void:
	var center := Vector3(motor.position.x, rig.root_at().y, motor.position.y)
	var away := _feed_seek() if _feeding.placing() else 0.0
	if _feed_flow != Vector2.ZERO:
		away = maxf(away, 0.001)
	var whole := _feeds_whole()
	if _feeding.placing():
		_feed_ease = 1.0
	elif jaws_on_skin() and not whole and rig.mouth_gap > FEED_SLIP * _feeding.contact_range():
		_feed_ease = move_toward(_feed_ease, 0.0, FEED_YIELD * delta)
	# À la nage, aucune patte ne se pose : l'attendre retardait chaque gorgée de quatre secondes.
	var braced := rig.mouth_ready or motor.swimming or whole
	var gap := rig.mouth_gap
	if whole:
		gap = rig.mouth_at.distance_to(_feed_at)
	_feeding.advance(delta, rig.mouth_at, gap, braced, center, motor.heading, away)
	rig.mouth_target = Vector3.INF if whole else _feeding.mouth_target
	rig.mouth_weight = 0.0 if whole else _feeding.mouth_weight
	# Une couronne mène sa bouche elle-même, sans cible : dès le premier regard, son corps cesse de se balancer.
	rig.mouth_brace = _feeding.active() if whole else _feeding.brace
	if whole:
		# Un regard de côté emporterait toute la couronne.
		rig.look_target = _feed_at if _feeding.aims() else Vector3.INF
	elif _feeding.look != Vector3.INF:
		rig.look_target = _feeding.look


func _ahead() -> Vector2:
	var way := motor.forward()
	return Vector2(way.x, way.y)


## L'élan du repas de chair, avant la pose : en arrière quand il tire ; en avant, vers la prise, pour une tête
## en couronne. Rendu après la pose (`advance`).
func _feed_lend(delta: float) -> void:
	var goal := Vector2.ZERO
	if _feed_meat and _feeding != null and _feeding.mouth_target.is_finite():
		if is_crowned():
			var at := _feeding.mouth_target
			var neck := rig.shown[plan.head].origin
			var to := at - neck - _head_way(neck, at) * _head_arm().length()
			goal = (Vector2(to.x, to.z) + _feed_lent) * _feeding.mouth_weight
		else:
			var ease_by := clampf(_feed_ease * 2.0 - 1.0, 0.0, 1.0)
			goal = -_ahead() * plan.hip_height * FEED_LEAN * _feeding.haul * ease_by
	goal = goal.limit_length(plan.hip_height * FEED_LEAN)
	var follow := FEED_GRIP if jaws_on_skin() and is_crowned() else FEED_LEND
	_feed_lent = _feed_lent.lerp(goal, 1.0 - exp(-follow * delta))
	if goal == Vector2.ZERO and _feed_lent.length() < 0.0005 * plan.hip_height:
		_feed_lent = Vector2.ZERO


func _lend(off: Vector2) -> void:
	motor.position += off
	body.shift_to(motor.position)


func jump() -> void:
	if _carcass != null:
		return
	if motor.jump():
		_voice.cry("alert")
		_skin.startle(0.8)


func cry(emotion: String) -> void:
	if _carcass != null:
		return
	_voice.cry(emotion)
	_skin.call_out()


## Le corps meurt et tombe (spec 034), sur le flanc `side` (−1 le gauche, 1 le droit), pour finir en
## `rest`, au sol. Sans effet sur un corps déjà mort.
func die(side: int, rest: Vector3, seed: int) -> void:
	if _mourn():
		_carcass.die(rig, motor, side, rest, seed, get_world_3d().direct_space_state)
		if not _carcass.is_dead():
			# Le pont a refusé : le corps reste en vie, plutôt que figé debout.
			_carcass = null


## Une carcasse revient à portée : couchée tout de suite, à la place du corps.
func lie_dead(side: int, seed: int) -> void:
	if _mourn():
		motor.floor_height = _floor_under(motor.position)
		_carcass.lie_dead(rig, motor, side, seed, get_world_3d().direct_space_state)
		if not _carcass.is_dead():
			_carcass = null
			return
		_write_pose()
		_carcass.hush(_skin, _voice)


## Le mort, pour qui le mord et le tire (spec 054) ; nul sur un vivant.
func carcass() -> Carcass:
	return _carcass


func is_settled() -> bool:
	return _carcass != null and _carcass.is_settled()


## Ce que la règle a laissé de ce corps couché : sa ligne de `HerdSim.carcasses()`, quand `count` bouge.
## `at_once` : une carcasse retrouvée, déjà maigre. Une fois entamé, ce corps ne resservira pas (`move_to`).
func show_bites(row: Dictionary, at_once := false) -> void:
	if open_wounds(row.get("id", 0)):
		_carcass.mark(row, _skeleton.global_transform, at_once)


## La peau de ce corps se prépare à être pincée et ouverte ; `number` : celui de la carcasse. Faux sur un vivant.
func open_wounds(number: int) -> bool:
	return is_settled() and _carcass.open(_skin, plan, _skeleton, feet_mesh, number, body)


## Où poser la gueule pour manger ce corps, depuis `from` ; `INF` sur un vivant.
func feeding_point(from: Vector3) -> Vector3:
	return _carcass.feeding_point(from) if _carcass != null else Vector3.INF


func lying_frame() -> Dictionary:
	return _carcass.lying_frame() if _carcass != null else {}


## L'origine du monde a bougé : le pont garde les places du mort et celles des chairs
## (`world/rebase.gd`).
func shift_carcass(by: Vector3) -> void:
	_flesh.shift_origin(by)
	if _carcass != null:
		_carcass.shift_origin(by)


func _mourn() -> bool:
	if _carcass != null:
		return false
	var made := Carcass.new()
	if not made.setup(body, rig, feet_mesh):
		return false
	_carcass = made
	_feeding = null
	_head_turned = false
	shiver = 0.0
	return true


## Une image d'un corps mort : la chute, puis ses voiles qui se posent, puis plus rien.
func _rest_in_place(delta: float) -> void:
	if _carcass.advance(rig, delta, get_world_3d().direct_space_state):
		motor.speed = 0.0
		_flesh.follow(rig, delta)
		_skin.wobble(_flesh.lag, _flesh.near, _flesh.far)
		_drape(_weather_step(delta), delta)
		_write_pose()
		_carcass.carry(_skeleton.global_transform)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var port := get_viewport()
		_skin.sight(camera, port.get_visible_rect().size.y * maxf(port.scaling_3d_scale, 1.0))
	_carcass.hush(_skin, _voice)


func advance(delta: float) -> void:
	Clock.start()
	if _carcass != null:
		_rest_in_place(delta)
		return
	_feed_walk(delta)
	motor.floor_height = _floor_under(motor.position)
	if water_level > -INF:
		body.set_pool(water_level, bed_level)
		_pooled = true
	elif _pooled:
		body.set_pool(-INF, -INF)
		_pooled = false
	body.steer(climb, flap, brake)
	if _feeding != null and _feeding.placing() and _feed_turning and wish == Vector2.ZERO:
		motor.advance(Vector2(_feed_at.x, _feed_at.z) - motor.position, 0.0, delta)
	else:
		motor.advance(wish, wish_speed, delta)
	Clock.mark(&"motor")
	var camera := get_viewport().get_camera_3d()
	var away := 0.0
	var seen := true
	var light := false
	var hidden := false
	if not _asked:
		_asked = true
		skip_unseen = not OS.get_cmdline_user_args().has("--unseen=all")
	if camera and not _is_player():
		var middle := global_position + Vector3.UP
		away = camera.global_position.distance_to(middle)
		seen = _in_view(camera, middle)
		if away > UNSEEN_AWAY:
			light = away > FAR_AWAY or not seen
		hidden = skip_unseen and not seen and not _on_some_screen(middle)
	# Régime allégé : on saute cette image si la suivante rattrape sans dépasser `LONG_STEP`.
	# Un corps qui revient à l'écran est posé tout de suite.
	var back := _hidden and not hidden
	_hidden = hidden
	# La pose du pont coûte trop peu pour en sauter une.
	var posed := not light or rig.rust != null or _owed > 0.0 or back
	posed = posed or delta * 2.0 > LONG_STEP + 0.001
	_owed += delta
	var step := _owed
	Clock.mark(&"view")
	var feeding := _feeding != null and _feeding.active()
	if feeding:
		_feed_pose(delta)
	if _feed_meat:
		_feed_lend(delta)
	var lent := _feed_lent
	if lent != Vector2.ZERO:
		_lend(lent)
	if posed:
		rig.advance(motor, step)
		_turn_head()
		_owed = 0.0
	# On halète quand le souffle baisse, pas seulement quand on court.
	var effort := clampf(motor.speed / motor.top_speed, 0.0, 1.0)
	if motor.flying:
		effort = motor.flap
	effort = maxf(effort, maxf(1.0 - motor.breath, parched * 0.85))
	_winded = maxf(effort, _winded - delta * 0.09)
	_breath += delta * lerpf(1.6, 9.0, maxf(effort, _winded * 0.8)) / sqrt(plan.hip_height)
	if not light and not hidden:
		var deep := lerpf(0.016, 0.034, maxf(effort, _winded) * maxf(effort, _winded))
		_sigh = sin(_breath) * deep * plan.hip_height
		_skin.live(_sigh, _full_tone())
		# Il rend l'air quand le flanc redescend.
		if not (motor.swimming or motor.under):
			_skin.exhale(cos(_breath) < 0.0, _cold(), _winded)
	elif not hidden and _sigh != INF:
		# De loin, le souffle s'arrête où il en était, mais les muscles jouent encore sous la peau.
		_skin.live(_sigh, _full_tone())
	Clock.mark(&"skin.live")
	_land(delta)
	if hidden:
		# Le nœud suit quand même : le son en part, et c'est lui qu'on cherche dans le champ.
		position = Vector3(motor.position.x, rig.root_at().y - 1.0, motor.position.y)
	elif posed:
		if back:
			_flesh.skip()
		_flesh.follow(rig, step)
		Clock.mark(&"soft.follow")
		_skin.wobble(_flesh.lag, _flesh.near, _flesh.far)
		Clock.mark(&"skin.wobble")
	# Ce qui surgit dans le regard met en alerte.
	if rig.look_target != Vector3.INF and _watched != Vector3.INF:
		var leap := rig.look_target.distance_to(_watched) / maxf(delta, 0.001)
		if leap > 40.0:
			_skin.startle(0.5)
	_watched = rig.look_target
	var drift := motor.forward() * motor.speed
	var rain := _weather_step(delta)
	Clock.mark(&"weather")
	# Des ailes vues de loin gardent leur drapé : leurs os ne suivraient pas le corps.
	var draped := not hidden and (not light or (seen and _sheet != null))
	if draped and posed:
		_drape(rain, step)
	var air := wind - Vector3(drift.x, motor.rise, drift.y)
	var jolt := Vector2(_jolt, _jolt_force)
	if not hidden:
		_skin.weather(soak, water_level, _night, _squash, air, jolt)
	Clock.mark(&"skin.weather")
	var nape := (eye_point() - _nape) / maxf(delta, 0.001)
	_nape = eye_point()
	if not light and not hidden:
		_skin.stir(delta, effort, _breath, Vector3(drift.x, motor.rise, drift.y), nape, wind)
	Clock.mark(&"skin.stir")
	if camera:
		if not hidden:
			var port := get_viewport()
			_skin.sight(camera, port.get_visible_rect().size.y * maxf(port.scaling_3d_scale, 1.0))
		var heard := camera.global_position.distance_to(eye_point())
		_voice.volume_db = -6.0 - 20.0 * log(maxf(heard / 5.0, 1.0)) / log(10.0)
	Clock.mark(&"voice")
	if posed and not hidden:
		_write_pose(draped)
	if lent != Vector2.ZERO:
		_lend(-lent)
	# Après les os : la charnière suit la tête posée. Un geste fini referme tout, même si le corps
	# était hors champ à sa dernière image.
	if _feeding != null and not hidden:
		_skin.jaw(_feeding.jaw.x, _feeding.jaw.y)
		_skin.gulp(_feeding.gulp.x, _feeding.gulp.y)


## Le tonus de chaque os, complété de zéros jusqu'à la taille du tableau du shader.
func _full_tone() -> PackedFloat32Array:
	var tone := rig.tone()
	if tone.size() == TONES:
		return tone
	for i in mini(tone.size(), TONES):
		_tone[i] = tone[i]
	return _tone


## Le corps du joueur est celui que la scène désigne comme tel : toujours à plein régime.
func _is_player() -> bool:
	return get_parent() != null and get_parent().get("player") == self


## Le corps, pris large, touche le champ de la caméra.
func _in_view(camera: Camera3D, middle: Vector3) -> bool:
	var reach := maxf(span() * 0.5, plan.hip_height * 3.0) + 1.0
	for side: Plane in _field(camera):
		if side.distance_to(middle) > reach:
			return false
	return true


static func _field(camera: Camera3D) -> Array[Plane]:
	var now := Engine.get_process_frames()
	var id := camera.get_instance_id()
	var kept: Array = _fields.get(id, [])
	if kept.is_empty() or kept[0] != now:
		kept = [now, camera.get_frustum()]
		_fields[id] = kept
	return kept[1]


static func _eyes_of(tree: SceneTree) -> Array[Camera3D]:
	if not _listening:
		_listening = true
		for found in tree.root.find_children("*", "Camera3D", true, false):
			_cameras.append(found)
		tree.node_added.connect(
			func(node: Node) -> void:
				if node is Camera3D and not _cameras.has(node):
					_cameras.append(node)
		)
	return _cameras


## Une caméra en service peut montrer ce corps ou son ombre : le corps pris large, puis le même
## balayé le long de chaque soleil jusqu'au sol, contre les faces du champ de chaque caméra
## (écran, portraits de la portée, aperçus).
func _on_some_screen(middle: Vector3) -> bool:
	var now := Engine.get_process_frames()
	var stale := now - _suns_at > 600
	for sun in _suns:
		stale = stale or not is_instance_valid(sun)
	if stale:
		_suns_at = now
		_suns.clear()
		for found in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
			_suns.append(found)
		_cameras = _cameras.filter(is_instance_valid)
		_fields.clear()
	var reach := maxf(span() * 0.5, plan.hip_height * 3.0) + 1.0
	var high := maxf(middle.y - motor.floor_height, 0.0) + reach
	# Le corps, puis le bout de chacune de ses ombres.
	var ends: Array[Vector3] = [middle]
	for sun in _suns:
		if not (sun.shadow_enabled and sun.is_visible_in_tree() and sun.light_energy > 0.0):
			continue
		var way := -sun.global_basis.z
		if way.y < -0.001:
			ends.append(middle + way * minf(high / -way.y, 400.0))
	var world := get_world_3d()
	for camera in _eyes_of(get_tree()):
		if not is_instance_valid(camera) or not camera.is_inside_tree():
			continue
		if not camera.current or camera.get_world_3d() != world:
			continue
		var faces := _field(camera)
		for end in ends:
			var out := false
			for side: Plane in faces:
				if side.distance_to(middle) > reach and side.distance_to(end) > reach:
					out = true
					break
			if not out:
				return true
	return false


## Le sol que la simulation connaît sous le corps ; elle en a besoin pour finir un saut.
func _floor_under(at: Vector2) -> float:
	if motor.swimming and water_level > -INF and bed_level > -INF:
		# À flot, le décor a donné le fond. Un rayon s'arrêterait sur le plan que la rive pose sous sa
		# surface, à une profondeur de patte : un corps au tirant d'eau plus grand se tiendrait dessus.
		return bed_level
	# D'au-dessus du relief (voir `Rig.CAST_REACH`). Sous l'eau, du corps : le plan qui porte les
	# nageurs est au-dessus de lui, et c'est le fond qui compte.
	var from := Vector3(at.x, rig.root_at().y, at.y)
	_ray.to = from + Vector3.DOWN * 400.0
	from.y += plan.hip_height if motor.under else Rig.CAST_REACH
	_ray.from = from
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit:
		return motor.floor_height
	var ground: float = hit.position.y
	if motor.air != Motor.Air.FLIGHT and not (motor.swimming or motor.under):
		# Plus bas que ce qu'une pente de 65° explique : le corps est dessous.
		var root := rig.root_at()
		var behind := Vector2(root.x, root.z).distance_to(at)
		if root.y < ground - plan.hip_height - 2.2 * behind:
			_surface()
	return ground


## Repose tout de suite sur le relief un corps passé dessous : ses pieds, déjà posés, y resteraient
## jusqu'à leur prochain pas. Le mouvement continue, il n'y a ni chute ni arrêt.
func _surface() -> void:
	var fresh := Rig.new()
	for link: Dictionary in rig.footfall.get_connections():
		fresh.footfall.connect(link["callable"])
	fresh.flesh = rig.flesh
	fresh.trace = rig.trace
	fresh.stands_tall = stands_tall
	fresh.links_hocks = links_hocks
	fresh.look_target = rig.look_target
	fresh.drive = rig.drive
	rig = fresh
	rig.setup(plan, motor, get_world_3d().direct_space_state)
	_fit_mouth()
	_veils.rebind(rig)


## Ce qu'une caméra ou un son a besoin de savoir du déplacement. `mode` : « ground », « jump »,
## « fly », « swim » ou « dive » ; vitesses en m/s, `altitude` au-dessus du sol ou de l'eau.
func travel() -> Dictionary:
	var mode := "ground"
	if motor.flying:
		mode = "fly"
	elif motor.under:
		mode = "dive"
	elif motor.swimming:
		mode = "swim"
	elif motor.air == Motor.Air.FLIGHT:
		mode = "jump"
	return {
		"mode": mode,
		"speed": motor.airspeed if motor.flying else motor.speed,
		"rise": motor.rise,
		"altitude": motor.altitude,
		"bank": motor.bank,
		"pitch": motor.pitch,
		"flap": motor.flap,
		"stall": motor.stall,
		"lungs": motor.lungs,
	}


## La lueur du vivant suit les réserves : 1 rassasié, moins quand le ventre est vide.
func glow(vigor: float) -> void:
	_skin.vigor(vigor)


## Envergure, voiles déployées, en mètres ; 0 sans ailes.
func span() -> float:
	if _span >= 0.0:
		return _span
	var out := 0.0
	for wing in plan.wings:
		var reach := 0.0
		var chains: Array = [wing.spar]
		chains.append_array(wing.rays)
		var spar := 0.0
		for i: int in wing.spar:
			spar += plan.bones[i].length()
		for chain: Array in wing.rays:
			var ray := 0.0
			for i: int in chain:
				ray += plan.bones[i].length()
			reach = maxf(reach, spar + ray)
		out = maxf(out, reach * 2.0)
	if plan != null:
		_span = out
	return out


func eye_point() -> Vector3:
	return rig.eye_point()


## Le milieu des yeux, dans le monde, à la pose de cette image : là où se met la vue sous l'eau. À lire après
## `advance`. Un corps sans yeux voit par le bout du museau.
func sight_point() -> Vector3:
	var pose: Array[Transform3D] = rig.pose
	if _sight_bone < 0 or _sight_bone >= pose.size():
		return rig.eye_point()
	return pose[_sight_bone] * (plan.bones[_sight_bone].rest.affine_inverse() * _sight)


## La première paire : le premier œil et son reflet sur le même os ; sans reflet, lui seul.
func _find_sight(eyes: Array) -> void:
	_sight_bone = plan.head
	_sight = plan.muzzle
	if eyes.is_empty():
		return
	var first: Dictionary = eyes[0]
	_sight_bone = int(first.get("bone", plan.head))
	_sight = first["center"]
	var mirrored := Vector3(-_sight.x, _sight.y, _sight.z)
	var near := maxf(float(first["radius"]) * 0.5, 0.001)
	for eye: Dictionary in eyes:
		var at: Vector3 = eye["center"]
		if int(eye.get("bone", plan.head)) == _sight_bone and at.distance_to(mirrored) < near:
			_sight = (_sight + at) * 0.5
			return


func _find_mast(eyes: Array) -> void:
	plan.mast = -1
	if eyes.is_empty():
		return
	var bone := int(eyes[0].get("bone", plan.head))
	for eye: Dictionary in eyes:
		if int(eye.get("bone", plan.head)) != bone:
			return
	if plan.carried.has(bone) and plan.bones[bone].direction().y > 0.7:
		plan.mast = bone


## Les palmures des pieds touchent le sol comme la plante : elles s'ajoutent au maillage que lisent
## les empreintes (seules celles que porte l'os d'un pied y comptent).
func _sole_webs(veils: Dictionary) -> void:
	if veils.is_empty():
		return
	var first: int = feet_mesh["vertices"].size()
	feet_mesh["web_from"] = first
	for key: String in ["vertices", "bones", "weights"]:
		feet_mesh[key] = feet_mesh[key] + veils[key]
	var shifted: PackedInt32Array = veils["indices"].duplicate()
	for i in shifted.size():
		shifted[i] += first
	feet_mesh["indices"] = feet_mesh["indices"] + shifted


func _build_skeleton() -> void:
	add_child(_skeleton)
	for i in plan.bones.size():
		var bone := plan.bones[i]
		_skeleton.add_bone("os_%d" % i)
		var local := bone.rest
		if bone.parent >= 0:
			_skeleton.set_bone_parent(i, bone.parent)
			local = plan.bones[bone.parent].rest.affine_inverse() * bone.rest
		_skeleton.set_bone_rest(i, local)


## La voix vient du corps : la masse donne la hauteur, le cou et la tête le conduit vocal.
func _build_voice() -> void:
	var neck := 0.0
	for i in plan.neck:
		neck += plan.bones[i].length()
	var measures := {
		"mass_kg": motor.mass,
		"neck_m": neck,
		"head_m": plan.bones[plan.head].length(),
		"preset": _look["voice"],
	}
	add_child(_voice)
	_voice.setup_from_body(measures, species_seed, individual_seed)


## Ce que la voix doit savoir de l'état du corps (faim, froid, peur, fatigue).
func set_voice_state(d: Dictionary) -> void:
	if _voice.body != null:
		_voice.set_state(d)


func _write_pose(wings := true) -> void:
	Clock.start()
	var at := Vector3(motor.position.x, rig.root_at().y - 1.0, motor.position.y)
	position = at
	if shiver > 0.0:
		# Le corps tremble par salves : le squelette de calcul n'en sait rien.
		var clock := Time.get_ticks_msec() * 0.001
		var burst := 0.35 + 0.65 * maxf(sin(clock * 2.1), 0.0)
		var jolt := Vector3(sin(clock * 97.0), sin(clock * 113.0) * 0.4, sin(clock * 89.0))
		position += jolt * shiver * burst * plan.hip_height * 0.012
	if rig.rust != null:
		# Le pont pose lui-même les os qu'il vient de calculer.
		rig.rust.call("write", _skeleton, at)
		if _head_turned:
			var skull := plan.head
			var under: int = plan.bones[skull].parent
			var bent := rig.shown[skull].basis
			if under >= 0:
				bent = rig.shown[under].basis.inverse() * bent
			_skeleton.set_bone_pose_rotation(skull, bent.get_rotation_quaternion())
	else:
		var inverses: Array[Transform3D] = []
		for i in plan.bones.size():
			var whole := rig.shown[i]
			whole.origin -= at
			inverses.append(whole.affine_inverse())
			var parent := plan.bones[i].parent
			var local := whole if parent < 0 else inverses[parent] * whole
			_skeleton.set_bone_pose_position(i, local.origin)
			_skeleton.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
	Clock.mark(&"write.bones")
	if wings:
		_veils.write_bones(_skeleton, rig, at)
		Clock.mark(&"write.veils")
