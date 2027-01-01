extends Node
## Ce que le monde ouvert dit à l'ouverture et le soir, et la nuit dormie loin du gîte
## (`docs/specs/050-la-nuit-loin-du-gite.md`, règles 11 à 14) : rentrer ou se coucher là, si la nuit
## y serait mauvaise, ce qui réveille, et la tête posée au sol. Aucune règle : `open_life.gd` porte
## l'état, et affiche. Il passe après `open_world.gd`, comme `open_mark.gd`.

const Creature := preload("res://locomotion/creature.gd")
const Stage := preload("res://shore/shore_stage.gd")
const LIE_DOWN := "Te coucher ici"
## Couché dehors, la même touche, tenue : ce qui se passe, et comment en sortir.
const GET_UP := "Relâche pour te lever"
const ASLEEP := "Tu dors. " + GET_UP
## Part de chaleur à partir de laquelle le corps souffre, comme la pastille « Brûlante ».
const STEWED := 0.7
## Le gîte est « tout près » à moins de tant (m).
const CLOSE_HOME := 40.0
## Le soir, trop loin pour rentrer ; puis ce qui s'ajoute en pays froid.
const SLEEP_OUT := "Ton gîte est trop loin pour ce soir. Mange et bois, tu dormiras dehors."
const EARLY := " Couche-toi dès que le soir tombe."
## La consigne du soir, loin du gîte ; la touche suit quand l'invite ne propose rien d'autre.
const LIE := "Couche-toi au sec"
## La nuit sera rude, d'après la cause que dit la règle (`now.outlook_why`) ; mortelle, `RISK` suit.
const HARSH := 1
const DEADLY := 2
const WHY := {
	1: "Tu es trempée : sèche-toi d'abord.",
	2: "Tu as déjà froid : cherche un couvert.",
	3: "Il pleut : couche-toi sous un couvert.",
	4: "La nuit sera froide ici : cherche un couvert.",
	5: "Il est tard : couche-toi sans attendre.",
}
const RISK := " Tu risques d'y rester."
## Mortelle, quand le gîte est encore à portée (`now.home`) ; rude, elle ne se dit pas.
const NEAR := 1
const GO_HOME := "Tu risques d'y rester cette nuit. Rentre à ton gîte."
## Mortelle, mais plus rien à faire de ce que dit la cause ; et ce que disent toutes les mortelles.
const ALONE := "Tu risques d'y rester cette nuit."
const RISKS := "Tu risques d'y rester"
## Déjà sous un couvert, on n'en cherche pas.
const SHADED := {2: "Tu as déjà froid : couche-toi sans attendre."}
## Lu, le même avertissement ne se redit pas avant tant de temps (s) ; mortel, il se redit à tant de
## là (m).
const REPEAT := 30.0
const ELSEWHERE := 5.0
## Sous cette part de chaleur, l'aube dit que la nuit a coûté : un affichage, pas une règle.
const CHILLED := 0.4
## Qui a réveillé (`detail` de l'événement 26), et de quoi le dire.
const BY_COLD := 1
const ROUSED := "Quelque chose approche. Éloigne-toi, tu te recoucheras plus loin."
const FROZEN := "Le froid te gagne."
const TO_COVER := " Cherche un couvert."
## Le bord de l'image bat tant que le froid tient éveillé, à cet intervalle (s).
const BEAT := 1.25
## Le temps de poser la tête au sol, puis de la relever (s), et la hauteur du museau (hanches).
const BOW_DOWN := 1.6
const BOW_UP := 0.5
const MUZZLE := 0.06


## « Dormir » est le mot du gîte ; à la halte, on se couche où l'on est, puis on y dort.
class Invite:
	extends "res://game/chips.gd"

	## Ce que « Dormir » devient ; vide au gîte.
	var halt := ""

	func say(title: StringName, words: String) -> void:
		var rest: String = Stage.KeyHud.ACTIONS[3]
		super(title, halt if words == rest and not halt.is_empty() else words)


## Ce soir, on sait déjà que le gîte est trop loin.
var told_far := false

var _life: Node3D
## L'avertissement qui vaut, tant que la règle ne l'a pas levé ; et où il a été dit (mm).
var _warning := ""
var _warned_at := Vector2i.ZERO
## La phrase d'ouverture ou de réveil, que rien d'ici ne coupe.
var _held := ""
## Une nuit dehors, et non au gîte : l'aube la compte.
var _slept_out := false
var _beat_at := -INF
## La tête va au sol, de 0 à 1 ; où, autour du corps (x, z) ; ce corps-là.
var _bow := 0.0
var _muzzle := Vector2.INF
var _bowed: Creature


