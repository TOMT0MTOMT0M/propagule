extends "res://world/herd_floor.gd"
## Les bêtes du monde ouvert, à l'écran. Les règles (`HerdSim`, en Rust) disent lesquelles vivent
## autour du joueur et ce que chacune veut : un cap, une allure de 0 à 1, une posture, un regard.
## Ici, le corps suit cette intention par son `Walker`, sur le sol vu, et rend sa place réelle.
## Aucune conduite ici (`docs/systemes/troupeaux.md`).
##
## Cinq appels du monde : `open`, puis à chaque image `part` et `step_aside`, avant que le joueur
## avance, et `follow`, après ; et `recentre` avec l'origine.
## Une bête n'apparaît que prête, et hors de la vue du joueur ou loin de lui. `--no-herds` : aucune.
## `--peaceful` : aucune espèce qui attaque, pour les preuves.

## Un coup vient d'atteindre le joueur, une fois par coup. Ce qu'il coûte est à la règle.
signal struck(species: int, id: int)
## Une morsure du joueur vient de finir, une fois chacune, avant que les corps bougent. `outcome` :
## 0 manquée, 1 glisse, 2 blesse, 3 tue, 4 la bête se débat ; `id` : -1 si rien n'est touché.
signal bitten(outcome: int, species: int, id: int)

## Ce que rend `recalled` : rien à relire, relu, abîmé, d'un jeu plus récent, ou relu sauf `worn`.
enum { NOTHING, READ, DAMAGED, NEWER, WORN }
## D'où vient un corps (`HerdSim.origin`).
enum { UNKNOWN, DRAWN, KEPT, REPLACED, OUT_OF_REACH }

