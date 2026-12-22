extends Node
## Le guide : lit les événements et l'état du pont, choisit une ligne de `guide_lines.gd`, et sa
## file décide quand la montrer (rang, durée, pause entre deux messages, anti-répétition).

signal spoke(words: String)

const Lines := preload("res://game/guide_lines.gd")
const World := preload("res://game/game_world.gd")
const SECONDS := 3.2
const GAP := 6.0
const PATIENCE := 5.0
const PAUSE := 1.0
const URGENT := 3
## Seuils d'affichage, pas des règles.
const LOW_ENERGY := 0.2
const NEAR_TIER := 0.85
const CLOSE := 0.75
const FAR := 0.4
const BURST_HINT := 25.0

var enabled := true:
	set(value):
		enabled = value
		if not value:
			_queue.clear()
			_hush()

var _clock := 0.0
var _queue: Array[Dictionary] = []
var _current := {}
var _since := PAUSE
var _said_at := {}
var _times := {}
var _done := {}
var _last := {}
var _alarmed := false


func say(id: String, values := {}) -> void:
	var line: Dictionary = Lines.LINES[id]
	if not enabled or _times.get(id, 0) >= line.get("times", 1 << 30):
		return
	var known: int = mini(_done.get(line.get("learned", ""), 0), 5)
	if _clock - _said_at.get(id, -INF) < line.get("gap", GAP) * pow(2.0, known):
		return
	if _queue.any(func(entry: Dictionary) -> bool: return entry["id"] == id):
		return
	var words := tr(line["text"]).format(values)
	_queue.append({"id": id, "words": words, "rank": line["rank"], "born": _clock})


func forget(id: String) -> void:
	_queue = _queue.filter(func(entry: Dictionary) -> bool: return entry["id"] != id)
	if _current.get("id", "") == id:
		_hush()


func _process(delta: float) -> void:
	_clock += delta
	_since += delta
	if not _current.is_empty() and _since >= SECONDS:
		_hush()
	_queue = _queue.filter(
		func(entry: Dictionary) -> bool: return _clock - entry["born"] < PATIENCE
	)
	if _queue.is_empty():
		return
	var best := _queue[0]
	for entry in _queue:
		if entry["rank"] > best["rank"]:
			best = entry
	# Une urgence coupe la parole, sauf à une autre urgence.
	if best["rank"] >= URGENT:
		if _current.get("rank", 0) >= URGENT:
			return
	elif not _current.is_empty() or _since < PAUSE:
		return
	_queue.erase(best)
	_current = best
	_since = 0.0
	_said_at[best["id"]] = _clock
	_times[best["id"]] = _times.get(best["id"], 0) + 1
	spoke.emit(best["words"])


func _hush() -> void:
	if not _current.is_empty():
		_current = {}
		_since = 0.0
		spoke.emit("")


func _learn(what: String) -> void:
	_done[what] = _done.get(what, 0) + 1


func hear(event: Dictionary) -> void:
	match event["type"]:
		World.ATE:
			say("first_bite")
			if event["gained"] < event["value"]:
				say("gut_full")
				_learn("full")
		World.TIER_UP:
			forget("tier_near")
			say("tier_up")
		World.TOUCHED:
			say("touched")
		World.GRAZED:
			say("grazed")
		World.DIVIDED:
			_learn("divide")
			forget("ripe")
			say("divided")
		World.DRAFTS:
			say("drafts")
		World.DRAFTED:
			forget("drafts")
			say("drafted")
		World.DIED:
			_queue.clear()
			say("died")
		World.BORN:
			if _times.has("died"):
				say("reborn")
		World.REFUSED:
			if event["reason"] == World.NOT_READY:
				say("not_ready")


## Une fois par image. `cells` : les cellules affichées, avec `owner`, `threat` et `in_view`.
func watch(me: Dictionary, danger: float, cells: Dictionary) -> void:
	var before := _last
	_last = me
	if before.is_empty() or before["id"] == 0 or me["id"] == 0:
		_alarmed = false
		return
	if before["protected"] and not me["protected"]:
		say("shield_over")
	if me["bursting"] and not before["bursting"]:
		_learn("burst")
	elif before["bursting"] and not me["bursting"]:
		say("burst_rest")
	if me["appetite"] and not before["appetite"]:
		say("streak")
		_learn("streak")
	if me["energy"] < LOW_ENERGY:
		say("energy_low")
	if me["progress"] >= NEAR_TIER and before["progress"] < NEAR_TIER:
		say("tier_near")
	if me["drafts_ready"] > 0:
		say("ripe")
	if _clock > BURST_HINT and not _done.has("burst"):
		say("burst")
	# Deux seuils : pas de bégaiement quand la menace oscille.
	if danger < FAR:
		_alarmed = false
	elif danger > CLOSE and not _alarmed and not me["protected"]:
		_alarmed = true
		say("threat" if me["burst_wait"] <= 0.0 else "threat_tired")
	for state: Dictionary in cells.values():
		if state["owner"] != 0 and state["threat"] and state["in_view"]:
			say("rival_big", {"name": World.Lineages.title(state["owner"])})