func _init(life: Node3D) -> void:
	_life = life
	process_priority = 1


func _process(delta: float) -> void:
	if _life._sim == null or _life._opening or _life.now.is_empty():
		return
	_lie_low(delta)
	_shiver()


# --- L'ouverture ---


## Une vie neuve regarde vers son premier repère : il est à l'écran dès la première image.
func turn_to_lead() -> void:
	var sight: Array = _life._sight()
	if sight.is_empty() or _life.options.has("at"):
		return
	var here: Vector2 = _life.player.motor.position
	var way: Vector2 = _life._den.to_local_place(sight[0]) - here
	var heading := atan2(way.x, way.y)
	_life.player.move_to(here, heading)
	_life._world._camera.face(heading)


## Une seule phrase à l'ouverture : la naissance, ou ce qui presse à la reprise.
func say_opening() -> void:
	if not _life._is_judged() and not _life.now["over"]:
		return
	_life._opening = false
	if _life.now["over"]:
		return
	var words := ""
	if _life._newborn:
		words = birth_words()
	else:
		var urgent: Array = pressing()
		words = urgent[0] if _life._back.is_empty() else _life._back
		_life._lead = urgent[1]
		_life._sought = _life.NOTHING
		_life._aim()
	# Ce que la règle vient d'annoncer passe devant.
	if _life._queue.is_empty():
		_life.first_words = words
		_life._say_words(words)
		_held = words
		told_far = _life._far() and (_life.hour() >= 1.0 or words == _far_words())


## Une vie neuve.
func birth_words() -> String:
	var both: bool = _life._nearest_plant() != _life.NOTHING and is_finite(_life._water_gap)
	var goods := "manger et boire" if both else "chercher à manger et à boire"
	var home: Vector2 = _life._den.to_local_place(_life._sim.call("den"))
	if _life.player.motor.position.distance_to(home) > CLOSE_HOME:
		return "Va %s, puis rejoins ton gîte avant la nuit." % goods
	return "Ton gîte est tout près. Va %s, puis reviens-y avant la nuit." % goods


## Ce qui presse le plus, du plus grave au plus calme : la phrase, et le repère qui va avec. Le
## gîte n'en demande pas : le sien paraît dès la fin de l'après-midi, sauf trop loin pour rentrer.
func pressing() -> Array:
	var late: float = _life.hour()
	var inside: bool = _life.now["sheltered"]
	var need: StringName = _life._need()
	var least := minf(_life.now["hunger"], _life.now["thirst"])
	var cold: bool = _life.now["heat"] <= _life.ShoreHud.LOW
	var cold_words := "Tu as froid. Rentre te réchauffer à ton gîte."
	var evening := "Le soir approche. Rentre à ton gîte."
	if _life._far():
		cold_words = "Tu as froid. Couche-toi au sec, à couvert si tu peux."
		evening = _far_words()
	var cases := [
		[
			inside and late >= 1.0,
			"À l'abri. Tiens %s pour dormir jusqu'à l'aube." % _life._key(),
			&""
		],
		[least <= _life.ShoreHud.URGENT, _life._need_words(need), need],
		[cold and late >= 1.0, cold_words, &""],
		[late >= 2.0, _bid("La nuit est là.", "Rentre dormir à ton gîte."), &""],
		[late >= 1.0, _bid("Le soir tombe.", "Rentre à ton gîte."), &""],
		[_life._late() and not inside, evening, &""],
		[_life.now["wounded"], "Tu es blessée. Évite les bêtes le temps de guérir.", &""],
		[_life.now["stew"] >= STEWED, "Tu as trop chaud. Cherche l'ombre ou l'eau.", &""],
		[_life.now["sick"], "Tu es malade. Les pousses et le repos soignent.", &""],
		[least < _life.DRY, _life._need_words(need), need],
		[cold, "Tu as froid. Le jour va te réchauffer.", &""],
		[
			least < _life.PLENTY and need == _life.EAT,
			"Rien ne presse. Pense à manger avant la nuit.",
			&""
		],
		[least < _life.PLENTY, "Rien ne presse. Pense à boire avant la nuit.", &""],
		[inside, "Rien ne presse. Ton gîte t'abritera cette nuit.", &""],
	]
	for case: Array in cases:
		if case[0]:
			return [case[1], case[2]]
	return ["Rien ne presse. Sois à ton gîte avant la nuit.", &""]