const Creature := preload("res://locomotion/creature.gd")
const HerdStance := preload("res://world/herd_stance.gd")
const HerdTable := preload("res://world/herd_table.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const OpenBodies := preload("res://world/open_bodies.gd")
const OpenLakes := preload("res://world/open_lakes.gd")
const OpenLyingBodies := preload("res://world/open_lying_bodies.gd")
const OpenTrunks := preload("res://world/open_trunks.gd")
const Rebase := preload("res://world/rebase.gd")
const HerdVoices := preload("res://audio/voice/herd_voices.gd")
const HerdSteps := preload("res://audio/voice/herd_steps.gd")

## Taille du corps du joueur à laquelle le grain des peaux se règle (`species_shot.gd`).
const PLAYER_SIZE := 0.85
## Un corps prêt peut apparaître sous les yeux du joueur au-delà de cette distance (m).
const UNNOTICED := 80.0
## `rebase.gd` prend une place à moins de 60 m de l'origine pour une direction : pas plus loin.
const FARTHEST := 600.0
## Saut du joueur entre deux images qui ne peut être qu'un voyage (m).
const LEAP := 30.0
## Secondes entre deux demandes d'espèces.
const ASK_EVERY := 1.0
## Numéro du joueur pour la règle (`core_sim::herds::PLAYER`).
const PLAYER := 0xFFFFFFFF
## Issues d'une morsure que le corps mordu montre : blessée, et elle se débat (`bitten`).
const WINCES: Array[int] = [2, 4]
## Ce que l'image lit d'une carcasse ; le reste va tel quel à qui le demande (`carcass`). Ni place
## ni cap : la fiche les a.
const LAID: Array[String] = ["day", "side", "seed"]
## Une morte se pose avant une vivante qui n'est pas plus près qu'elle de tant (m).
const BEFORE := 5.0
const STEP_MM := int(OpenGround.STEP) * 1000
## Posture que rend `HerdSim.step`.
const GRAZE := 0
## Fuite, charge, chasse : elle voit venir un long tronc (`OpenTrunks.lead`).
const RUSHING: Array[int] = [3, 5, 6]
## Charge, chasse : elle court sur celui qu'elle regarde.
const PRESSING: Array[int] = [5, 6]
## Une prise d'herbe, puis la suivante un peu plus loin : bouchées avant de changer de touffe.
const MOUTHFULS := 2
## Après la pose d'une bête, repos de tant de fois ce qu'elle a coûté : une ailée prend 130 ms, et
## un groupe entier posé d'affilée gelait l'image une seconde.
const REST := 4.0
## Le repos se raccourcit pour une bête attendue à moins de tant de mètres, jusqu'à une fois son
## coût : passé `UNNOTICED`, elle ne pourrait plus se poser sous les yeux du joueur.
const HURRY := 110.0
## Moins d'eau que cela ne mouille pas une bête (m).
const WET := 0.02
## Une bête qui n'a trouvé aucune place libre parmi les bois n'en recherche pas avant ce temps (ms)
## : chaque recherche essaie des centaines de places.
const CROWDED := 500
## Une place par origine d'un corps, `UNKNOWN` en tête.
const ORIGINS: Array[String] = ["unknown", "drawn", "read again", "replaced", "sheet unusable"]


## Une espèce : de quoi en faire naître une bête, et le premier corps, qui calcule la peau.
class Kind:
	var entry := {}
	var look := {}
	var first: Creature
	var ready := false


class Beast:
	extends OpenBodies.Guest
	## Posée dans le monde ; faux tant qu'elle attend sa peau ou une place hors de vue.
	var placed := false
	## Sans sol sous ses pieds, ou le temps que son duvet pousse, elle marche sans être dessinée.
	var unseen := false
	var downy := false
	## Pas de nouvelle recherche de place libre avant cette heure (ms).
	var barred := 0
	## Seul un bois l'empêche de se montrer là où elle est : ni le regard du joueur, ni un corps.
	var wooded := false
	## La touffe visée ; `INF` : elle ne broute pas. Bouchées prises là.
	var tuft := Vector3.INF
	var eaten := 0
	var stance: HerdStance
	## Sa dernière fiche (`HerdSim.step`).
	var told := {}
	## Elle tombe ou gît : plus rien ne la mène, et son corps ne resservira pas à une vivante.
	var dead := false
	## Le jour de cette mort : revenue, puis tuée encore, elle a le même numéro et un autre corps.
	var day := 0
	## Morte que le pont n'a pas su coucher : son corps se tiendrait debout, on ne le montre pas.
	var shapeless := false
	## Le pont a refusé de la coucher sous les yeux du joueur : on ne le lui redemande pas.
	var refused := false

	func swallow(step: StringName, _at: Vector3) -> void:
		eaten += int(step == &"swallow" or step == &"miss")


## Mesure : durée du dernier pas des règles, et du plus long (µs).
var spent := 0
var worst := 0
## La nuit (0 à 1), donnée par le monde : les contacts s'espacent, les peaux mouillées brillent
## moins.
var night := 0.0
## Menu de debug : aucune bête ; bêtes arrêtées ; secondes pendant lesquelles elles peuvent
## apparaître sous les yeux du joueur (groupe posé à la demande).
var off := false
var frozen := false:
	set(on):
		frozen = on
		_hero_was = Vector2.INF
var at_once := 0.0
## Appelé avec les fiches avant qu'on les suive, pour la preuve (`open_bodies_proof.gd`).
var witness := Callable()
## Les pas des bêtes posées ; muets tant que le monde ne leur a pas donné ses sons (`setup`).
var steps: HerdSteps
## Les lacs et les vasques ; nul dans un banc : seule la mer compte alors. Posés avant `open`.
var lakes: OpenLakes
## Une image de règles que personne ne voit (`open_night.gd`) : ni son, ni bête nouvelle.
var hushed := false
## Le bruit des coups et des chutes (`bite_sound.gd`), pris au monde ; nul : muet.
var bites: Node
## L'eau que les bêtes remuent (`landscape/water_stir.gd`), posée avant `open` ; nul : sans ondes.
var stir: Node3D
## Les arbres et les bois couchés, qui arrêtent une bête comme le joueur ; nul : elle les traverse.
var trunks: OpenTrunks
## L'allure choisie pour cette vie (0 calme, 1 vive, 2 rude), posée avant `open`.
var temper := 1

var _hero: Creature
var _sim: RefCounted
## Numéro d'espèce -> `Kind`, et numéro de bête -> `Beast`.
var _kinds := {}
var _beasts := {}
var _since_ask := ASK_EVERY
## L'image de la dernière recherche d'une place parmi les bois : une seule par image, toutes bêtes
## confondues.
var _sought_at := -1
## Coût de la dernière pose (µs), son heure et son image : la suivante attend (`_is_rested`).
var _rest := 0.0
var _set_at := 0
var _set_frame := -2
var _hero_was := Vector2.INF
## Le joueur est couché à la halte (`open_life.gd`, `now.camping`).
var _hero_lies := false
## Les carcasses que tient la règle, telles qu'elle les dit (`HerdSim.carcasses`), par numéro de
## bête : à lire, jamais à changer.
var _dead := {}
## Le compteur de la règle quand `_dead` a été lu (`HerdSim.flesh_count`) ; -1 : à lire.
var _dead_count := -1
## Celles qui mangent une carcasse (spec 054, D2).
var _table := HerdTable.new()
var _voices: HerdVoices
var _bodies: OpenLyingBodies


func _ready() -> void:
	# Le monde a ses sons avant ses bêtes ; un banc n'en a pas.
	var sound: Variant = get_parent().get("_sound")
	if sound != null:
		bites = sound.get("bites")


## `country` : le pays de la partie (`CountrySim`), déjà ouvert, où la règle lit la graine, le jour
## et la nuit.
## `recipe` : celle du joueur au départ, dont dépend la taille des espèces. `kept_before` : les
## espèces que la partie garde (`kept`), ou vide.
func open(
	land: OpenLand,
	hero: Creature,
	country: RefCounted,
	world_seed: int,
	site: String,
	recipe: PackedByteArray,
	kept_before := ""
) -> void:
	_land = land
	_hero = hero
	_bodies = OpenLyingBodies.new(land)
	_forget_dead()
	_voices = HerdVoices.new()
	add_child(_voices)
	_voices.setup(world_seed)
	steps = HerdSteps.new()
	add_child(steps)
	_voices.voiced.connect(steps.make_way)
	if not are_wanted():
		if not "--no-herds" in OS.get_cmdline_user_args():
			push_warning("HERDS: HerdSim is missing from the bridge, no beast")
		return
	if country == null:
		push_warning("HERDS: no country, no beast")
		return
	_sim = ClassDB.instantiate("HerdSim")
	# Un pont d'avant cette règle ouvre en Vive.
	if _sim.has_method("set_temper"):
		_sim.call("set_temper", temper)
	var known := bytes_of(kept_before)
	if not _sim.call("open", land.ground.source, country, site, recipe, is_peaceful(), known):
		push_warning("HERDS: no fauna for this world")
		_sim = null
	elif _sim.has_method("set_deadly") and _sim.has_method("carcasses"):
		# Sans carcasses à lire, une bête tuée n'aurait ni flanc ni jour.
		_sim.call("set_deadly", true)


## Ce monde a des bêtes : ni `--no-herds`, ni un pont sans elles.
static func are_wanted() -> bool:
	return not "--no-herds" in OS.get_cmdline_user_args() and ClassDB.class_exists("HerdSim")


static func is_peaceful() -> bool:
	return "--peaceful" in OS.get_cmdline_user_args()


## La robe d'une espèce (`HerdSim.body`), telle que la porte toute bête de ce monde.
static func look_of(entry: Dictionary, hero: Creature) -> Dictionary:
	# Le joueur du premier jour : la peau ne suit pas celui d'aujourd'hui.
	var player_g: float = entry.get("player_g", hero.motor.mass * 1000.0)
	var share := float(entry["mass_g"]) / player_g
	var look := Looks.species(entry, PLAYER_SIZE * pow(share, 1.0 / 3.0))
	# Vue de loin : sa peau vient avec des niveaux de détail.
	look["pattern"]["levels"] = true
	return look


## Un texte qui n'est pas du base64 part tel quel : la règle le dira abîmé, sans erreur du moteur.
static func bytes_of(text: String) -> PackedByteArray:
	var base64 := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if text.length() % 4 != 0 or base64.search(text) == null:
		return text.to_utf8_buffer()
	return Marshalls.base64_to_raw(text)


## Ce qu'`open` a lu des espèces de la partie.
func recalled() -> int:
	if _sim == null or not _sim.has_method("recalled"):
		return NOTHING
	return _sim.call("recalled")


## Les espèces dont la fiche gardée ne se lisait pas.
func worn() -> PackedInt32Array:
	return _sim.call("worn")


## Les espèces bâties pour ce monde, à écrire avec la partie. Vide sans faune.
func kept() -> String:
	if _sim == null or not _sim.has_method("kept"):
		return ""
	return Marshalls.raw_to_base64(_sim.call("kept"))


## Une image, avant que le joueur avance : les corps ne se traversent pas. `life` : l'état de la vie
## (`open_life.gd`, `now`) ; `trunks` : ce qui arrête le joueur, ou nul.
func part(delta: float, life: Dictionary, trunks: Node3D) -> void:
	_hero_lies = life.get("camping", false)
	# Un pont d'avant cette règle laisse passer.
	if _sim == null or off or not _sim.has_method("part"):
		if _bodies != null:
			_bodies.let_go(_hero)
		return
	var guests := {}
	for id: int in _beasts:
		var beast: Beast = _beasts[id]
		if beast.placed and not beast.unseen:
			guests[id] = beast
	var signs := 0
	# Couchée dehors, elle ne bouge pas, même quand le froid la tient éveillée.
	if life.get("over", false) or life.get("resting", false) or _hero_lies:
		signs |= OpenBodies.FIXED
	if life.get("sheltered", false):
		signs |= OpenBodies.HOUSED
	var wall := Vector2.ZERO
	if trunks != null and trunks.walk_of(_hero).by != null:
		wall = trunks.walk_of(_hero).normal
	_bodies.part(_sim, _hero, guests, signs, wall, frozen, delta)


## Une image, après les troncs et juste avant que le joueur avance : ses pieds suivent la poussée.
func step_aside(delta: float) -> void:
	if _bodies != null:
		_bodies.step_aside(_hero, delta)


## Une image, après le joueur et la caméra.
func follow(delta: float) -> void:
	if _sim == null or off or frozen:
		return
	at_once = maxf(at_once - delta, 0.0)
	var at := _hero.motor.position
	if _hero_was.is_finite() and at.distance_to(_hero_was) > LEAP:
		clear()
	_hero_was = at
	_since_ask += delta
	if _since_ask >= ASK_EVERY:
		_since_ask = 0.0
		_give_back(at)
		_ask(at)
	for species: int in _kinds:
		var kind: Kind = _kinds[species]
		if not kind.ready and kind.first != null and kind.first.is_grown():
			if kind.first.has_failed:
				_set_aside(species)
				continue
			kind.ready = true
			_sim.call("embody", species)
			# Sa chair et sa gueule : sans elles, ses mortes ne se mangent pas et elle n'en mange pas.
			if _sim.has_method("set_body"):
				if not _sim.call("set_body", species, kind.first.body):
					push_warning("HERDS: species %d leaves nothing to eat" % species)
			_voices.species(species, kind.entry)
			print("HERDS: species %d ready" % species)
	for id: int in _beasts:
		var beast: Beast = _beasts[id]
		if beast.placed and not beast.dead and not _is_down(beast.told):
			var motor := beast.body.motor
			_sim.call("moved", id, _to_world(motor.position), motor.heading, motor.speed)
	# Couchée dehors, elle ne fait pas plus de bruit que tapie.
	var crouching := Input.is_action_pressed("creature_crouch") or _hero_lies
	var from := Time.get_ticks_usec()
	var orders: Array[Dictionary] = _sim.call(
		"step", delta, _to_world(at), _hero.motor.speed, crouching
	)
	spent = Time.get_ticks_usec() - from
	worst = maxi(worst, spent)
	if witness.is_valid():
		witness.call(orders)
	_tell_bites()
	_obey(orders, delta)
	_speak(orders, delta)


# --- Mordre (spec 026) ---


## La gueule du joueur est prête. À lire avant de finir son répit (`WildSim.provoke`).
func can_bite() -> bool:
	return _sim != null and _sim.has_method("can_bite") and _sim.call("can_bite")


## Le joueur mord. Vrai si sa gueule s'ouvre ; l'issue vient par `bitten`.
func bite() -> bool:
	return can_bite() and _sim.call("bite")


## La bête vivante devant la gueule du joueur, la plus proche à `within` mètres au plus de son
## museau ; -1 : aucune. Pour l'invite et le geste seulement : la règle tranche au contact.
func nearest_ahead(within: float) -> int:
	if _bodies == null or off:
		return -1
	var alive := {}
	for id: int in _beasts:
		var beast: Beast = _beasts[id]
		if beast.placed and not beast.unseen and not _is_down(beast.told):
			alive[id] = beast
	return _bodies.ahead_of(_hero, alive, within)


## La carcasse de cette bête telle que la règle la dit, à ne pas modifier ; vide sans elle.
func carcass(id: int) -> Dictionary:
	return _dead.get(id, {})


## Son corps, qui tombe ou gît (`Creature.feeding_point`) ; nul si aucun ne se voit.
func lying_body(id: int) -> Creature:
	var beast: Beast = _beasts.get(id)
	return beast.body if beast != null and beast.dead and not beast.unseen else null


## Les morsures finies à ce pas. Les lire les retire au pont : tout ce qui les attend part d'ici.
func _tell_bites() -> void:
	if not _sim.has_method("bites"):
		return
	for one: Dictionary in _sim.call("bites"):
		# Sans auteur, elle n'est à personne : surtout pas au joueur.
		var by: int = one.get("by", -1)
		_voices.bitten(by, one["on"], one["outcome"])
		if by == PLAYER:
			var hurt: Beast = _beasts.get(one["on"])
			var shown := hurt != null and hurt.placed and not hurt.unseen
			if shown and not _is_down(hurt.told) and one["outcome"] in WINCES:
				HerdStance.flinch(hurt.body, _hero.motor.position)
			bitten.emit(one["outcome"], one["species"], one["on"])


## Les voix des bêtes posées, entendues de la caméra (`docs/son/voix-des-troupeaux.md`).
func _speak(orders: Array[Dictionary], delta: float) -> void:
	if hushed:
		# L'image ordinaire a vidé la file : ces pas-là sont tous d'images non vues.
		steps._queue.clear()
		return
	var places := {}
	for id: int in _beasts:
		var beast: Beast = _beasts[id]
		if beast.placed:
			var at := beast.body.motor.position
			var high: float = _land.ground.height(at.x, at.y) + beast.body.plan.hip_height
			places[id] = Vector3(at.x, high, at.y)
	var ear := get_viewport().get_camera_3d().global_transform
	_voices.follow(delta, orders, places, ear, night)
	steps.follow(delta, ear)


## Décale chaque bête avec l'origine, une fois le sol et le joueur décalés. Un voyage déplace
## l'origine sans rapprocher le joueur d'elle : il n'y a alors rien à garder.
func recentre(by: Vector2i) -> void:
	var shift := Vector3(by.x, 0.0, by.y) * OpenGround.STEP
	var hero := _hero.motor.position
	if maxf(absf(hero.x), absf(hero.y)) > OpenGround.STEP * 0.5 + 1.0:
		clear()
		return
	_hero_was -= Vector2(shift.x, shift.z)
	_voices.moved(shift)
	steps.moved(shift)
	_shift_slabs(shift)
	for id: int in _beasts.keys():
		var beast: Beast = _beasts[id]
		if not beast.placed:
			continue
		var body := beast.body
		var at := body.motor.position
		if at.distance_to(hero + Vector2(shift.x, shift.z)) > FARTHEST:
			_drop(id)
			continue
		# Centré sur elle : le décalage ne touche que ce qui est à moins de 60 m de son centre.
		Rebase.carry(body, shift)
		body.body.walk_on(_land.ground.source, _land.ground.anchor)
		if beast.stance._spot != Vector3.INF:
			beast.stance._spot -= shift
		if beast.tuft.is_finite():
			beast.tuft -= shift


## Le joueur est ailleurs : retire toutes les bêtes, et laisse les groupes de l'arrivée s'éveiller.
func clear() -> void:
	_hero_was = Vector2.INF
	_since_ask = ASK_EVERY
	_voices.clear()
	steps.clear()
	if _sim != null:
		_sim.call("arrive")
	_lay_slabs([])
	_forget_dead()
	for id: int in _beasts.keys():
		_drop(id)


func _exit_tree() -> void:
	for id: int in _beasts.keys():
		_drop(id)
	for kind: Kind in _kinds.values():
		if kind.first != null:
			kind.first.free()


func _drop(id: int) -> void:
	steps.forget(id)
	_table.forget(id)
	var body: Creature = _beasts[id].body
	if stir != null:
		stir.remove_body(body)
	if trunks != null:
		trunks.forget(body)
	if body.is_inside_tree():
		body.queue_free()
	else:
		body.free()
	_beasts.erase(id)


# --- Naître ---


## Rend les corps des espèces trop lointaines, avec leur peau.
func _give_back(at: Vector2) -> void:
	var near: PackedInt32Array = _sim.call("in_reach", _to_world(at))
	for species: int in _kinds.keys():
		var kind: Kind = _kinds[species]
		# Une peau en train de pousser finit d'abord.
		if species in near or (kind.first != null and not kind.ready):
			continue
		_sim.call("disembody", species)
		if kind.first != null:
			kind.first.free()
		_kinds.erase(species)
		print("HERDS: species %d given back" % species)


## Une espèce dont un corps n'a pas de peau : ses bêtes s'endorment au pas suivant. Elle reste sans
## corps, comme une espèce que la règle ne sait pas bâtir, tant que le joueur ne s'en éloigne pas.
func _set_aside(species: int) -> void:
	var kind: Kind = _kinds[species]
	if kind.first != null:
		kind.first.free()
		kind.first = null
	kind.ready = false
	_sim.call("disembody", species)
	push_warning("HERDS: species %d set aside, its skin failed" % species)


## Un corps à la fois : chaque peau occupe un fil plusieurs secondes.
func _ask(at: Vector2) -> void:
	for kind: Kind in _kinds.values():
		if not kind.ready and kind.first != null:
			return
	for species: int in _sim.call("wanted", _to_world(at)):
		if not _kinds.has(species):
			_grow_kind(species)
			return


func _grow_kind(species: int) -> void:
	var from := Time.get_ticks_usec()
	var kind := Kind.new()
	_kinds[species] = kind
	# `adopt` : la partie garde ce corps.
	kind.entry = _sim.call("adopt" if _sim.has_method("adopt") else "body", species)
	if kind.entry.is_empty():
		push_warning("HERDS: species %d has no body" % species)
		return
	var origin: int = _sim.call("origin", species) if _sim.has_method("origin") else UNKNOWN
	if origin == REPLACED:
		push_warning("HERDS: species %d, its kept sheet is damaged or of another draw" % species)
	elif origin == OUT_OF_REACH:
		push_warning(
			"HERDS: species %d, its kept sheet cannot be shown here, left as it is" % species
		)
	kind.look = look_of(kind.entry, _hero)
	kind.first = _grow(kind)
	print(
		(
			"HERDS: species %d, %s, seed %d, %s, %s, %d legs, %.0f kg, %s, stands_tall %s, in %.1f ms"
			% [
				species,
				ORIGINS[origin],
				kind.entry["seed"],
				kind.entry["habitat"],
				kind.entry["stature"],
				kind.entry["legs"],
				kind.entry["mass_g"] / 1000.0,
				kind.entry["cover"],
				# `absent` : la fiche a perdu sa marche, et la bête garderait la loi d'avant sans rien dire.
				kind.entry.get("stands_tall", "absent"),
				(Time.get_ticks_usec() - from) / 1000.0
			]
		)
	)


func _grow(kind: Kind) -> Creature:
	var body := Creature.new()
	body.species_seed = kind.entry["seed"]
	# La règle le dit, par le bâti ; un pont d'avant ne le dit pas.
	body.stands_tall = kind.entry.get("stands_tall", false)
	body.links_hocks = true
	body.grow(kind.entry["recipe"], kind.look)
	return body


## Une bête de plus : le premier corps de l'espèce s'il est libre, sinon un autre sur la même peau.
func _raise(id: int, kind: Kind, own_seed: int) -> void:
	var beast := Beast.new()
	beast.body = kind.first if kind.first != null else _grow(kind)
	kind.first = null
	beast.body.individual_seed = own_seed
	beast.stance = HerdStance.new(kind.entry["temperament"] == HerdStance.HUNTING)
	_beasts[id] = beast


func _place(body: Creature, at: Vector2, heading: float) -> void:
	add_child(body)
	body.setup(at, heading)
	body.body.walk_on(_land.ground.source, _land.ground.anchor)
	_land.trail.add_body(body)


## Rien n'apparaît sous les yeux du joueur, ni là où le sol ne porte pas encore.
## `frame` : ses mesures, si on les a déjà.
func _may_appear(body: Creature, at: Vector2, frame: OpenBodies.Frame = null) -> bool:
	if not _bears(at) or not _bodies.is_free(_hero, body, at, frame):
		return false
	return at_once > 0.0 or not _is_watched(body, at)


## Le joueur verrait ce corps apparaître, ou disparaître, à cette place.
func _is_watched(body: Creature, at: Vector2) -> bool:
	var eye := get_viewport().get_camera_3d()
	var middle := Vector3(at.x, _land.ground.height(at.x, at.y) + body.plan.hip_height, at.y)
	if eye.global_position.distance_to(middle) > UNNOTICED:
		return false
	var reach := 3.0 * body.plan.hip_height + 1.0
	return not eye.get_frustum().any(
		func(side: Plane) -> bool: return side.distance_to(middle) > reach
	)


## Où faire apparaître cette bête attendue en `at`, tout près et hors de tout bois. `INF`
## si elle ne peut pas se montrer maintenant. Une morte est là où la règle l'a mise, même contre un
## bois, et se montre dès que son corps est prêt, même sous les yeux du joueur ou sous ses pieds.
func _place_to_appear(beast: Beast, at: Vector2, heading: float) -> Vector2:
	var body := beast.body
	beast.wooded = false
	if beast.frame == null:
		beast.frame = OpenBodies.measure(body)
	if _is_down(beast.told):
		return at if _bears(at) else Vector2.INF
	if not _may_appear(body, at, beast.frame):
		return Vector2.INF
	if trunks == null:
		return at
	beast.wooded = true
	var image := Engine.get_process_frames()
	if image == _sought_at or Time.get_ticks_msec() < beast.barred:
		return Vector2.INF
	_sought_at = image
	var spot := trunks.clear_place(body, at, heading)
	if spot == at or (spot.is_finite() and _may_appear(body, spot, beast.frame)):
		return spot
	beast.barred = Time.get_ticks_msec() + CROWDED
	return Vector2.INF


# --- Suivre l'intention ---


## Une fiche par bête éveillée ; celles qui n'y sont plus se sont endormies.
func _obey(orders: Array[Dictionary], delta: float) -> void:
	var asleep := _beasts.duplicate()
	var places: Array[Vector2] = []
	var waiting: Array[Dictionary] = []
	_read_dead(orders)
	for order in orders:
		var id: int = order["id"]
		asleep.erase(id)
		var beast: Beast = _beasts.get(id)
		if beast != null and beast.placed and not _suits(beast, order):
			if beast.dead or not _fell(beast, order):
				if _holds(beast, order):
					beast.told = order
					_stand(beast, delta)
					# Le sol où elle doit tomber, s'il manquait.
					places.append_array([beast.body.motor.position, _to_local(order["at"])])
					continue
				# Un corps neuf : elle est revenue, ou personne ne l'a vue mourir.
				_drop(id)
				beast = null
		if beast != null and beast.placed:
			beast.told = order
			if beast.dead:
				_rest_on(beast, delta)
			else:
				_drive(beast, order, delta)
			if beast.unseen and not beast.dead:
				_table.follow_unseen(_sim, order, delta)
			# Une fois couchée, elle n'a plus besoin du sol qui porte.
			if not beast.dead or not beast.body.is_settled():
				places.append(beast.body.motor.position)
			continue
		if beast != null:
			beast.told = order
		waiting.append(order)
		places.append(_to_local(order["at"]))
		_table.follow_unseen(_sim, order, delta)
	for id: int in asleep:
		_drop(id)
	if not waiting.is_empty() and not hushed:
		_bring(waiting)
	_lay_slabs(places)


## Fait avancer d'un pas les bêtes attendues, celles que le joueur a dans son champ d'abord, puis la
## plus proche : une image pose une bête prête, ou crée un corps, jamais les deux. Le reste attend.
func _bring(waiting: Array[Dictionary]) -> void:
	var hero := _hero.motor.position
	var eye := get_viewport().get_camera_3d()
	var rank := {}
	for order in waiting:
		var at := _to_local(order["at"])
		var seen := eye.is_position_in_frustum(Vector3(at.x, _land.ground.height(at.x, at.y), at.y))
		rank[order["id"]] = at.distance_to(hero) + (0.0 if seen else FARTHEST)
		rank[order["id"]] -= BEFORE if _is_down(order) else 0.0
	waiting.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return rank[a["id"]] < rank[b["id"]]
	)
	for order in waiting:
		var beast: Beast = _beasts.get(order["id"])
		if beast == null or not beast.body.is_grown():
			continue
		if beast.body.has_failed:
			_set_aside(order["species"])
			return
		var at := _to_local(order["at"])
		if not _is_rested(at.distance_to(hero)):
			break
		var spot := _place_to_appear(beast, at, order["heading"])
		if spot.is_finite():
			_settle(beast, order, spot)
			return
	for order in waiting:
		if not _beasts.has(order["id"]):
			_raise(order["id"], _kinds[order["species"]], order["seed"])
			_beasts[order["id"]].told = order
			return


