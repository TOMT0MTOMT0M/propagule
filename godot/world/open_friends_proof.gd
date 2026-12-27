extends SceneTree
## Preuve sans fenêtre des amis dans le monde ouvert (spec 038, règles 20 à 24). Lancée par
## `scripts/net-amis-godot.sh`, qui tient l'autre bout du lien et juge les fichiers.
##
##   … --script res://world/open_friends_proof.gd -- --role=host
##   … --script res://world/open_friends_proof.gd -- --role=guest --address=127.0.0.1:<port>
##   … --script res://world/open_friends_proof.gd -- --role=refused --address=<adresse muette>
##
## `host` : écrit deux parties, héberge, et suit le corps du robot qui entre, marche, réapparaît et
## part. `guest` : entre chez `party_host`, voyage, revient, voit l'hôte se taire, et essaie entre
## temps toutes les écritures du monde. `--unguarded` : l'invité garde son vrai livre, la preuve
## doit échouer. `refused` : n'arrive pas à entrer, puis rouvre sa partie.
## Rend `FRIENDS PROOF: PASS`.

const STAGE := "res://world/open_friends_stage.gd"
const PLAIN := "user://partie-monde.sav"
const RECORD := "user://partie-essai.sav.monde"
const SEED := 1
const SITE := "meltwater_pool"
## Le pays de `party_host.rs`.
const THEIR_SEED := 2026
const THEIR_SITE := "low_streets"
## Au-delà d'autant en une image, le corps n'a pas marché (m) ; marche vue, au moins (m).
const BOUND := 20.0
const WALKED := 6.0
const PATIENCE := 100.0
const JOURNEY := Vector2(3000.0, 0.0)
## Hors des dalles du joueur (120 m), sur le sol fin : l'ami y marche sur les siennes.
const APART := Vector2(250.0, 0.0)