# --- Le soir ---


## Le soir tombe, ou la nuit : la nouvelle, puis quoi faire. Un appel à rentrer se tait tant que le
## repère mène ailleurs, à l'eau ou à une plante, d'urgence. Avertie que la nuit serait mauvaise, ou
## à peine réveillée, elle n'apprend que la nouvelle, une fois le reste lu.
func turn(news: String, call_home: String) -> void:
	var waits := not _warning.is_empty() or _holds()
	var words := _bid(news, call_home)
	if _life._camping():
		waits = true
		words = news
	elif _life.now["sheltered"]:
		# En attente, une phrase qui nomme la touche se lirait trop tard.
		if waits or _life.acting():
			words = news
		else:
			words = "%s Tiens %s pour dormir." % [news, _life._key()]
	elif _life._far():
		told_far = true
		if waits:
			words = news
		elif not _danger().is_empty():
			# `_warn` le dit, dans la même image.
			return
	elif not _life._lead.is_empty():
		words = news
	if waits:
		_life._queue.append(words)
	else:
		_life._say_words(words)


## Rentrer ; ou, trop loin, se coucher là, sauf si la nuit y serait mauvaise. La touche ne se nomme
## ni pendant un repas, où elle mange, ni à qui la tient déjà.
func _bid(news: String, call_home: String) -> String:
	if not _life._far():
		return "%s %s" % [news, call_home]
	var danger := _danger()
	if not danger.is_empty():
		return danger
	var free: bool = _life.offered() in [0, _life.REST] and not _life.acting()
	return "%s %s%s." % [news, LIE, " : tiens %s" % _life._key() if free else ""]


func _far_words() -> String:
	return SLEEP_OUT + EARLY if _life.now.get("cold_place", false) else SLEEP_OUT


## À la suite de « Jour N. ».
func dawn_words() -> String:
	if _slept_out and not _life.now["sheltered"] and _life.now["heat"] < CHILLED:
		return "La nuit t'a refroidie."
	return "Les plantes ont repoussé."


# --- La nuit loin du gîte ---


## Ce que vaudrait la nuit ici, si elle n'est pas tranquille : la règle ne le dit que là où l'on
## peut se coucher, ou couché. Le gîte à portée, seule une nuit mortelle se dit.
func _danger() -> String:
	var grade: int = _life.now.get("outlook", -1)
	if grade < HARSH:
		return ""
	if not _life._far():
		return GO_HOME if grade == DEADLY and _life.now.get("home", 0) == NEAR else ""
	var why: int = _life.now.get("outlook_why", 0)
	var words: String = WHY.get(why, "")
	if _life.shaded:
		words = SHADED.get(why, words)
	if _life.is_lying() and "sans attendre" in words:
		words = ""
	if grade == DEADLY:
		return ALONE if words.is_empty() else words + RISK
	return words


## Après les nouvelles de la règle : le gîte vient de passer trop loin, ou la nuit serait mauvaise
## ici.
func watch_night() -> void:
	if _life._opening:
		return
	if _life.now["over"] or not _life._late():
		told_far = false
		_slept_out = false
		_warning = ""
		_life._read.clear()
		return
	if not _holds():
		_held = ""
	# Au gîte, ou trop loin désormais pour y rentrer : l'avertissement ne vaut plus.
	if _life.now["sheltered"] or (_warning == GO_HOME and _life._far()):
		_lift()
	_slept_out = _slept_out or _life._far() or _life._camping()
	if _life.is_lying():
		_hush()
	elif _life._far() and not told_far and not _holds():
		var hour: float = _life.hour()
		if hour < 1.0:
			told_far = true
			_life._say_words(_far_words())
		else:
			turn("La nuit est là." if hour >= 2.0 else "Le soir tombe.", "")
	_warn()


## Tout ce qui se dit en ce moment : ce qui attend, puis ce qui est affiché.
func _said() -> Array[String]:
	var all: Array[String] = _life._queue.duplicate()
	all.append(_life._told)
	return all


## Une phrase qui se lit en entier, l'ouverture ou un réveil, n'a pas fini.
func _holds() -> bool:
	return not _held.is_empty() and _held in _said()


## « Couche-toi » n'a plus lieu d'être.
func _hush() -> void:
	for words in _said():
		if LIE in words:
			_life.unsay(words)