## Assez de temps depuis la dernière pose pour en refaire une à cette distance ; jamais deux images
## de suite. Compté à l'horloge, comme le coût.
func _is_rested(away: float) -> bool:
	if Engine.get_process_frames() <= _set_frame + 1:
		return false
	var share := clampf(inverse_lerp(UNNOTICED, HURRY, away), 0.0, 1.0)
	return Time.get_ticks_usec() - _set_at >= _rest * lerpf(1.0, REST, share)


func _settle(beast: Beast, order: Dictionary, at: Vector2) -> void:
	var from := Time.get_ticks_usec()
	beast.placed = true
	_place(beast.body, at, order["heading"])
	if _is_down(order):
		beast.body.lie_dead(order.get("side", 1), order["seed"])
		_give_up(beast, order)
	else:
		steps.watch(order["id"], beast.body)
		if stir != null:
			stir.add_body(beast.body)
		beast.stance.fit(beast.body)
		beast.body.fed.connect(beast.swallow)
	beast.downy = _kinds[order["species"]].entry["cover"] == "down"
	var took := (Time.get_ticks_usec() - from) / 1.0e6
	_rest = took * 1.0e6
	_set_at = Time.get_ticks_usec()
	_set_frame = Engine.get_process_frames()
	print(
		(
			"HERDS: beast %d of species %d placed at %s in %.1f ms"
			% [order["id"], order["species"], order["at"], took * 1000.0]
		)
	)


