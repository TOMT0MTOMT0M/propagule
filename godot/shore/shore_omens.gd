extends Node
## Ce que la journée tirée par la Donne (spec 012) a de particulier, dit et montré : une phrase
## au matin, une au crépuscule pour le lendemain, le ciel, le niveau de l'eau, le troupeau et la
## place de la carcasse. Aucune règle ici : l'événement vient de la Donne, ses effets de la rive.

## Codes d'événement de `DealSim.day`.
const SHOOTING_STAR := 1
const MIST := 6
const DRY_STORM := 8
const CARCASS := 13
## Événements du ciel et le nom que `night_sky.gd` leur donne.
const SKY_EVENTS := {0: "aurora", 1: "shooting_star", 2: "meteor_shower", 3: "meteorite"}
## Sons qui tiennent toute la journée : événement -> [annonce de l'ambiance, niveau].
const LOOPS := {
	6: [&"brume", 0.7],
	9: [&"crue", 0.6],
	11: [&"floraison", 0.5],
	13: [&"carcasse", 0.4],
	16: [&"eboulis", 0.4],
}
## Événement -> [le jour même, la veille au soir].
const LINES := {
	0:
	[
		"Ce soir, le ciel s'allumera : tu verras mieux dans le noir",
		"Demain soir, des lueurs au ciel"
	],
	1:
	["Ciel dégagé : ce soir, guette une étoile filante", "Demain soir, guette une étoile filante"],
	2: ["Ce soir, les étoiles vont pleuvoir", "Demain soir, une pluie d'étoiles"],
	3:
	[
		"Ce soir, une pierre de feu pourrait tomber",
		"Demain soir, le ciel pourrait lancer une pierre"
	],
	4: ["L'air est fin : cherche un halo autour du soleil", "Demain, un halo autour du soleil"],
	5: ["L'air est chargé d'eau : guette un arc-en-ciel", "Demain, peut-être un arc-en-ciel"],
	6: ["Brume épaisse : on te voit mal, et toi aussi", "Demain, la brume couvrira la rive"],
	7: ["Nuit sans lune ce soir : ne t'éloigne pas d'un gîte", "Demain, la nuit sera sans lune"],
	8: ["Orage sec : le tonnerre couvre tes pas, et les leurs", "Demain, un orage sans pluie"],
	9: ["La rivière est en crue : la traverser te coûtera", "Demain, la rivière va déborder"],
	10: ["La rivière est basse : tu la traverses plus aisément", "Demain, la rivière va baisser"],
	11: ["La rive est en fleurs : chaque plante te rassasie mieux", "Demain, la rive fleurira"],
	12: ["Un troupeau approche : à son passage, la chasse cessera", "Demain, un troupeau passera"],
	13: ["Une odeur de mort flotte sur la rive", "Demain, une odeur de mort sur la rive"],
	14: ["Les insectes éclosent : qui mange de tout se régale", "Demain, les insectes vont éclore"],
	15: ["Le gel viendra tôt : trouve ton gîte avant le soir", "Demain, le gel viendra tôt"],
	16: ["La pente roule : on t'entend trotter de plus loin", "Demain, les pierres vont rouler"],
}
const HERD_HERE := "Le troupeau passe : dans ce vacarme, personne ne chasse"
const HERD_GONE := "Le troupeau s'éloigne"
## La phrase d'accueil a d'abord toute sa place (s).
const AFTER_OPENING := 4.5
## Priorité dans le bandeau : celle du danger, sans sa couleur.
const RANK := 3

## Écart du plan d'eau aujourd'hui, en mètres : à ajouter à la montée due au temps.
var shift := 0.0

var _shore: Node
var _event := -1
var _waiting: Array[String] = []
var _herd := false
var _open := false
var _hold := AFTER_OPENING


func _init(shore: Node) -> void:
	_shore = shore
	# Après le temps qu'il fait, qui réécrit le niveau de l'eau à chaque image.
	process_priority = 100
	shore.opened.connect(func() -> void: _open = true)


