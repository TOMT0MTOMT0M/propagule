extends Node
## Les contacts d'une morsure dans le monde ouvert (spec 026, règles 18 à 40,
## `docs/son/morsure.md`) : l'élan, les cinq issues, la chute d'une bête tuée, la bouchée des
## autres. Aucune décision ici : la règle dit ce qui arrive, l'appelant lit masses et places sur les
## corps. Les cris sont ailleurs : la bande de la voix reste libre après le choc.
##   setup(ambience, me)                          une fois : le nœud `world_ambience`, notre numéro
##   lunge(by, kg, at)                            à l'appui
##   bite(outcome, by, on, by_kg, on_kg, at, …)   quand la règle rend l'issue
##   fall(id, kg, ground, glide, at, after)       une bête tuée touche le sol
##   mouthful(by, kg, at)                         une bouchée prise sur une carcasse
##   grip, tug, gave, let_go, gulp, hush          une carcasse qu'on mange (spec 054), plus bas
##   follow(delta, ear)                           à chaque image, après les bêtes : tout sonne ici
##   moved(by) ; clear()                          l'origine s'est rapprochée de `by` ; voyage

## Un son part. `own` : c'est notre corps, qui mord, qui est mordu ou qui tombe.
signal heard(kind: StringName, by: int, on: int, at: Vector3, db: float, own: bool)

