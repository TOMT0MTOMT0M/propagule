extends "res://world/open_first_steps_proof.gd"
## Preuve « un seul message à la fois », en fenêtre (le sol se cuit sur la carte graphique) :
## à chaque image, la phrase, l'invite et le repère sont relus ; deux d'entre eux qui nomment deux
## gestes différents, et c'est un échec.
##
##   godot --path godot --windowed --resolution 1920x1080 --script res://world/open_words_proof.gd
##     -- --words=all --out=<dossier> --peaceful
##
## `bare` : un corps sans voiles suit le repère d'une plante, mange et plonge ; `drink` : il boit,
## et l'anneau de l'eau se voit et monte pendant toute la gorgée ; `drown` : il se noie presque,
## l'écran se tait, puis le repère mène à la rive ;
## `wings` : un corps à voiles apprend l'envol, puis passe devant une plante ; au clavier et à la
## manette. Le repère est un lieu : « Eau » et « Gîte » ne contredisent qu'une phrase qui mène
## ailleurs ; « À manger » nomme un geste. Rend `WORDS: PASS`. Ne vérifie pas le contraste
## (`ui/ink_proof.gd`). `shift` : le monde se recentre autour d'un corps immobile, et le repère ne
## saute pas (sans fenêtre : `open_mark_proof.gd`). Une image par contrôle dans `--out`.

const Bindings := preload("res://ui/bindings.gd")
const Lines := preload("res://shore/shore_lines.gd")
const DIVING := "dive"
const FLYING := "fly"
const EATING := "eat"
const DRINKING := "drink"
const SLEEPING := "sleep"
## Ce que chaque bout de phrase demande de faire.
const SAID := {
	"pour plonger": DIVING,
	"pour remonter": "up",
	"battre des ailes": "flap",
	"Relâche": "glide",
	"Plane, ou": "glide",
	"pour piquer": "stoop",
	"élan avec": FLYING,
	"Cours avec": FLYING,
	"anger et boire": EATING,
	"manger et à boire": EATING,
	"et boire": DRINKING,
	"et à boire": DRINKING,
	"pour manger": EATING,
	"pour boire": DRINKING,
	"pour dormir": SLEEPING,
	"ouche-toi": SLEEPING,
	"Mange et bois": EATING,
	"et bois": DRINKING,
}
const ASKED := {
	"Manger": EATING,
	"Boire": DRINKING,
	"Dormir": SLEEPING,
	"Te coucher ici": SLEEPING,
	"Tu dors. Relâche pour te lever": SLEEPING,
	"Relâche pour te lever": SLEEPING,
	"Courir": FLYING,
	"S'envoler": FLYING,
	"Planer": FLYING,
	"Battre des ailes": "flap",
	"Relâcher pour planer": "glide",
	"Piquer": "stoop",
	"Plonger": DIVING,
	"Remonter": "up",
}
## Les lieux où une phrase envoie, sous le nom du repère.
const SENT := {"Rentre": "Gîte", "mène à l'eau": "Eau", "mène à une plante": "À manger"}
const LESSON_WORDS: Array[String] = [DIVING, "up", "flap", "glide", "stoop", FLYING]
## L'anneau du repère, et l'espace permis entre lui et la chose montrée (px).
const RING := 15.0
const CLOSE := 45.0
## Recentrages essayés, et ce dont le repère peut bouger d'une image à l'autre (px).
const SHIFTS := 6
const STILL := 8.0

var _clashes := {}
var _frames := 0
var _seen_words := {}


