extends RefCounted
## Pilote de démonstration (`--autoplay`) : il ne fait qu'appuyer sur les mêmes commandes
## qu'un joueur, d'après ce que le pont montre.

const DIVIDE_AFTER := 2.5
const CHOOSE_AFTER := 3.5

## Cherche la mort au lieu de la fuir (`--doom`), pour en montrer l'écran.
var reckless := false

var _aim := Vector2.RIGHT
var _ripe := 0.0
var _open := 0.0


func steer(source: Object, me: Dictionary, delta: float) -> Vector2:
	if reckless:
		return _seek_threat(source, me)
	var best := _aim
	var score := INF
	for at: Vector2 in source.call("food"):
		var gap: Vector2 = at - me["pos"]
		# Devant de préférence : moins de demi-tours.
		var cost: float = gap.length() * (2.0 - _aim.dot(gap.normalized()))
		if cost < score:
			score = cost
			best = gap.normalized()
	var fear := 0.0
	for cell: Dictionary in source.call("cells"):
		if not cell["threat"]:
			continue
		var gap: Vector2 = me["pos"] - cell["pos"]
		var room: float = (gap.length() - cell["radius"] - me["radius"]) / me["radius"]
		if room < 2.5:
			best += gap.normalized() * 1.6 * (2.5 - maxf(room, 0.0)) / 2.5
			fear = maxf(fear, 1.0 - room / 1.2)
	source.call("send_burst", fear > 0.0 and me["burst_wait"] <= 0.0)
	_decide(source, me, delta)
	_aim = _aim.lerp(best.normalized(), 0.2).normalized()
	return _aim


func _seek_threat(source: Object, me: Dictionary) -> Vector2:
	var nearest := INF
	for cell: Dictionary in source.call("cells"):
		var gap: Vector2 = cell["pos"] - me["pos"]
		if cell["threat"] and gap.length() < nearest:
			nearest = gap.length()
			_aim = gap.normalized()
	return _aim


func _decide(source: Object, me: Dictionary, delta: float) -> void:
	_ripe = _ripe + delta if me["drafts_ready"] > 0 else 0.0
	_open = _open + delta if me["drafts_open"] > 0 else 0.0
	if _ripe > DIVIDE_AFTER:
		_ripe = 0.0
		source.call("send_divide")
	if _open > CHOOSE_AFTER:
		_open = 0.0
		source.call("send_choose", 0)