## La nuit serait mauvaise ici. Une phrase par cause ; elle se redit tant qu'elle n'a pas été LUE
## (`open_life.gd`, `_read`), puis toutes les trente secondes ; mortelle, aussi là où l'on s'arrête
## ensuite, ou après un autre avertissement. Une nuit tranquille la lève, et tout est oublié. En
## marche, la règle ne juge rien : l'avertissement tient.
func _warn() -> void:
	var grade: int = _life.now.get("outlook", -1)
	if grade < 0:
		return
	var words := _danger()
	# Couchée, seul le pire se dit encore, et une seule fois.
	if _life.is_lying() and (grade < DEADLY or words.is_empty() or _knows_risk()):
		return
	if words.is_empty():
		_lift()
		return
	var here: Vector2i = _life._world.place_mm()
	if not words in _said():
		if _holds() or not _is_due(words, grade, here):
			return
		_hush()
		if not _life._queue.is_empty():
			return
		_life._say_words(words)
	_warning = words
	_warned_at = here


func _is_due(words: String, grade: int, here: Vector2i) -> bool:
	if _life._time - _life._read.get(words, -INF) >= REPEAT:
		return true
	var moved := Vector2(here - _warned_at).length() > ELSEWHERE * 1000.0
	return grade == DEADLY and (moved or words != _warning)


## Ce soir, elle a lu qu'elle risque d'y rester, ou le lit.
func _knows_risk() -> bool:
	var risky := func(words: String) -> bool: return RISKS in words
	return _life._read.keys().any(risky) or _said().any(risky)


func _lift() -> void:
	if not _warning.is_empty():
		_life.unsay(_warning)
		_warning = ""
		_life._read.clear()


## Réveillée dehors : la phrase coupe celle qu'on lisait, il reste peu de temps.
func rouse(by: int) -> void:
	# Endormie alors qu'elle pouvait rentrer : ce n'est plus le moment de lui dire que c'est trop tard.
	told_far = true
	_life.unsay(_life._told)
	_held = ROUSED
	if by == BY_COLD:
		_held = FROZEN if _life.shaded else FROZEN + TO_COVER
	_life._say_words(_held)
	if by == BY_COLD:
		_life.player.cry("pain")


## Tant que le froid la tient éveillée, le bord de l'image bat comme sous un coup : la phrase seule
## se manquerait, et la nuit reprend vite son allure.
func _shiver() -> void:
	var shaken: bool = _life._camping() and not _life.is_resting()
	if shaken and _life._time >= _beat_at:
		_beat_at = _life._time + BEAT
		_life._hud.hurt()


## Couchée dehors, elle pose la tête au sol et le tronc s'abaisse : la prise d'un repas, tenue. Rien
## de plus bas n'existe encore pour un corps vivant.
func _lie_low(delta: float) -> void:
	var body: Creature = _life.player
	var down: bool = _life._camping()
	if _bowed != body:
		_bowed = body
		_bow = 0.0
	if _bow == 0.0 and not down:
		return
	if body._feeding != null and body._feeding.active():
		# Le geste du repas finit d'abord : il tient la même bouche.
		_bow = 0.0
		return
	if _bow == 0.0:
		_muzzle = _muzzle_of(body)
	_bow = move_toward(_bow, 1.0 if down else 0.0, delta / (BOW_DOWN if down else BOW_UP))
	body.rig.mouth_weight = smoothstep(0.0, 1.0, _bow)
	body.rig.mouth_target = _on_ground(body, _muzzle) if _bow > 0.0 else Vector3.INF


## Où le museau touche le sol sans que les pieds bougent, autour du corps.
func _muzzle_of(body: Creature) -> Vector2:
	var ahead := body.motor.forward() * body.rig.mouth_rest.z
	var spot := body.feed_spot(_on_ground(body, ahead))
	return Vector2(spot.x, spot.z) - body.motor.position


func _on_ground(body: Creature, off: Vector2) -> Vector3:
	var at: Vector2 = body.motor.position + off
	var ground: float = _life.land.ground.height(at.x, at.y)
	return Vector3(at.x, ground + MUZZLE * body.plan.hip_height, at.y)


## La phrase qui nomme la touche pour cette action ne vaut plus. « Couche-toi » se lit en marchant,
## quand la halte ne se propose pas encore : elle reste jusqu'à ce qu'on soit couché ou qu'une autre
## action passe devant.
func is_done_with(act: int) -> bool:
	if _life._far() and act == _life.REST:
		return _life._camping() or not _life.offered() in [0, _life.REST]
	return _life.offered() != act