func _run() -> void:
	var asked := str(_options.get("words", "all"))
	print("WORDS: screen %s" % root.get_visible_rect().size)
	if asked in ["all", "bare"]:
		await _bare_words()
	if asked in ["all", "drink"]:
		await _drink_words()
	if asked in ["all", "drown"]:
		await _drown_words()
	if asked in ["all", "wings"]:
		await _wings_words()
	if asked in ["all", "shift"]:
		await _shift_words()
	_let_go()
	for clash: String in _clashes:
		print("WORDS: clash on %d frames: %s" % [_clashes[clash], clash])
	var least := 60 if asked in ["shift", "drink"] else 300
	print("WORDS: %d frames read, seen %s" % [_frames, _seen_words.keys()])
	_check("no two messages ask for two gestures", _clashes.is_empty() and _frames > least)
	print("WORDS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


# --- Un corps sans voiles ---


func _bare_words() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	var life: Node3D = world._life
	await _wait(0.5)
	await _sit_by_plant(world, 9.0)
	for far: float in [9.0, 5.0, 2.6]:
		await _sit_by_plant(world, far)
		_see_seat(life, far)
		await _shot("repere-%.0f-m" % far)
	await _sit_by_plant(world, 9.0)
	await _turn_away(world)
	await _eat_then_water(world)
	life._sim.call("refill")
	life._lead = &""
	if not await _to_deep_water(world):
		_check("deep water on this map", false)
		return
	await _dive(world)


## L'anneau de l'eau, de l'approche à la dernière gorgée.
func _drink_words() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	var life: Node3D = world._life
	await _until(func() -> bool: return is_finite(life._water_gap), 20.0)
	if not _able_to("the sip", is_finite(life._water_gap), "no fresh water is known"):
		return
	life._lead = life.DRINK
	life._sought = life.WATER
	await _wait(1.2)
	var ring: Control = life._hud._bubbles[&"thirst"]
	var mark: String = life._hud._goal_words
	_check("the mark leads to water ('%s'), its ring shows" % mark, ring.visible)
	await _shot("soif-et-repere")
	await world.travel(Vector2(life._water) / 1000.0, 0.0)
	var there := func() -> bool: return life._drink_offered()
	await _until(there, 10.0)
	if not _able_to("the sip", there.call(), "« Boire » is not offered at the water"):
		return
	_see_centred(life, "to drink")
	var from: float = life.now["thirst"]
	var last := from
	var hidden := 0
	var drop := 0.0
	_down("creature_act")
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < 2500 and life.now["thirst"] < 0.99:
		await process_frame
		hidden += int(not ring.visible)
		drop = maxf(drop, last - life.now["thirst"])
		last = life.now["thirst"]
	await _shot("gorgee")
	_let_go()
	# Entre deux gorgées, la soif reprend d'un millième : ce n'est pas l'anneau qui recule.
	_check("the whole sip: the ring shows (%d frames without)" % hidden, hidden == 0)
	_check("the whole sip: it rises (falls back by %.4f at most)" % drop, drop < 0.005)
	_check("it drank (%.2f to %.2f)" % [from, last], last > minf(from + 0.05, 0.98))


func _drown_words() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	await _wait(0.5)
	if not await _to_deep_water(world):
		_check("deep water on this map", false)
		return
	await _drown(world)


## Devant la plante la plus proche, à cette distance, l'œil sur elle.
func _sit_by_plant(world: Node3D, far: float) -> void:
	var life: Node3D = world._life
	life._lead = life.FIRST
	life._sought = life._nearest_plant()
	if not _able_to("a plant to sit by", life._plants.has(life._sought), "none is sown"):
		return
	var id: int = life._sought
	var at: Vector3 = life._plants[id].position
	var spot := Vector2(at.x, at.z)
	var away: Vector2 = (_motor().position - spot).normalized()
	# Une autre plante plus proche prendrait le repère : la place qui l'évite le mieux.
	var best := -INF
	for k in 12:
		var way := Vector2.from_angle(TAU * k / 12.0)
		var alone := INF
		for other: int in life._plants:
			var there: Vector3 = life._plants[other].position
			if other != id and life._plants[other].visible:
				alone = minf(alone, (spot + way * far).distance_to(Vector2(there.x, there.z)))
		if alone > best:
			best = alone
			away = way
	var look := atan2(-away.x, -away.y)
	world.player.move_to(spot + away * far, look)
	world.player.rig._hiring = false
	life.settle()
	world._camera.face(look)
	life._lead = life.FIRST
	life._sought = id
	await _wait(0.8)


## O4 : l'anneau juste au-dessus de la plante, ses mots à côté d'elle.
func _see_seat(life: Node3D, far: float) -> void:
	var what := "%.1f m away" % far
	var hud: Control = life._hud
	var shown: bool = hud._goal.is_finite() and life._plants.has(life._sought)
	if not _able_to("%s, the mark sits on its plant" % what, shown, "no mark is shown"):
		return
	var plant := _plant_box(life)
	var gap: float = plant.position.y - (hud._goal.y + RING)
	var aside: float = absf(hud._goal.x - plant.get_center().x)
	var told := [what, gap, aside]
	_check(
		"%s, the mark sits on its plant (%.0f px above, %.0f px aside)" % told,
		gap > -4.0 and gap < CLOSE and aside < maxf(CLOSE, plant.size.x)
	)
	_check("%s, its words leave the plant bare" % what, not _words_box(hud).intersects(plant))


## La plante du repère à l'écran, en pixels de l'interface.
func _plant_box(life: Node3D) -> Rect2:
	var node: MeshInstance3D = life._plants[life._sought]
	var camera := root.get_camera_3d()
	var box := node.mesh.get_aabb()
	var area := Rect2()
	for i in 8:
		var at: Vector2 = camera.unproject_position(node.global_transform * box.get_endpoint(i))
		at /= life._root.scale
		area = Rect2(at, Vector2.ZERO) if i == 0 else area.expand(at)
	return area


func _words_box(hud: Control) -> Rect2:
	var wide: float = hud._font.get_string_size(hud._goal_words, 0, -1, 21).x
	var at: Vector2 = hud._goal + Vector2(-wide * 0.5, 44.0)
	if hud.has_method("goal_words_at"):
		at = hud.goal_words_at()
	return Rect2(at.x, at.y - 17.0, wide, 23.0)


## O5 : un but hors champ se montre par une flèche seule, au bord et du bon côté, même derrière.
func _turn_away(world: Node3D) -> void:
	var life: Node3D = world._life
	var at: Vector3 = life._plants[life._sought].position
	var way: Vector2 = Vector2(at.x, at.z) - _motor().position
	var ahead := atan2(way.x, way.y)
	var hud: Control = life._hud
	_check("in sight, a ring and no arrow", hud.is_ringed())
	for turn: float in [100.0, -100.0, 175.0, -175.0]:
		# Par le côté : la flèche garde ensuite celui d'où l'on vient.
		world._camera.face(ahead + deg_to_rad(signf(turn) * 90.0))
		await _wait(0.4)
		var side := signf((root.get_camera_3d().global_transform.affine_inverse() * at).x)
		world._camera.face(ahead + deg_to_rad(turn))
		await _wait(0.4)
		var arrow: Vector2 = hud._goal_way
		var gap: float = hud._goal.x if side < 0.0 else hud.size.x - hud._goal.x
		var told := [turn, arrow, gap]
		var good: bool = not hud.is_ringed() and arrow.x * side > 0.9 and gap < 91.0
		_check("turned by %.0f degrees, an arrow alone on its side (%s, %.0f px)" % told, good)
		await _shot("hors-champ-%.0f" % turn)
	world._camera.face(ahead)


## O7 : après la première bouchée, le repère mène à l'eau si la soif est le besoin suivant.
func _eat_then_water(world: Node3D) -> void:
	var life: Node3D = world._life
	await _until(func() -> bool: return is_finite(life._water_gap), 20.0)
	await _sit_by_plant(world, 0.9)
	await _until(func() -> bool: return int(life.now.get("target", 0)) == 1, 5.0)
	_down("creature_act")
	await _until(func() -> bool: return life.heard.has(0), 15.0)
	_let_go()
	await _wait(0.5)
	var bitten: bool = life.heard.has(0) and is_finite(life._water_gap)
	if not _able_to("after a bite, water", bitten, "no bite, or no water known"):
		return
	print("WORDS: hunger %.2f, thirst %.2f" % [life.now["hunger"], life.now["thirst"]])
	var mark: String = life._hud._goal_words
	var next: bool = life.now["thirst"] < life.now["hunger"]
	_check("after a bite, the mark leads to water ('%s')" % mark, next and mark.begins_with("Eau"))
	await _shot("apres-la-bouchee")


## O2 : la leçon s'en va dès que le geste est fait.
func _dive(world: Node3D) -> void:
	var life: Node3D = world._life
	await _until(func() -> bool: return _words(life).contains("plonger"), 20.0)
	_check("the diving words are shown", _words(life).contains("plonger"))
	_check("and its key ('%s')" % _prompt(life), _prompt(life) == "Plonger")
	_see_centred(life, "to dive")
	await _shot("touche-plonger")
	_down("creature_crouch")
	_down("swim_up")
	await _until(func() -> bool: return _motor().under, 5.0)
	await _wait(0.2)
	var left := _words(life)
	_check("under water, it no longer says to dive ('%s')" % left, not left.contains("plonger"))
	await _wait(2.0)
	_check("but to come up ('%s')" % _prompt(life), _prompt(life) == "Remonter")
	await _shot("sous-l-eau")
	_let_go()
	_down("creature_jump")
	await _until(func() -> bool: return not _motor().under, 15.0)
	_let_go()


## O7 : tant que la noyade monte, le panneau est seul à parler ; tout lâché, le souffle revient, et
## le repère mène à la rive la plus proche.
func _drown(world: Node3D) -> void:
	var life: Node3D = world._life
	var hud: Control = life._hud
	var mark := func() -> String: return hud._goal_words if hud._goal.is_finite() else ""
	# Le souffle appartient à la règle : on nage à fond jusqu'à l'épuiser.
	var wet := await _swim_round(world, 100.0)
	if not _able_to("drowning, then the shore", wet, "it never began to drown"):
		_let_go()
		return
	life._lead = life.DRINK
	life._sought = life.WATER
	await _wait(0.2)
	await _shot("noyade")
	_let_go()
	var loud := {}
	var frames := 0
	var since := Time.get_ticks_msec()
	while life.sinking and Time.get_ticks_msec() - since < 14000:
		if life.now["drowning"] > 0.0:
			frames += 1
			for said: String in [mark.call(), _words(life), _prompt(life)]:
				if not said.is_empty():
					loud[said] = true
		await process_frame
	var told := [frames, loud.keys()]
	_check("drowning, nothing but the panel (%d frames, %s)" % told, frames > 0 and loud.is_empty())
	var ashore := func() -> bool: return mark.call().begins_with("Rive")
	await _until(ashore, 4.0)
	_check("breath back, the mark leads to the shore ('%s')" % mark.call(), ashore.call())
	if not ashore.call():
		return
	var goal: Vector2i = life._goal
	var ground: float = world.land.ground.source.call("height_mm", goal.x, goal.y) / 1000.0
	var deep := _level(world) - ground
	_check("one stands there (%.1f m of water)" % deep, deep < 1.5)
	await _shot("souffle-revenu")
	var way: Vector2 = life._den.to_local_place(goal) - _motor().position
	world._camera.face(atan2(way.x, way.y))
	await _wait(0.6)
	_check("still afloat, still the shore ('%s')" % mark.call(), ashore.call())
	await _shot("vers-la-rive")


# --- Le monde se recentre ---


## Le même appel que `_recentre` dans `open_world.gd`, un pas d'un côté puis de l'autre.
func _shift_words() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	var life: Node3D = world._life
	await _wait(0.5)
	await _sit_by_plant(world, 9.0)
	await _wait(1.0)
	var quiet := await _farthest_jump(life, 20)
	var most := 0.0
	for i in SHIFTS:
		world.shift_origin(Vector2i.RIGHT if i % 2 == 0 else Vector2i.LEFT)
		most = maxf(most, await _farthest_jump(life, 6))
	var shown: bool = life._hud._goal.is_finite() and is_finite(quiet) and is_finite(most)
	if not _able_to("recentred, the mark stays put", shown, "no mark is shown"):
		return
	_check("recentred, the mark stays put (%.1f px, %.1f before)" % [most, quiet], most < STILL)


## Le plus grand pas du repère entre deux images ; `INF` s'il disparaît.
func _farthest_jump(life: Node3D, frames: int) -> float:
	var most := 0.0
	var was: Vector2 = life._hud._goal
	for i in frames:
		await process_frame
		var now: Vector2 = life._hud._goal
		most = maxf(most, now.distance_to(was)) if now.is_finite() and was.is_finite() else INF
		was = now
	return most


# --- Un corps à voiles ---


func _wings_words() -> void:
	_new_life(CreatureBody.sample(3))
	var world := await _enter()
	var life: Node3D = world._life
	await _runway(world)
	# Il a déjà mangé : le repère d'une plante passe avant l'envol.
	life._lead = &""
	var taught := func() -> bool: return world._moves.showing in ["wings", "sail"]
	await _until(taught, 25.0)
	if not taught.call():
		var seen := [life._told, life._queue, life._told_until - life._time, life.offered()]
		var able := _motor()
		print("WORDS: no lesson: %s, %s, %s" % [seen, able.flight, world._moves.taught])
	if not _able_to("the take-off is taught", taught.call(), "no lesson came"):
		return
	await _wait(0.2)
	_whole_gesture(life, &"key")
	_see_centred(life, "to take off")
	await _until(func() -> bool: return _lessoned(life), 12.0)
	_check("the words teach it too ('%s')" % _words(life), _lessoned(life))
	_see_device(world, false)
	await _shot("touche-envol")
	_press_pad()
	await _wait(0.2)
	_whole_gesture(life, &"pad")
	_see_centred(life, "to take off, pad")
	_see_device(world, true)
	await _shot("touche-envol-manette")
	_press_key()
	await _wait(0.2)
	_whole_gesture(life, &"key")
	_see_device(world, false)
	await _sit_by_plant(world, 0.9)
	await _until(func() -> bool: return int(life.now.get("target", 0)) == 1, 5.0)
	await _wait(0.3)
	if _able_to("no lesson over a meal", _prompt(life) == "Manger", "nothing to eat at hand"):
		_check("no lesson over a meal ('%s')" % _words(life), not _lessoned(life))
		await _shot("repas")


## O6 : l'invite montre courir puis bondir, sur cet appareil.
func _whole_gesture(life: Node3D, kind: StringName) -> void:
	var caps: Array[String] = []
	for cap: Node in life._hud._caps.get_children():
		if cap.get("_kind") == kind:
			caps.append(cap._words)
	var run := Bindings.key_name("creature_run")
	var jump := Bindings.key_name("creature_jump")
	if kind == &"pad":
		run = Bindings.pad_name("creature_run")
		jump = Bindings.pad_name("creature_jump")
	_check("%s: run then jump %s, '%s'" % [kind, caps, _prompt(life)], caps == [run, jump])


## La phrase affichée nomme les touches de l'appareil en main, celles que la pastille montre.
func _see_device(world: Node3D, pad: bool) -> void:
	var lesson: String = world._moves.showing
	if not _able_to("the words of this device", Lines.LINES.has(lesson), "the lesson is over"):
		return
	var said := _words(world._life)
	var what := "pad" if pad else "keys"
	_check("the words name the %s in hand ('%s')" % [what, said], said == Lines.text(lesson, pad))


## Touches et verbe, ensemble, au milieu de l'écran.
func _see_centred(life: Node3D, what: String) -> void:
	var hud: Control = life._hud
	var to: float = hud._prompt.position.x + hud._prompt.size.x
	var off: float = (hud._caps.position.x + to - hud.size.x) * 0.5
	_check("%s: keys and verb centred (%.1f px off)" % [what, off], absf(off) < 2.0)


## Une touche que rien n'emploie : le clavier est de nouveau en main.
func _press_key() -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_F13
		event.pressed = down
		Input.parse_input_event(event)


func _press_pad() -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_RIGHT_STICK
	event.pressed = true
	Input.parse_input_event(event)


func _lessoned(life: Node3D) -> bool:
	return _named(_words(life)).any(func(what: String) -> bool: return what in LESSON_WORDS)


# --- Lire l'écran ---


func _watch() -> void:
	super()
	var world := current_scene
	if world == null or world.get("is_open") != true or world._life._sim == null:
		return
	var life: Node3D = world._life
	if life._hud == null or life.now.is_empty() or life._opening:
		return
	_frames += 1
	var words := _words(life)
	var prompt := _prompt(life)
	var mark: String = life._hud._goal_words.get_slice(",", 0) if life._hud.visible else ""
	if not life._hud._goal.is_finite():
		mark = ""
	_seen_words[words] = true
	var named := _named(words)
	var asked: String = ASKED.get(prompt, "")
	var good := named.is_empty() or asked.is_empty() or asked in named
	if mark == "À manger":
		good = good and asked in ["", EATING] and (named.is_empty() or EATING in named)
	# Tant que la noyade monte, le panneau est seul à parler.
	good = good and not (life.sinking and not (words + prompt + mark).is_empty())
	# Le souffle revient : le panneau et la rive, aucun autre geste demandé.
	good = good and not (life.peril and not (words + prompt).is_empty())
	for part: String in SENT:
		if words.contains(part) and not mark.is_empty():
			good = good and mark == SENT[part]
	if not good:
		var clash := "'%s' / '%s' / '%s'" % [words, prompt, mark]
		_clashes[clash] = _clashes.get(clash, 0) + 1


func _named(words: String) -> Array:
	var found := []
	for part: String in SAID:
		if words.contains(part):
			found.append(SAID[part])
	return found


func _prompt(life: Node3D) -> String:
	var label: Label = life._hud._prompt._labels[&"act"]
	return label.text if label.is_visible_in_tree() else ""


func _check(what: String, good: bool) -> void:
	print("WORDS: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