func _drive(beast: Beast, order: Dictionary, delta: float) -> void:
	var body := beast.body
	var heading: float = order["heading"]
	var pace: float = order["pace"]
	body.wish = Vector2(sin(heading), cos(heading))
	body.wish_speed = pace * body.motor.top_speed
	var at := body.motor.position
	var hidden := beast.unseen
	beast.downy = beast.downy and not LivingSkin.down_ready()
	if beast.downy or not _bears(at):
		# Le mouvement seul, et rien à l'écran.
		beast.unseen = true
		body.visible = false
		_walk_unseen(body, order, delta)
		return
	if hidden:
		# Elle a marché sans règle : elle a pu entrer dans un bois.
		var spot := _place_to_appear(beast, at, body.motor.heading)
		if not spot.is_finite():
			# Sous les yeux du joueur ou contre un corps, elle attend ; dans un bois, elle va se
			# montrer plus loin.
			if beast.wooded:
				_walk_unseen(body, order, delta)
			return
		at = spot
		beast.unseen = false
		body.visible = true
		body.move_to(at, body.motor.heading)
		beast.stance.fit(body)
	# Un coup ne part que d'une bête que le joueur a pu voir venir.
	if order["strikes"] and not hidden:
		beast.stance.strike()
		HerdStance.flinch(_hero, at)
		struck.emit(order["species"], order["id"])
	var gaze: Variant = order.get("gaze")
	body.rig.look_target = _face_of(gaze) if gaze != null else Vector3.INF
	_graze(beast, order["posture"] == GRAZE and pace == 0.0)
	var bed: float = _land.ground.height(at.x, at.y)
	var level := _level(at)
	var deep := maxf(level - bed, 0.0)
	body.body.set_water(deep)
	body.water_level = level if deep > WET else -INF
	body.bed_level = bed
	beast.stance.take(body, order["posture"], _hero, delta)
	_table.follow(_sim, order, body, _laid_on, delta)
	body.set_night(night)
	if trunks != null:
		var posture: int = order["posture"]
		var chases: bool = gaze != null and posture in PRESSING
		var prey: Vector2 = _to_local(gaze) if chases else Vector2.INF
		trunks.lead(body, delta, posture in RUSHING, prey)
	body.advance(delta)
	beast.stance.show(body)
	_table.show(order["id"], delta)