const HerdSteps := preload("res://audio/voice/herd_steps.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Recipes := preload("res://audio/ambience/bite_voices.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")
const World := preload("res://audio/ambience/world_ambience.gd")

const MISSED := &"missed"
## Hors de notre portée : les dents butent, inutile d'insister.
const TOO_STRONG := &"too_strong"
## Encore sous le coup d'avant : la peau se dérobe, pas maintenant.
const STRUGGLING := &"struggling"
const WOUNDED := &"wounded"
const KILLED := &"killed"
## Dans l'ordre de `core_sim::hunt::Outcome` ; `bite_measure.py ordre` échoue s'ils diffèrent.
const OUTCOMES: Array[StringName] = [MISSED, TOO_STRONG, WOUNDED, KILLED, STRUGGLING]

## Numéro du joueur dans la simulation (`core_sim::herds::bodies::PLAYER`), et « personne ».
const PLAYER := 0xFFFFFFFF
const NOBODY := -1

## Pris à la rive : la bouchée de chair, déjà faite pour le joueur.
const MEAL: Array[String] = ["bite_chair", "chew_chair"]
## Ce que les dents tiennent sur une carcasse, dans l'ordre de la couche atteinte (spec 054,
## `layer`) : une peau encore entière, une chair déjà ouverte, un os.
const HIDE := &"hide"
const FLESH := &"flesh"
const BONE := &"bone"
const MATTERS: Array[StringName] = [HIDE, FLESH, BONE]
const MATTER_SOUND := {HIDE: "peau", FLESH: "chair", BONE: "os"}
const EATING: Array[StringName] = [&"grip", &"tug", &"gave", &"let_go", &"gulp"]
## Ceux qui font taire la traction en cours du même mangeur.
const ENDS_TUG: Array[StringName] = [&"tug", &"gave", &"let_go", &"hush"]

## Ce que le corps froisse en glissant ; l'eau ne garde que son clapot, le reste est souple.
const SLIDES := {
	"sable": "traine-grain",
	"cendre": "traine-grain",
	"neige": "traine-grain",
	"neige_mouillee": "traine-grain",
	"pierre": "traine-dur",
	"galets": "traine-dur",
	"cailloutis": "traine-dur",
	"eau": "",
}

# --- Niveau (dB au départ du lecteur, corps de `KG` kg, force 1) ---
const KG := 20.0
const LEVELS := {
	"elan": -25.0,
	"claque": -8.0,
	"bute": -8.0,
	"derobe": -11.5,
	"prise": -10.0,
	"poids": -10.7,
	"lache": -20.0,
	"choc": -13.5,
	"chute": -16.0,
	"traine": -16.0,
	"meal": -21.0,
	"croc-peau": -10.5,
	"croc-chair": -12.0,
	"croc-os": -10.5,
	"tend-peau": -12.2,
	"tend-cuir": -10.2,
	"tend-chair": -13.6,
	"tend-os": -9.5,
	"cede-peau": -12.2,
	"cede-chair": -12.5,
	"cede-cuir": -10.24,
	"gorge": -14.0,
}
const MOST_DB := -6.0
## Retrait (dB) des coups où nous ne sommes pas, en plus de la distance.
const OTHERS_DB := -5.0
## Une morsure sans élan (force 0) perd tant de dB.
const SOFT_DB := -6.0
## dB par décade de masse, puis hauteur : la chair suit la masse, les dents bien moins.
const HEFT_DB := 4.0
const FALL_HEFT_DB := 6.0
const FLESH_PITCH := Vector2(0.75, 1.2)
## Le tronc qui tombe descend plus bas : à ce poids, c'est la hauteur qui dit la masse.
const FALL_PITCH := Vector2(0.55, 1.2)
const TEETH_PITCH := Vector2(0.85, 1.12)
## Une peau épaisse (`hide` à 1) étouffe la prise de tant de dB, et durcit la butée (hauteur).
const HIDE_DB := -3.0
const HIDE_PITCH := Vector2(0.93, 1.07)
## Le premier de quatre à-coups est à tant de dB du dernier : ce qui reste à tirer s'entend.
const SLACK_DB := -6.6
## Une carcasse change moins de hauteur avec la masse qu'une morsure : la matière d'abord.
const EAT_PITCH := Vector2(0.88, 1.1)
## Une peau cuirassée sonne plus haut à la prise. À partir de `PLATED`, ses plaques s'entendent.
const THICK_PITCH := 1.2
const PLATED := 0.5
const PLATED_PITCH := 1.006

# --- Temps (s) ---
## Un à-coup, compté par la règle (spec 054, règle 10). Sert seulement à prendre en route celui
## d'une bête qui arrive à portée ; rien n'en déduit la fin.
const TUG_S := 0.9
## Les dents lâchent après une prise : passé la place laissée au cri (200 ms).
const RELEASE_S := 0.24
## Le tronc suit le premier appui d'une chute (corps de 20 kg), puis le corps glisse.
const SLIDE_S := 0.13
## Vitesse (m/s) de glisse qui s'entend à plein.
const SLIDE_FULL := 6.0
## Un geste neuf fait taire ce qui restait du même corps : fondu en dB/s.
const HUSH_DB_S := 400.0

# --- Vu de dedans ---
## Mordu, on entend par son propre corps : aigus coupés (Hz), un peu plus grave, et le tronc qui
## encaisse (dB sur `choc`) : à plein si la prise tient, à peine sinon.
const INSIDE_HZ := 1300.0
const INSIDE_PITCH := 0.88
const JOLT_DB := {TOO_STRONG: -16.0, STRUGGLING: -14.0, WOUNDED: 0.0, KILLED: -7.0}
## Part du côté gardée : d'où vient le coup se devine encore.
const OWN_PAN := 0.3
const INSIDE_PAN := 0.25
## Retrait (dB) de la gueule : un seul des deux porte le coup, sinon les crêtes s'ajoutent et le
## plafond du bus en retire six. Tué, c'est la gueule : son poids qui s'affaisse dit l'issue.
const INSIDE_DB := {WOUNDED: -8.0, KILLED: -1.0}

const JITTER_DB := Vector2(-1.0, 1.0)
## Moins pour les issues : leur ordre s'entend à chaque coup.
const OUTCOME_JITTER_DB := Vector2(-0.5, 0.5)
const JITTER_PITCH := 0.03
## Voix de notre corps, voix des autres : la plus éteinte cède chez nous ; chez les autres, il faut
## être plus fort (`HerdSteps.STEAL_DB`).
const OWN_SLOTS := 3
const SLOTS := 4
const PARTS := 4
const OWN_BUS := "WorldBite%d"
const BUS := "WorldHerdBite%d"
const DECAY_DB_S := 60.0

var _ambience: Node
var _me := PLAYER
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _queue: Array[Dictionary] = []
var _own: Array[Dictionary] = []
var _herd: Array[Dictionary] = []
## Toutes les voix, les nôtres d'abord.
var _slots: Array[Dictionary] = []
## Une voix sonne ou attend peut-être. Faux : plus rien à suivre d'une image à l'autre.
var _awake := false
var _last := {}
## En voyage, de `clear` au prochain `follow` : ce qu'on demande est oublié, pas remis à l'arrivée.
var _away := false


func setup(ambience: Node, me := PLAYER) -> void:
	_ambience = ambience
	_me = me
	_rng.seed = hash("bite")
	# Le bus des pas des troupeaux : même limiteur, même recul devant un cri. Un bus ne se déverse
	# que dans un bus né avant lui (`water_touch.gd` fait de même).
	Mix.bus(HerdSteps.ALL)
	AudioServer.set_bus_send(AudioServer.get_bus_index(HerdSteps.ALL), World.AIR)
	for i in OWN_SLOTS:
		_own.append(_new_slot(StringName(OWN_BUS % i), World.MOVES))
	for i in SLOTS:
		_herd.append(_new_slot(StringName(BUS % i), HerdSteps.ALL))
	_slots = _own + _herd


## Une voix : un lecteur par couche, un filtre, un côté. `late` : [heure, lecteur] à venir.
func _new_slot(bus: StringName, send: StringName) -> Dictionary:
	var filter := Mix.bus(bus)
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_send(index, send)
	if AudioServer.get_bus_effect_count(index) < 2:
		AudioServer.add_bus_effect(index, AudioEffectPanner.new())
	var players: Array[AudioStreamPlayer] = []
	for i in PARTS:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		add_child(player)
		players.append(player)
	var slot := {"players": players, "late": [], "leaving": false, "filter": filter}
	slot["pan"] = AudioServer.get_bus_effect(index, 1)
	return slot.merged({"at": Vector3.ZERO, "event": {}, "db": -80.0, "since": -INF, "by": NOBODY})


# --- Ce qu'on lui dit ---


## Le coup part, à l'appui ; fini avant que la gueule puisse prendre (0,10 s).
func lunge(by: int, kg: float, at: Vector3) -> void:
	_ask({"kind": &"lunge", "by": by, "on": NOBODY, "kg": kg, "on_kg": kg, "at": at})


## La gueule se ferme. `outcome` : un de `OUTCOMES`. `on` : `NOBODY`, masse 0 si rien n'est touché.
## `at` : la bouche. `force` 0 à 1 : l'élan de celui qui mord. `hide` 0 à 1 : la peau du mordu, de
## nue à cuirassée ; elle colore, elle ne change jamais l'issue entendue.
func bite(
	outcome: StringName,
	by: int,
	on: int,
	by_kg: float,
	on_kg: float,
	at: Vector3,
	force := 0.6,
	hide := 0.0
) -> void:
	if outcome not in OUTCOMES:
		push_warning("BiteSound: unknown outcome '%s'" % outcome)
		return
	var event := {"kind": outcome, "by": by, "on": on, "kg": by_kg, "at": at}
	event["on_kg"] = on_kg if on_kg > 0.0 else by_kg
	event["force"] = force
	event["hide"] = hide
	_ask(event)


## Une bête tuée touche le sol, dans `after` secondes. `ground` : famille de pas du sol
## (`open_world_sound.surface_of`). `glide` : sa vitesse (m/s) quand elle tombe.
func fall(id: int, kg: float, ground: String, glide: float, at: Vector3, after := 0.0) -> void:
	var event := {"kind": &"fall", "by": id, "on": NOBODY, "kg": kg, "on_kg": kg, "at": at}
	# Même suite que `World.footstep` : un sol inconnu est de l'herbe.
	var surface: String = World.STEP_ALIASES.get(ground, ground)
	var known: bool = Voices.SURFACES.has(surface) or _ambience.extra_steps.has(surface)
	event["ground"] = surface if known else "herbe"
	if surface == "neige" and _ambience._snow_wet > 0.5:
		event["ground"] = "neige_mouillee"
	event["glide"] = glide
	event["after"] = after
	_ask(event)


## Une bouchée de carcasse. La nôtre reste au nœud de la rive, sans place ni côté.
func mouthful(by: int, kg: float, at: Vector3) -> void:
	if by == _me:
		_ambience.bite(&"chair", kg)
	else:
		_ask({"kind": &"meal", "by": by, "on": NOBODY, "kg": kg, "on_kg": kg, "at": at})


# --- Une carcasse qu'on mange ---
# `by` et `kg` : qui mange ; `on_kg` : la carcasse ; `at` : sa gueule ; `matter` : un de `MATTERS`.
# Rien ici ne compte le temps ni ne devine la suite : chaque son attend son appel.


## Les dents se ferment, une fois. `hide` 0 à 1 : la peau, de nue à cuirassée ; lu sur `HIDE` seul.
func grip(
	by: int, kg: float, on_kg: float, at: Vector3, matter: StringName, hide := 0.0, force := 0.6
) -> void:
	_eat(&"grip", by, kg, on_kg, at, matter, hide, {"force": force})


## Un à-coup commence : `index` à partir de 0, sur `tugs`. Une fois par à-coup, pas par image.
## `pull_pm` : ce qui en est déjà passé (0 à 1000), pour une bête qu'on prend en route.
func tug(
	by: int,
	kg: float,
	on_kg: float,
	at: Vector3,
	matter: StringName,
	index: int,
	tugs: int,
	hide := 0.0,
	pull_pm := 0
) -> void:
	var near := clampf((index + 1.0) / maxi(tugs, 1), 0.0, 1.0)
	var from := clampf(pull_pm / 1000.0, 0.0, 1.0) * TUG_S
	_eat(&"tug", by, kg, on_kg, at, matter, hide, {"near": near, "from": from})


## La règle a dit « cédé » : le seul appel qui déchire. `tear_mm` : la longueur arrachée ; 0 (une
## bouche en trou), rien ne se déchire, la bouche se ferme sur ce qu'elle prend. Sur l'os non plus,
## toujours : un os creusé partout qui a encore des grammes se laisse ronger.
func gave(
	by: int, kg: float, on_kg: float, at: Vector3, matter: StringName, hide := 0.0, tear_mm := -1
) -> void:
	var gnawed := matter == BONE
	var torn := tear_mm != 0 and not gnawed
	_eat(&"gave", by, kg, on_kg, at, FLESH if gnawed else matter, hide, {"torn": torn})


## La prise lâche sans rien emporter : dérangé, os, ou plus de chair.
func let_go(by: int, kg: float, on_kg: float, at: Vector3, matter: StringName) -> void:
	_eat(&"let_go", by, kg, on_kg, at, matter)


## Le morceau descend.
func gulp(by: int, kg: float, at: Vector3) -> void:
	_eat(&"gulp", by, kg, kg, at, FLESH)


## La traction s'éteint, sans rien d'autre : le mangeur est mort, parti ou remplacé.
func hush(by: int) -> void:
	_ask({"kind": &"hush", "by": by, "at": Vector3.ZERO})


func _eat(
	kind: StringName,
	by: int,
	kg: float,
	on_kg: float,
	at: Vector3,
	matter: StringName,
	hide := 0.0,
	more := {}
) -> void:
	if matter not in MATTERS:
		push_warning("BiteSound: unknown matter '%s'" % matter)
		return
	var event := {"kind": kind, "by": by, "on": NOBODY, "kg": kg, "on_kg": on_kg, "at": at}
	event["matter"] = matter
	event["hide"] = hide if matter == HIDE else 0.0
	_ask(event.merged(more))


func _ask(event: Dictionary) -> void:
	if event["at"].is_finite() and not _away:
		_queue.append(event)


func follow(delta: float, ear: Transform3D) -> void:
	_time += delta
	_away = false
	if _awake:
		_follow_slots(ear)
	if _queue.is_empty():
		return
	var due := _queue
	_queue = []
	for event in due:
		event["after"] = event.get("after", 0.0) - delta
		if event["after"] > 0.0:
			_queue.append(event)
		else:
			_sound(event, ear)


func _follow_slots(ear: Transform3D) -> void:
	# En pause, un lecteur ne se dit plus actif : il le redeviendra.
	var busy := not can_process()
	for slot in _slots:
		if not _busy(slot):
			continue
		busy = true
		_place(slot, ear)
		if slot["late"].is_empty():
			continue
		for part: Array in slot["late"]:
			if part[0] <= _time:
				part[1].play()
		slot["late"] = slot["late"].filter(func(part: Array) -> bool: return part[0] > _time)
	_awake = busy


func moved(by: Vector3) -> void:
	for slot in _slots:
		slot["at"] -= by
	for event in _queue:
		event["at"] -= by


## Voyage : ce qui sonne s'éteint en fondu, ce qui attendait ne viendra pas.
func clear() -> void:
	_away = true
	_queue.clear()
	for slot in _slots:
		_leave(slot)


static func _leave(slot: Dictionary) -> void:
	slot["late"] = []
	slot["leaving"] = true


## Hors de `follow`, que personne n'appelle pendant un voyage.
func _process(delta: float) -> void:
	if not _awake:
		return
	for slot in _slots:
		if not slot["leaving"]:
			continue
		for player: AudioStreamPlayer in slot["players"]:
			if player.playing:
				player.volume_db -= HUSH_DB_S * delta
				if player.volume_db < -70.0:
					player.stop()


# --- La loi ---


## Les couches d'un événement : [son sans sa variante, niveau (dB), hauteur, retard (s)]. `inside` :
## c'est nous qu'on mord.
static func parts_of(event: Dictionary, inside := false) -> Array[Array]:
	var kg: float = maxf(event["kg"], 0.05)
	var on_kg: float = maxf(event["on_kg"], 0.05)
	var hide := clampf(event.get("hide", 0.0), 0.0, 1.0)
	var push := SOFT_DB * (1.0 - clampf(event.get("force", 1.0), 0.0, 1.0))
	var teeth := _bend(kg, -0.05, TEETH_PITCH)
	var flesh := _bend(sqrt(kg * on_kg), -0.12, FLESH_PITCH)
	var parts: Array[Array] = []
	if event["kind"] in EATING:
		parts = _eating_parts(event, kg, on_kg, hide, push)
	match event["kind"]:
		&"lunge":
			parts.append(_part("elan", 0.0, _bend(kg, -0.05, Vector2(1.0, 1.12)), 0.0))
		MISSED:
			parts.append(_part("claque", push, teeth, 0.0))
		TOO_STRONG:
			parts.append(_part("bute", push, teeth * lerpf(HIDE_PITCH.x, HIDE_PITCH.y, hide), 0.0))
		STRUGGLING:
			parts.append(_part("derobe", push, teeth, 0.0))
		WOUNDED:
			parts.append(_part("prise", push + HIDE_DB * hide, flesh, 0.0))
			parts.append(_part("lache", push, teeth, RELEASE_S))
		KILLED:
			# Le poids vient, et rien ne lâche : c'est la fin du son qui le dit.
			parts.append(_part("poids", push + HIDE_DB * hide, flesh, 0.0))
		&"fall":
			parts.append(_part("chute", 0.0, _bend(kg, -0.2, FALL_PITCH), 0.0))
			var ground: String = event["ground"]
			parts.append([ground, World.step_law(kg)[1] - 2.0, _bend(kg, -0.16, FLESH_PITCH), 0.02])
			var slide: String = SLIDES.get(ground, "traine-souple")
			var speed := clampf(event["glide"] / SLIDE_FULL, 0.0, 1.0)
			if slide != "" and speed > 0.05:
				var part := _part(slide, 20.0 * log(speed) / log(10.0), 1.0, SLIDE_S)
				part[2] = _bend(kg, -0.08, FLESH_PITCH)
				parts.append(part)
		&"meal":
			parts.append(["bite_chair", LEVELS["meal"], World.step_law(kg)[0], 0.0])
	if inside:
		for part in parts:
			part[1] += INSIDE_DB.get(event["kind"], 0.0)
			part[2] *= INSIDE_PITCH
		var jolt: float = push + JOLT_DB.get(event["kind"], 0.0)
		parts.append(_part("choc", jolt, _bend(on_kg, -0.12, FLESH_PITCH), 0.0))
	var decade := FALL_HEFT_DB if event["kind"] == &"fall" else HEFT_DB
	for part in parts:
		# Le sol de pas a déjà sa loi de masse.
		var known: bool = event.get("ground", "") == part[0]
		var heft := 0.0 if known else decade * log(kg / KG) / log(10.0)
		part[1] = minf(part[1] + heft, MOST_DB)
	return parts


## Une carcasse : la matière choisit la famille, ce qui reste à tirer choisit la tension.
static func _eating_parts(
	event: Dictionary, kg: float, on_kg: float, hide: float, push: float
) -> Array[Array]:
	var parts: Array[Array] = []
	var matter: String = MATTER_SOUND[event["matter"]]
	var teeth := _bend(kg, -0.05, EAT_PITCH)
	var flesh := _bend(sqrt(kg * on_kg), -0.05, EAT_PITCH)
	var thick := lerpf(1.0, THICK_PITCH, hide)
	var skin := "cuir" if hide >= PLATED else matter
	match event["kind"]:
		&"grip":
			parts.append(_part("croc-" + matter, push, flesh * thick, 0.0))
		&"tug":
			var near: float = event["near"]
			# L'os ne se tend pas : toujours pareil, pour ne rien promettre.
			var db := 0.0 if event["matter"] == BONE else SLACK_DB * (1.0 - near) / 0.75
			var tight := "-%d" % roundi(2.0 * (near - 0.25) / 0.75) if matter == "peau" else ""
			var pitch := teeth * PLATED_PITCH if skin == "cuir" else teeth
			parts.append(_part("tend-" + skin + tight, db, pitch, 0.0))
		&"gave":
			var family := "cede-" + skin if event.get("torn", true) else "croc-chair"
			parts.append(_part(family, 0.0, flesh, 0.0))
		&"let_go":
			# Les dents glissent hors de la prise et se rejoignent, sans rien entre elles.
			parts.append(_part("lache", 10.5, teeth, 0.0))
			parts.append(_part("claque", -8.0, teeth, 0.09))
		&"gulp":
			parts.append(_part("gorge", 0.0, _bend(kg, -0.12, FLESH_PITCH), 0.0))
	return parts


## Le niveau du nom entier s'il en a un, sinon celui de sa famille (`tend-peau-2` : `tend-peau`).
static func _part(family: String, db: float, pitch: float, late: float) -> Array:
	var level := family
	while not LEVELS.has(level):
		level = level.get_slice("-", 0) if level.count("-") < 2 else level.rsplit("-", true, 1)[0]
	return [Recipes.PREFIX + family, LEVELS[level] + db, pitch, late]


static func _bend(kg: float, power: float, most: Vector2) -> float:
	return clampf(pow(kg / KG, power), most.x, most.y)


## Ce que la distance retire à un événement (dB) : les lois des pas.
static func _fall_db(event: Dictionary, ear: Transform3D) -> float:
	var away := ear.origin.distance_to(event["at"])
	return HerdSteps.fall_db(away, _reach(event), HerdSteps.SCUFF_FALL_DB) + HerdSteps.BASE_DB


## Une chute porte par la masse qui tombe, une morsure par la plus lourde des deux.
static func _reach(event: Dictionary) -> float:
	if event["kind"] in EATING:
		# La carcasse ne fait que retenir : c'est le mangeur qui s'entend.
		return HerdSteps.reach_of(event["kg"]).y
	return HerdSteps.reach_of(maxf(event["kg"], event["on_kg"])).y


# --- Sonner ---


func _sound(event: Dictionary, ear: Transform3D) -> void:
	# Chaque voix suit son mangeur : sa traction se tait, celle d'un autre continue.
	var held := {}
	if event["kind"] in ENDS_TUG:
		for slot in _slots:
			if slot["by"] == event["by"] and slot["event"].get("kind") == &"tug" and _busy(slot):
				_leave(slot)
				held = slot
		if event["kind"] == &"hush":
			return
	var inside: bool = event["on"] == _me
	var own: bool = inside or event["by"] == _me
	var parts := parts_of(event, inside)
	var fall := 0.0 if own else _fall_db(event, ear)
	if not own and event["kind"] in [&"lunge"] + OUTCOMES + EATING:
		fall += OTHERS_DB
	var loud: float = parts[0][1] + fall
	if loud < HerdSteps.HUSH_DB:
		return
	# Le même corps recommence : rien ne déborde sur la morsure suivante.
	for slot in _slots:
		if slot["by"] == event["by"] and event["kind"] == &"lunge":
			_leave(slot)
	var slot := _free_slot(_own, INF, held) if own else _free_slot(_herd, loud, held)
	if slot.is_empty():
		return
	_awake = true
	slot["at"] = event["at"]
	slot["event"] = event
	slot["inside"] = inside
	slot["own"] = own
	slot["by"] = event["by"]
	slot["since"] = _time
	slot["late"] = []
	slot["leaving"] = false
	slot["db"] = -80.0
	_place(slot, ear)
	var spread := OUTCOME_JITTER_DB if event["kind"] in OUTCOMES + EATING else JITTER_DB
	var shift := _rng.randf_range(spread.x, spread.y)
	var tune := _rng.randf_range(1.0 - JITTER_PITCH, 1.0 + JITTER_PITCH)
	for i in PARTS:
		var player: AudioStreamPlayer = slot["players"][i]
		player.stop()
		if i >= parts.size():
			continue
		var part: Array = parts[i]
		# Muet tant que la banque n'a pas le son.
		player.stream = _ambience._bank.fetch(_variant(part[0]))
		if player.stream == null:
			continue
		player.volume_db = part[1] + fall + shift
		player.pitch_scale = part[2] * tune
		slot["db"] = maxf(slot["db"], player.volume_db)
		if part[3] > 0.0:
			slot["late"].append([_time + part[3], player])
		else:
			player.play(event.get("from", 0.0) * player.pitch_scale)
	if slot["db"] > -80.0:
		heard.emit(event["kind"], event["by"], event["on"], event["at"], slot["db"], own)


## Une voix libre ; sinon la plus éteinte, si elle est assez loin sous `db`. Vide : on se tait.
## `held` : la traction du même mangeur, qui cède avant celle d'un autre.
func _free_slot(slots: Array[Dictionary], db: float, held := {}) -> Dictionary:
	var found := {}
	var lowest := db - HerdSteps.STEAL_DB
	for slot in slots:
		if not _busy(slot):
			return slot
		# Une traction ne s'éteint pas comme un choc : elle garde son niveau.
		var steady: bool = slot["event"]["kind"] == &"tug" and not slot["leaving"]
		var fade := 0.0 if steady else DECAY_DB_S
		var left: float = slot["db"] - fade * (_time - slot["since"])
		if left < lowest:
			lowest = left
			found = slot
	return found if held.is_empty() else held


static func _busy(slot: Dictionary) -> bool:
	if not slot["late"].is_empty():
		return true
	for player: AudioStreamPlayer in slot["players"]:
		if player.playing:
			return true
	return false


## Le son reste où il a eu lieu. Chez nous, le côté seul ; chez les autres, l'air en plus.
func _place(slot: Dictionary, ear: Transform3D) -> void:
	var to: Vector3 = slot["at"] - ear.origin
	var away := to.length()
	var side := to.dot(ear.basis.x.normalized()) / maxf(away, 0.01)
	if slot["own"]:
		slot["filter"].cutoff_hz = INSIDE_HZ if slot["inside"] else World.OPEN_HZ
		slot["pan"].pan = side * (INSIDE_PAN if slot["inside"] else OWN_PAN)
		return
	var far := clampf(away / _reach(slot["event"]), 0.0, 1.0)
	slot["filter"].cutoff_hz = World.MOVE_TOP_HZ * pow(HerdSteps.FAR_HZ / World.MOVE_TOP_HZ, far)
	var wide := lerpf(HerdSteps.PAN.x, HerdSteps.PAN.y, far) * smoothstep(1.0, 8.0, away)
	slot["pan"].pan = side * wide


## Jamais celle d'avant. Un nom qui n'est pas d'ici est un sol de pas ou un geste de la rive.
func _variant(family: String) -> String:
	var count: int = Recipes.FAMILIES.get(family.trim_prefix(Recipes.PREFIX), World.STEP_VARIANTS)
	if not family.begins_with(Recipes.PREFIX):
		family = _ambience.extra_steps.get(family, family)
	_last[family] = (int(_last.get(family, -1)) + 1 + _rng.randi() % (count - 1)) % count
	return "%s_%d" % [family, _last[family]]