## À appeler une fois la journée ouverte et les chasseurs donnés à la règle.
func morning() -> void:
	_event = int(_shore._deal.today.get("event", -1)) if _shore._dealt else -1
	_waiting.clear()
	_hold = AFTER_OPENING
	_herd = false
	shift = 0.0
	var sim: RefCounted = _shore._sim
	if sim.has_method("water_shift"):
		shift = sim.water_shift()
	_dress_sky()
	var ambience: Node = _shore._ambience
	if ambience.has_method("announce"):
		if LOOPS.has(_event):
			ambience.announce(LOOPS[_event][0], LOOPS[_event][1])
	if LINES.has(_event):
		_waiting.append(LINES[_event][0])


## Au crépuscule : ce que demain apporte.
func dusk() -> void:
	var next := int(_shore._deal.today.get("tomorrow", -1)) if _shore._dealt else -1
	if LINES.has(next):
		# La phrase du soir d'abord ; celle du matin, si elle attendait encore, n'a plus lieu d'être.
		_waiting.clear()
		_hold = AFTER_OPENING
		_waiting.append(LINES[next][1])


## Le nom que `night_sky.gd` donne à l'événement du ciel de ce soir ; vide s'il n'y en a pas.
func sky_event() -> String:
	return SKY_EVENTS.get(_event, "")


## La place de la carcasse, les jours où il y en a une : une ronde de la chasseuse y passe.
func carrion_places() -> PackedVector2Array:
	var places := PackedVector2Array()
	if _event != CARCASS or _shore._grounds.is_empty():
		return places
	var open_land: PackedVector2Array = _shore._grounds[2]
	if not open_land.is_empty():
		var rank: int = int(_shore.state.get("seed", "1")) + _shore._day * 7
		places.append(open_land[posmod(rank, open_land.size())])
	return places


## Le ciel du jour quand l'événement l'impose ; il tient alors jusqu'au soir.
func _dress_sky() -> void:
	var sky: Node3D = _shore.land.weather.sky
	var director: Node = sky.director
	director.automatic = true
	var kind := ""
	if _event == MIST:
		kind = "fog"
	elif _event == DRY_STORM:
		kind = "thunder"
	elif SKY_EVENTS.has(_event):
		kind = "clear"
	if kind.is_empty() or _shore.options.has("sky"):
		return
	sky.force(kind, true)
	director.state.temperature = director.base_temperature() + _shore._deal.warmth()
	director.automatic = false


func _process(delta: float) -> void:
	if _shore.now.is_empty():
		return
	var director: Node = _shore.land.weather.sky.director
	var state: RefCounted = director.state
	if _event == DRY_STORM and director.kind == "thunder":
		state.rain = 0.0
		state.wetness = 0.0
		state.puddle = 0.0
	RenderingServer.global_shader_parameter_set(&"wx_river", state.river_rise + shift)
	if not _open or _shore._finished:
		return
	_watch_herd()
	_hold -= delta
	var free: bool = _shore._line_rank < RANK or _shore._line_age >= _shore.LINE_SECONDS
	if not _waiting.is_empty() and _hold <= 0.0 and free:
		_hold = _shore.LINE_SECONDS
		_tell(_waiting.pop_front())


func _watch_herd() -> void:
	var sim: RefCounted = _shore._sim
	var passing: bool = sim.has_method("herd_passing") and sim.herd_passing()
	if passing == _herd:
		return
	_herd = passing
	# Le troupeau est là : la phrase qui l'annonçait n'a plus lieu d'être.
	_waiting.clear()
	if _shore._ambience.has_method("announce"):
		_shore._ambience.announce(&"troupeau", 1.0 if passing else 0.0)
	_tell(HERD_HERE if passing else HERD_GONE)


## Par le bandeau du guide : un conseil ne le recouvre pas, un danger si.
func _tell(words: String) -> void:
	_shore._line_rank = RANK
	_shore._line_age = 0.0
	_shore.spoke.emit(words, false)
	print("SHORE: omen: %s" % words)