## Le corps couché de cette mort-là, s'il se voit.
func _laid_on(id: int, day: int) -> Creature:
	var body := lying_body(id)
	return body if body != null and _beasts[id].day == day else null


## Un pas de bête cachée ; elle ne s'approche pas du joueur pour l'attaquer.
func _walk_unseen(body: Creature, order: Dictionary, delta: float) -> void:
	var fast := 0.0 if order["posture"] in PRESSING else body.wish_speed
	body.motor.advance(body.wish, fast, delta)


## Le niveau de l'eau à cette place : mer, lac ou vasque, comme sous le joueur (`open_world.gd`,
## `_wade`). Il y a de l'eau là où le sol est dessous.
func _level(at: Vector2) -> float:
	var sea := _land.water_level(at.y)
	return sea if lakes == null else maxf(sea, lakes.level_at(at))


## À hauteur des yeux du joueur, seul être qu'une bête regarde pour l'instant.
func _face_of(gaze: Vector2i) -> Vector3:
	var at := _to_local(gaze)
	return Vector3(at.x, _hero.eye_point().y, at.y)


## Le geste du corps (`Creature.feed`) sur une touffe devant lui, que sa bouche atteint.
func _graze(beast: Beast, hungry: bool) -> void:
	var body := beast.body
	if not hungry:
		if beast.tuft.is_finite():
			beast.tuft = Vector3.INF
			body.stop_feeding()
		return
	if body.rig.is_unhired():
		# Chercher sa touffe avant sa première image prendrait jusqu'à 67 ms (spec 051) : à l'image
		# d'après.
		return
	# Le corps fait seul les petits pas de la prise : aucun ordre de marche pendant ce temps.
	body.wish = Vector2.ZERO
	if beast.is_off():
		beast.tuft = Vector3.INF
		beast.shoved = 0.0
		body.stop_feeding()
	if not beast.tuft.is_finite() and body._feeding != null and body._feeding.active():
		# Elle finit le geste qu'on vient d'arrêter : un nouvel appel à `feed` le relancerait.
		return
	if not beast.tuft.is_finite() or beast.eaten >= MOUTHFULS:
		beast.eaten = 0
		beast.shoved = 0.0
		var reach: float = body.rig.mouth_rest.z - body.plan.center.z
		var side := randf_range(-0.25, 0.25) * body.plan.hip_height
		var ahead := body.motor.forward()
		var spot := body.motor.position + ahead * reach + ahead.orthogonal() * side
		var near := Vector3(spot.x, _land.ground.height(spot.x, spot.y), spot.y)
		beast.tuft = body.feed_spot(near)
	body.feed(&"tendre", beast.tuft)