var _args := {}
var _bad: Array[String] = []
var _stage: Node3D
## Ce qu'on a vu du corps suivi : images à pousser sans être montré, images montré, chemin marché,
## bonds, pire écart au sol (m).
var _hidden := 0
var _shown := 0
var _path := 0.0
var _bounds := 0
var _off := 0.0
var _last := Vector2.INF
var _strides := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	match str(_args.get("role", "")):
		"host":
			await _host()
		"guest":
			await _guest()
		"refused":
			await _fail_to_enter(str(_args.get("address", "")))
			await _go_home()
		_:
			_check("a known role", false)
	print("FRIENDS PROOF: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


func _check(what: String, good: bool) -> void:
	print("PROOF: %s %s" % ["ok" if good else "BAD", what])
	if not good:
		_bad.append(what)


func _until(what: String, done: Callable) -> bool:
	var since := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
			_check(what, false)
			return false
		_watch()
		await process_frame
	_check(what, true)
	return true


func _open(options: Dictionary) -> bool:
	# Chargé à l'exécution : un `--script` se compile avant les classes du projet.
	_stage = load(STAGE).new()
	_stage.options = options
	_stage.unguarded = _args.has("unguarded")
	root.add_child(_stage)
	return await _stage.begin()


func _shut() -> void:
	_stage.queue_free()
	await process_frame
	await process_frame


# --- L'hôte ---


func _host() -> void:
	_plant_lineage()
	if not await _open({"seed": str(SEED), "site": SITE, "host": "0", "fresh": ""}):
		_check("the host opens", false)
		return
	_check("a host still keeps his own game", _stage._write() and FileAccess.file_exists(PLAIN))
	print("PROOF: listening on %d" % _stage.friends.port())
	var friends: Dictionary = _stage.friends._friends
	if not await _until("a friend arrives", func() -> bool: return not friends.is_empty()):
		return
	if not await _until("his body shows", func() -> bool: return _shown > 0):
		return
	_check("it stayed out of sight while it grew", _hidden > 0)
	await _until("he walks", func() -> bool: return _path > WALKED)
	var before := _bounds
	_stage.shift_origin(Vector2i(1, 0))
	for i in 30:
		await process_frame
		_watch()
	_check("the origin moves without him", _bounds == before)
	await _until("he reappears far away", func() -> bool: return _bounds == 1)
	var walked := _path
	await _until("he walks again", func() -> bool: return _path > walked + WALKED)
	await _give_the_slabs_back()
	await _until("he leaves", func() -> bool: return friends.is_empty())
	await process_frame
	await process_frame
	_check("his body is gone", _bodies() == 0)
	_check("he leapt once", _bounds == 1)
	_check("his feet stay on this ground, %.2f m off at most" % _off, _off < 1.0)
	_check("his legs move", _strides.size() > 20)
	print("PROOF: hidden %d frames, shown %d, walked %.1f m" % [_hidden, _shown, _path])
	await _shut()


## Sous un ami éloigné, des dalles ; pendant un voyage, plus aucune.
func _give_the_slabs_back() -> void:
	var here: Vector2 = Vector2(_stage.place_mm()) / 1000.0
	await _stage.travel(here + APART, 0.0)
	if not await _until("slabs hold a far friend", func() -> bool: return _slabs() > 0):
		return
	_stage.travel(here, 0.0)
	await process_frame
	await process_frame
	_check("no slab is left during a journey", not _stage.is_open and _slabs() == 0)
	await _until("the journey ends", func() -> bool: return _stage.is_open)


## La vie d'une lignée, écrite comme le fait `open_door.gd`.
func _plant_lineage() -> void:
	var world: GDScript = load("res://world/open_world.gd")
	var body := Marshalls.raw_to_base64(CreatureBody.sample(3))
	var born := {"age": world.AGE, "version": world.SAVE_VERSION, "planet": world.planet()}
	born.merge({"seed": "7", "site": SITE, "cell": "", "born": body, "body": body})
	born["trame"] = {"robe": {"tint": 2, "pattern": 1, "down": 0, "iris": 1}}
	_check("a lineage is kept", world.book(RECORD).write(born))


# --- L'invité ---


func _guest() -> void:
	var asked := {"join": str(_args.get("address", "")), "record": RECORD}
	if not await _open(asked):
		_check("the guest enters", false)
		return
	var seed_now: int = _stage._seed
	_check("the country is the host's", seed_now == THEIR_SEED and _stage._site == THEIR_SITE)
	var founder := _stage.friends.founder["recipe"] as PackedByteArray
	var own: PackedByteArray = _stage.player._recipe
	_check("the species follow his founder", _stage.friends.born_of(own) == founder)
	_check("the guest keeps his own body", own == CreatureBody.sample(3) and own != founder)
	_births()
	_try_to_write()
	if not await _until("the host's body shows", func() -> bool: return _shown > 0):
		return
	var gap: float = _stage.player.motor.position.distance_to(_only().body.motor.position)
	_check("born near the host, %.1f m" % gap, gap < 30.0)
	var home: Vector2 = Vector2(_stage.place_mm()) / 1000.0
	await _stage.travel(home + JOURNEY, 0.0)
	for i in 90:
		await process_frame
	_check("too far, his body is put away", not _only().body.visible)
	_try_to_write()
	await _end_while_loading()
	await _shut()
	await _lose_the_host(asked)


## La partie finit pendant un chargement : la phrase attend que le monde soit ouvert.
func _end_while_loading() -> void:
	_stage.is_open = false
	_stage.friends._finish("host_left", "")
	for i in 3:
		await process_frame
	_check("the end takes the bodies away", _bodies() == 0)
	_check("nothing is said behind the veil", _stage.told.is_empty())
	_stage.is_open = true
	for i in 3:
		await process_frame
	var words: String = _stage.friends.WORDS["host_left"]
	_check("the end is said once the world opens", _stage.told == ([words] as Array[String]))


## Personne ne répond : ni l'attente, ni le délai, ni Échap ne retiennent le visiteur.
func _fail_to_enter(address: String) -> void:
	var friends: GDScript = load("res://world/open_friends.gd")
	for reason: String in ["no_answer", "too_long", "given_up"]:
		var asked := {"join": address, "record": RECORD}
		if reason == "too_long":
			asked["patience"] = "0.5"
		if reason == "given_up":
			Input.action_press("ui_cancel")
		friends.refusal = "?"
		var entered := await _open(asked)
		Input.action_release("ui_cancel")
		var words: String = friends.refusal
		_check(
			"%s, and the menu knows why" % reason, not entered and words == friends.REFUSALS[reason]
		)
		await _shut()


## Après les visites, la partie de l'invité se rouvre chez lui.
func _go_home() -> void:
	if not await _open({"record": RECORD}):
		_check("the guest's own game opens", false)
		return
	var own: bool = _stage._seed == 7 and _stage._site == SITE and _stage.friends == null
	_check("the guest is back in his own country", own)
	var book: RefCounted = _stage._file
	_check("with his real book", _stage._save == RECORD and not book.read().is_empty())
	# Il écrirait en sortant, et c'est normal ; ici, les fichiers doivent rester comparables.
	_stage.is_open = false
	await _shut()


## Une seconde visite, que l'hôte quitte sans un mot.
func _lose_the_host(asked: Dictionary) -> void:
	_shown = 0
	if not await _open({"join": asked["join"], "record": RECORD}):
		_check("the guest comes back", false)
		return
	await _until("the host's body shows again", func() -> bool: return _shown > 0)
	await _stage.travel(Vector2(_stage.place_mm()) / 1000.0 + APART, 0.0)
	await _until("slabs hold the far host", func() -> bool: return _slabs() > 0)
	var told: Array[String] = []
	_stage.friends.ended.connect(func(why: String, _detail: String) -> void: told.append(why))
	print("PROOF: cut the host")
	await _until("the host's silence is told", func() -> bool: return not told.is_empty())
	await process_frame
	await process_frame
	_check("the host is lost, %s" % [told], told.size() == 1 and told[0] == "host_lost")
	_check("his body goes with him", _bodies() == 0)
	var solids: Array[Node] = _stage.friends.find_children("*", "StaticBody3D", true, false)
	_check("and the slabs under him", _slabs() == 0 and solids.is_empty())
	var words: String = _stage.friends.WORDS["host_lost"]
	_check("the guest reads it", _stage.told == ([words] as Array[String]))
	_try_to_write()
	await _shut()


## Une place d'hôte absurde ne fait naître personne n'importe où.
func _births() -> void:
	var friends: GDScript = _stage.friends.get_script()
	var good: Dictionary = friends._birth_by(Vector2i(30000000, 20000000))
	_check("a sound place is taken", int(good.get("x_mm", 0)) == 30005000)
	for wrong: Vector2i in [
		Vector2i(-1, 20000000),
		Vector2i(2147483647, 20000000),
		Vector2i(5, -7),
		Vector2i(5, 2147483647)
	]:
		_check("%s is refused" % wrong, friends._birth_by(wrong).is_empty())


## Tout ce par quoi le monde ouvert touche au disque.
func _try_to_write() -> void:
	_check("the world believes it wrote", _stage._write() and _stage._may_leave())
	_stage._crowded = true
	_stage._write()
	_stage.spare_spoiled("proof", "nothing must be copied")


# --- Ce qu'on voit ---


func _only() -> RefCounted:
	var friends: Dictionary = _stage.friends._friends
	return null if friends.is_empty() else friends.values()[0]


func _bodies() -> int:
	var count := 0
	for child in _stage.friends.get_children():
		count += int(child.has_method("grow"))
	return count


func _slabs() -> int:
	return _stage.friends._floor._slabs.size() if _stage.friends._floor != null else 0


## Une image : le corps montré, dans le repère du monde, donc sans le décalage de l'origine.
func _watch() -> void:
	var friend: RefCounted = _only() if _stage.friends != null else null
	if friend == null:
		return
	var body: Node3D = friend.body
	if body == null or not body.visible or not body.is_inside_tree():
		_hidden += int(friend.growing != null)
		return
	_shown += 1
	var ground: Node3D = _stage.land.ground
	var flat := Vector2(body.position.x, body.position.z)
	var at: Vector2 = Vector2(ground.anchor) * _stage.STEP + flat
	if _last.is_finite():
		var stride: float = at.distance_to(_last)
		if stride > BOUND:
			_bounds += 1
		else:
			_path += stride
	_last = at
	if not (body.motor.swimming or body.motor.air == body.Motor.Air.FLIGHT):
		_off = maxf(_off, absf(_lowest_foot(body)))
	_strides[snappedf(body.rig.gait.cycle, 0.01)] = true


## Écart du pied posé le plus mal au sol qu'on lit sous lui.
func _lowest_foot(body: Node3D) -> float:
	var ground: Node3D = _stage.land.ground
	var worst := 0.0
	for foot: RefCounted in body.rig.feet:
		if foot.planted:
			var gap: float = foot.spot.y - ground.height(foot.spot.x, foot.spot.z)
			worst = gap if absf(gap) > absf(worst) else worst
	return worst
