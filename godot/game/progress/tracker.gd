extends RefCounted
## Compte les événements du pont et dépose dans la Strate. Aucun nœud, aucun affichage.

signal unlocked(deposit: Dictionary)
## Un compteur vient d'avancer sans encore aboutir.
signal advanced(deposit: Dictionary, left: int)

enum Sister { UNSEEN, SEEN, AWAY_FROM_ME }

const Catalog := preload("res://game/progress/catalog.gd")
const Profile := preload("res://game/progress/profile.gd")
const World := preload("res://game/game_world.gd")
const KINDS: Array[String] = ["crumb", "fiber", "drop", "pearl", "prey"]
## Une sœur est « recroisée » après s'être éloignée de tant de rayons, puis revenue.
const AWAY := 8.0
const BACK := 3.0

var profile: Profile
## Compteurs de la partie en cours.
var run := {}
var run_unlocked: Array[String] = []
## Multiplie les seuils (débogage) ; 1 en jeu.
var scale := 1.0

## Sœurs connues : identifiant -> pas encore vue, vue, ou éloignée.
var _sisters := {}


func _init(store: Profile) -> void:
	profile = store


func need(deposit: Dictionary) -> int:
	return maxi(1, ceili(deposit["need"] * scale))


## Avancée vers un dépôt : dans la partie, ou cumulée.
func value(deposit: Dictionary) -> int:
	if deposit["per_game"]:
		return run.get(deposit["counter"], 0)
	return profile.count(deposit["counter"])


## Meilleure avancée jamais vue, pour l'écran Strate.
func best(deposit: Dictionary) -> int:
	if deposit["per_game"]:
		return profile.count("best." + deposit["counter"])
	return profile.count(deposit["counter"])


func begin_game() -> void:
	run.clear()
	run_unlocked.clear()
	_sisters.clear()
	profile.add("games")


func hear(event: Dictionary, rival: bool, tier: int) -> void:
	profile.raise("best.tier", tier)
	match int(event["type"]):
		World.ATE:
			var kind := KINDS[clampi(event["kind"], 0, KINDS.size() - 1)]
			_bump("ate." + kind)
			_bump("bites")
			_reach("streak", event["streak"])
		World.TIER_UP:
			profile.raise("best.tier", event["tier"])
		World.GRAZED:
			_bump("grazed")
		World.DIVIDED:
			_sisters[event["id"]] = Sister.UNSEEN
			_bump("divided")
		World.DIED:
			_bump("deaths")
			_bump("deaths.rival" if rival else "deaths.hunter")
		World.BORN:
			if event["sister"]:
				_sisters.erase(event["id"])


## Sœurs en vue : la distance ne sert qu'à dire qu'on les a recroisées.
func watch(me: Dictionary, seen: Dictionary) -> void:
	if me.get("id", 0) == 0:
		return
	for id: int in _sisters.keys():
		if not seen.has(id):
			# Les positions ont un temps de retard sur la division : on attend de l'avoir vue.
			if _sisters[id] == Sister.SEEN:
				_sisters[id] = Sister.AWAY_FROM_ME
			continue
		var gap: float = (seen[id]["pos"] - me["pos"]).length() / me["radius"]
		if gap > AWAY:
			_sisters[id] = Sister.AWAY_FROM_ME
		elif _sisters[id] == Sister.UNSEEN:
			_sisters[id] = Sister.SEEN
		elif gap < BACK and _sisters[id] == Sister.AWAY_FROM_ME:
			_sisters.erase(id)
			_bump("sister_met")


## Ce que la rive compte : le monde de la créature n'a pas les événements de la cellule.
func count(counter: String) -> void:
	_bump(counter)


func _bump(counter: String) -> void:
	run[counter] = run.get(counter, 0) + 1
	profile.add(counter)
	profile.raise("best." + counter, run[counter])
	_check(counter)


## Pour un compteur qui est un record, comme la série.
func _reach(counter: String, level: int) -> void:
	if level <= run.get(counter, 0):
		# Série rompue puis reprise : le rappel suit la série en cours.
		_check(counter, level)
		return
	run[counter] = level
	profile.raise("best." + counter, level)
	_check(counter, level)


func _check(counter: String, current := -1) -> void:
	for deposit in Catalog.DEPOSITS:
		if deposit["counter"] != counter or profile.unlocked.has(deposit["id"]):
			continue
		var reached := value(deposit) if current < 0 else current
		if reached >= need(deposit):
			_deposit(deposit)
		else:
			advanced.emit(deposit, need(deposit) - reached)


func _deposit(deposit: Dictionary) -> void:
	var id: String = deposit["id"]
	profile.unlocked.append(id)
	run_unlocked.append(id)
	# La parure se voit tout de suite si la place est libre ; ensuite le joueur choisit.
	if not profile.prefs.has(deposit["slot"]):
		profile.prefs[deposit["slot"]] = id
	if deposit.has("title") and not profile.prefs.has("title"):
		profile.prefs["title"] = id
	profile.save()
	unlocked.emit(deposit)