# --- Mourir (spec 034) ---


static func _is_down(order: Dictionary) -> bool:
	return order.get("posture", GRAZE) == HerdStance.DOWN


## Son corps est celui que dit la fiche : vivant, ou mort de cette mort-là.
func _suits(beast: Beast, order: Dictionary) -> bool:
	if not _is_down(order):
		return not beast.dead
	return beast.dead and beast.day == order.get("day", 0)


## Met dans la fiche de chaque morte ce que sa carcasse en dit. Sans carcasse connue, la fiche
## suffit : la règle y met déjà la place et le cap ; elle se couche sur le flanc droit.
func _read_dead(orders: Array[Dictionary]) -> void:
	var down := orders.filter(_is_down)
	if down.is_empty():
		_forget_dead()
		return
	# Un pont d'avant cette règle ne les rend pas ; sans compteur, on les relit à chaque image.
	if _sim.has_method("carcasses"):
		var count: int = _sim.call("flesh_count") if _sim.has_method("flesh_count") else -1
		if count < 0 or count != _dead_count:
			_dead_count = count
			_dead.clear()
			for one: Dictionary in _sim.call("carcasses"):
				_dead[one["id"]] = one
	for order: Dictionary in down:
		var one: Dictionary = _dead.get(order["id"], {})
		for key in LAID:
			if one.has(key):
				order[key] = one[key]


func _forget_dead() -> void:
	_dead.clear()
	_dead_count = -1


## Morte, mais pas encore couchée : tant que le joueur la verrait disparaître, elle reste là.
func _holds(beast: Beast, order: Dictionary) -> bool:
	if beast.dead or beast.unseen or not _is_down(order):
		return false
	return _is_watched(beast.body, beast.body.motor.position)


## Une image d'une bête tenue là : debout, sans ordre ni regard.
func _stand(beast: Beast, delta: float) -> void:
	var body := beast.body
	body.wish = Vector2.ZERO
	body.wish_speed = 0.0
	body.rig.look_target = Vector3.INF
	if _bears(body.motor.position):
		body.advance(delta)


## Tuée sous nos yeux : elle tombe, de la pose qu'elle a, et finit à la place de sa carcasse. Faux
## si rien ne s'en voit, si le sol n'y porte pas ou si le pont refuse ce corps.
func _fell(beast: Beast, order: Dictionary) -> bool:
	var at := _to_local(order["at"])
	if beast.unseen or beast.refused or not _bears(at):
		return false
	var body := beast.body
	var glide := body.motor.speed
	# Le cap de la carcasse : elle se retrouvera comme elle est tombée.
	body.motor.heading = order["heading"]
	var rest := Vector3(at.x, _land.ground.height(at.x, at.y), at.y)
	body.die(order.get("side", 1), rest, order["seed"])
	if body.lying_frame().is_empty():
		beast.refused = true
		push_warning("HERDS: the bridge cannot lay beast %d down" % order["id"])
		return false
	# Ses os ont leurs places du monde : ne change que le point d'où on les compte.
	body.motor.position = at
	_give_up(beast, order)
	if bites != null and not hushed:
		var ground: String = steps._surface.call(rest)
		var after := HerdStance.lands_in(body)
		bites.call("fall", order["id"], body.motor.mass, ground, glide, rest, after)
	return true


## Plus d'ordre ni de regard, et plus de trace, d'onde ni de bois à chercher pour ce corps.
func _give_up(beast: Beast, order: Dictionary) -> void:
	var body := beast.body
	beast.dead = true
	beast.day = order.get("day", 0)
	var laid := body.lying_frame()
	beast.shapeless = laid.is_empty()
	beast.frame = OpenLyingBodies.lay(laid, beast.frame)
	beast.pushed = false
	steps.forget(order["id"])
	_table.forget(order["id"])
	body.wish = Vector2.ZERO
	body.wish_speed = 0.0
	body.rig.look_target = Vector3.INF
	# Morte en glissant, elle marquerait le sol tant qu'elle est là.
	_land.trail.remove_body(body)
	if stir != null:
		stir.remove_body(body)
	if trunks != null:
		trunks.forget(body)


## Une image d'une morte : sa chute, puis presque rien (`Creature.advance`).
func _rest_on(beast: Beast, delta: float) -> void:
	beast.downy = beast.downy and not LivingSkin.down_ready()
	beast.unseen = beast.downy or beast.shapeless
	beast.body.visible = not beast.unseen
	beast.body.advance(delta)


# --- Places : le monde en millimètres entiers, l'écran en mètres depuis l'origine ---


func _to_world(at: Vector2) -> Vector2i:
	return _land.ground.anchor * STEP_MM + Vector2i((at * 1000.0).round())


func _to_local(at: Vector2i) -> Vector2:
	return Vector2(at - _land.ground.anchor * STEP_MM) / 1000.0
