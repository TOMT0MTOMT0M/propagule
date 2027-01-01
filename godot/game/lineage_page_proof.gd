extends "res://game/lineage_proof_tools.gd"
## Preuve de la page de lignée (spec 039), sans affichage : le vrai menu, de vraies touches, de
## vrais fichiers de partie.
##
##   godot --headless --path godot --script res://game/lineage_page_proof.gd
##
## Après `--` : `--say` écrit chaque constat, `--only=<cas>` ne joue qu'un cas (`cases`, plus bas).
## En fenêtre, `--only=images --out=<dossier>` photographie la page de huit parties sur l'eau du
## menu, sur du clair et sur du noir, mesure le contraste de chaque ligne et dit le réglage vidéo ;
## `--shots=un-corps-dalle-eau,cellule-eau` n'en prend que quelques-unes.
##
## `APPDATA` doit être un dossier d'essai : le nom de son dossier doit contenir `lignee`, sinon rien
## n'est lancé. Rend `LINEAGE: PASS`. Sans affichage : ni le verre, ni les corps, ni le contraste.

const GAME := "res://scenes/game.tscn"
const Rules := preload("res://editor/trame_rules.gd")
const TramePassage := preload("res://game/trame_passage.gd")
const Robe := preload("res://editor/trame_robe.gd")
const Colony := preload("res://ui/colony.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const CystPanel := preload("res://ui/cyst_panel.gd")
const KysteUi := preload("res://kyste/kyste_ui.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const LEAVE := "Laisser vivre sans toi"
const AFTER := "Une autre lignée va naître.\nTu ne pourras plus reprendre celle-ci."
const BUSY := "Cette partie est ouverte ailleurs. Ferme l'autre fenêtre du jeu avant de continuer."
const NO_BODY := "Ton corps ne peut plus être montré."
const SOON := "Ton corps se prépare."
## Une peau se calcule en bien plus d'images que cela.
const TOO_FAST := 3
const LEAST_CONTRAST := 4.5
## Ce qu'on glisse sous la page ; vide : l'eau du menu.
const FAMILIES: Array[String] = ["eventail", "dalle", "echasses", "chapelet"]
const BACKDROPS := {"eau": null, "clair": Color(0.9, 0.92, 0.9), "noir": Color(0.01, 0.02, 0.02)}

var _only := ""
var _out := ""
## Les images voulues (`un-corps-dalle-eau`) ; vide : toutes.
var _shots := PackedStringArray()


func _initialize() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().contains("lignee"):
		print("LINEAGE: REFUSED (APPDATA n'est pas un dossier d'essai)")
		quit(1)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=")
		elif argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=").split(",", false)
	_run.call_deferred()


func _run() -> void:
	_first = CreatureBody.heir(Lineages.recipe("darter"))
	_last = CreatureBody.litter(_first, {"run": 1000}, 4)[0]["recipe"]
	_check("two bodies to tell apart", not _last.is_empty() and _last != _first)
	_lay_all()
	change_scene_to_file(GAME)
	await _until(func() -> bool: return _screen() == &"home")
	await _wait(1.0)
	var cases := {
		"whole": _whole_life,
		"frame": _framed,
		"angle": _best_side,
		"calm": _empty_water,
		"refused": _refused_skin,
		"busy": _held_elsewhere,
		"paces": _paces_hold,
		"press": _double_press,
		"back": _way_back,
		"old": _old_lives,
		"broken": _broken_lives,
		"early": _left_early,
		"alone": _left_alone,
	}
	for name: String in cases:
		if _only.is_empty() or _only == name:
			await cases[name].call()
	if _only == "images":
		await _images()
	_clean()
	print("LINEAGE: %d checks" % _count)
	print("LINEAGE: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	quit()


# --- Les cas ---


## Une partie d'aujourd'hui : deux corps, douze jours, un lieu ; le menu ne gèle pas.
func _whole_life() -> void:
	await _open_cards()
	var notes := _pick()._cards[0].find_children("*", "Label", true, false)
	var note := func(l: Label) -> bool: return l.text == "Monde ouvert, jour 12, La Saumure"
	_check("the card says where it is", notes.any(note))
	await _focus("darter", "Recommencer")
	var usual := 0
	for i in 60:
		var at := Time.get_ticks_msec()
		await process_frame
		usual = maxi(usual, Time.get_ticks_msec() - at)
	await _tap(KEY_ENTER)
	var page: Control = _pick()._page
	var bodies: Array = page._portraits.duplicate()
	_check("the page comes before the bodies", bodies.size() == 2 and not bodies[0].is_ready())
	var frames := 0
	var longest := 0
	var over := 0
	while not bodies.all(func(p: Node) -> bool: return p.is_ready()) and frames < 20000:
		var at := Time.get_ticks_msec()
		await process_frame
		frames += 1
		longest = maxi(longest, Time.get_ticks_msec() - at)
		over += int(Time.get_ticks_msec() - at > 100)
	print("LINEAGE: longest frame %d ms, %d over 100, usual %d ms" % [longest, over, usual])
	_check("the bodies grow aside, %d frames" % frames, frames > TOO_FAST and frames < 20000)
	await process_frame
	_says(["Ton premier corps", "Ton dernier corps", "Tes jours : 12", "Ton lieu : La Saumure"])
	_says(["La Filante", LEAVE, AFTER])
	var room: Control = page.find_children("*", "Button", true, false)[1].get_child(1)
	_check("the button holds its words", room.get_combined_minimum_size() <= room.size)
	_check("its lines are evenly spaced", _even_lines(room))
	_check("and they are only there", not _reads("Quand la suivante"))
	var shown: bool = bodies[0]._recipe == _first and bodies[1]._recipe == _last
	_check("the first body, then the last", shown)
	_check("at the same scale", is_equal_approx(bodies[0]._far, bodies[1]._far))
	await _escape_all()
	await _write(_life({"body": _pack(_first)}), DARTER)
	await _open("darter")
	_says(["Ton corps n'a pas changé"])
	_check("one body when it never changed", _pick()._page._portraits.size() == 1)
	await _escape_all()
	await _write(_life(), DARTER)


## Le cadre : chaque famille remplit sa carte sans en sortir, et deux tailles se comparent.
func _framed() -> void:
	for i in FAMILIES.size():
		await _write(_of_family(i), GLEANER)
		await _open("gleaner")
		await _grown()
		var alone: Node = _pick()._page._portraits[0]
		_fits(alone, FAMILIES[i])
		_fills([alone], FAMILIES[i])
		await _escape_all()
	await _write(_small_then_large(), GLEANER)
	await _open("gleaner")
	await _grown()
	var both: Array = _pick()._page._portraits
	for i in 2:
		_fits(both[i], ["small", "large"][i])
	_fills(both, "small and large")
	var small := _seen(both[0], false)
	var large := _seen(both[1], false)
	_check("the large one looks larger", large.size.y > small.size.y * 1.15)
	# Les os seuls : la patte du grand est plus épaisse.
	_check("on the same ground", absf(large.end.y - small.end.y) < 0.05)
	await _escape_all()
	await _write(_life(), GLEANER)


func _fits(portrait: Node, what: String) -> void:
	var body := _seen(portrait, false)
	var all := body.merge(_seen(portrait, true)) if not portrait._veils.is_empty() else body
	print("LINEAGE: %s: body %s, with its veils %s" % [what, body, all])
	_check("%s: nothing is cut" % what, Rect2(0.0, 0.0, 1.0, 1.0).encloses(all))
	_check("%s: no shadow is cut" % what, _shadows_are_whole(portrait))
	_check("%s: its head is on our side" % what, _nearer_than_the_rump(portrait))


## Le plus grand prend 70 % de la carte dans un sens, à la peau près : ici on ne lit que les os.
func _fills(portraits: Array, what: String) -> void:
	var page: Script = _pick()._page.get_script()
	var share: float = (page.SLOT_HEIGHT - page.CAPTION_HEIGHT) / page.SLOT_HEIGHT
	var most := 0.0
	for portrait: Node in portraits:
		var body := _seen(portrait, false)
		most = maxf(most, maxf(body.size.x, body.size.y * share))
	_check(
		"%s: it fills %d %% of the card" % [what, roundi(most * 100.0)], most > 0.55 and most < 0.75
	)


## Où l'image montre les os de ce corps, tels que le squelette les porte ; en parts de l'image.
func _seen(portrait: Node, veils: bool) -> Rect2:
	var skeleton: Skeleton3D = portrait._build._skeleton
	var plan: RefCounted = portrait._build.plan
	var box := Rect2()
	var first := true
	for i in plan.bones.size():
		if (plan.bones[i].veil != 0) != veils:
			continue
		var moved: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(i)
		for end: Vector3 in [plan.bones[i].head, plan.bones[i].tail]:
			var at: Vector3 = moved * plan.bones[i].rest.affine_inverse() * end
			var spot: Vector2 = portrait._eye.unproject_position(at) / Vector2(portrait.size)
			box = Rect2(spot, Vector2.ZERO) if first else box.expand(spot)
			first = false
	return box


## Le bord de chaque disque posé au sol, aux deux bouts du va-et-vient de la vue.
func _shadows_are_whole(portrait: Node) -> bool:
	var was: float = portrait._age
	var out := Rect2(0.5, 0.5, 0.0, 0.0)
	var discs := portrait.find_children("*", "MeshInstance3D", false, false)
	for swing: float in [-1.0, 0.0, 1.0]:
		portrait._age = swing * PI * 0.5 / 0.4
		portrait._aim(portrait._far)
		for disc: MeshInstance3D in discs:
			var wide := (disc.mesh as PlaneMesh).size * 0.5
			for i in 40:
				var edge := Vector2.from_angle(TAU * i / 40.0) * wide
				var at := disc.global_position + Vector3(edge.x, 0.0, edge.y)
				out = out.expand(portrait._eye.unproject_position(at) / Vector2(portrait.size))
	portrait._age = was
	portrait._aim(portrait._far)
	print("LINEAGE: shadows %s, from %.3f m" % [out, portrait._far])
	var legs: int = portrait._build.plan.legs.size()
	return discs.size() == legs + 1 and Rect2(0.0, 0.0, 1.0, 1.0).encloses(out)


func _nearer_than_the_rump(portrait: Node) -> bool:
	var plan: RefCounted = portrait._build.plan
	var eye: Vector3 = portrait._eye.global_position
	var rump: Vector3 = (
		plan.bones[plan.bones.size() - 1].tail
		if plan.tail.is_empty()
		else (plan.bones[plan.tail[plan.tail.size() - 1]].tail)
	)
	return eye.distance_to(plan.bones[plan.head].tail) < eye.distance_to(rump)


func _grown() -> void:
	var bodies: Array = _pick()._page._portraits
	await _until(func() -> bool: return bodies.all(func(p: Node) -> bool: return p.is_ready()))
	await _shown()


## Ses corps sont à leur place et opaques.
func _shown() -> void:
	var page: Control = _pick()._page
	await process_frame
	await process_frame
	var clear := func(p: Sprite2D) -> bool: return p.modulate.a == 1.0
	await _until(func() -> bool: return page._moved == 1.0 and page._pictures.all(clear))
	await process_frame


## Deux corps de La Trame, de la même cellule : court et maigre, puis long et haut sur pattes.
func _small_then_large() -> Dictionary:
	var cell := Lineages.recipe("hoarder")
	var small := {"size": 1, "legs": 1, "brawn": 1, "flesh": 1}
	var large := {"size": 3, "legs": 3, "flesh": 3}
	var made := {"cell": _pack(cell)}
	made["born"] = _pack(Rules.composed_body(cell, small)["recipe"])
	made["body"] = _pack(Rules.composed_body(cell, large)["recipe"])
	return _life(made)


func _of_family(number: int) -> Dictionary:
	var body := _pack(CreatureBody.sample(3 + number))
	return _life({"born": body, "body": body})


## La tête et les yeux se voient, jugés sur la vraie peau quand le portrait ne lit que les os ; et
## deux corps se montrent sous le même angle.
func _best_side() -> void:
	for i in FAMILIES.size():
		await _write(_of_family(i), GLEANER)
		await _open("gleaner")
		await _grown()
		var portrait: Node = _pick()._page._portraits[0]
		var solid := await _solid(CreatureBody.sample(3 + i))
		var now := _shows_from(portrait, solid, portrait.facing)
		var most := 0
		for step in 13:
			most = maxi(most, _shows_from(portrait, solid, 0.3 + step * 0.08).x)
		var words := [FAMILIES[i], portrait.facing, now.x, most, now.y]
		_check("%s: at %.2f, %d eyes of %d at best, head %d %%" % words, now.x >= most - 1)
		_check("%s: at least one eye, and the head" % FAMILIES[i], now.x > 0 and now.y >= 60)
		_check("%s: three-quarter" % FAMILIES[i], absf(portrait.facing - 0.8) <= 0.5)
		_check("%s: its paws are read on the skin" % FAMILIES[i], _on_their_shadows(portrait))
		await _escape_all()
	await _write(_small_then_large(), GLEANER)
	await _open("gleaner")
	await _grown()
	var both: Array = _pick()._page._portraits
	_check("one angle for two bodies", both[0].facing == both[1].facing)
	await _escape_all()
	await _write(_life(), GLEANER)


## Sa peau, calculée à part, comme un solide que des rayons traversent.
func _solid(recipe: PackedByteArray) -> Array:
	var body := CreatureBody.new()
	body.load(recipe)
	body.grow_skin(TramePassage.coat_of(PackedByteArray(), Robe.of({}))["pattern"])
	await _until(func() -> bool: return body.skin_ready())
	var data := body.take_skin()
	var points: PackedVector3Array = data["vertices"]
	var faces := PackedVector3Array()
	for i: int in data["indices"]:
		faces.append(points[i])
	var solid := TriangleMesh.new()
	solid.create_from_faces(faces)
	return [solid, data["eyes"]]


## Les yeux que rien ne cache de là, et la part de la tête (en pour cent).
func _shows_from(portrait: Node, solid: Array, turn: float) -> Vector2i:
	var way: Vector3 = portrait._way(turn)
	var skin: TriangleMesh = solid[0]
	var eyes := 0
	for eye: Dictionary in solid[1]:
		var out: Vector3 = eye["out"]
		var from: Vector3 = eye["center"] + out * eye["radius"] * 1.6
		eyes += int(out.dot(way) > 0.1 and skin.intersect_ray(from, way).is_empty())
	var head: Object = portrait._build.plan.bones[portrait._build.plan.head]
	var side := way.cross(Vector3.UP).normalized()
	var seen := 0
	for i in 20:
		var around: Vector3 = side.rotated(way, TAU * i / 20.0) * head.radius_tail * 0.7
		var hit := skin.intersect_ray(head.tail + around + way * 20.0, -way)
		if not hit.is_empty():
			seen += int(hit["position"].distance_to(head.tail) < head.radius_tail * 1.6)
	return Vector2i(eyes, seen * 5)


## Chaque patte a son ombre, dessous et autour d'elle.
func _on_their_shadows(portrait: Node) -> bool:
	var plan: RefCounted = portrait._build.plan
	var good: bool = portrait._soles.size() == plan.legs.size()
	for i in portrait._soles.size():
		var sole: AABB = portrait._soles[i]
		var paw: Object = plan.bones[plan.legs[i].paw]
		var middle: Vector3 = (paw.head + paw.tail) * 0.5
		var flat := Vector3(middle.x, sole.position.y, middle.z)
		good = good and sole.grow(0.001).has_point(flat) and sole.position.y < middle.y
	return good


## La page ouverte, l'eau du menu est vide derrière elle ; elle se repeuple par tous les chemins.
func _empty_water() -> void:
	var swarm: CanvasItem = current_scene._stage._world
	var full := func() -> bool: return swarm.visible and swarm.modulate == Color.WHITE
	var empty := func() -> bool: return not swarm.visible
	await _open_cards()
	_check("the water is full behind the cards", full.call())
	await _focus("darter", "Recommencer")
	await _tap(KEY_ENTER)
	var steps := {}
	while swarm.visible and steps.size() < 1000:
		steps[steps.size()] = swarm.modulate.a
		await process_frame
	_check("it fades, in %d frames" % steps.size(), steps.values().any(_is_between))
	await _settle()
	_check("nothing behind the page", empty.call())
	await _tap(KEY_ENTER)
	await _settle()
	_check("full again after its button", full.call() and _cards())
	for way: String in ["Échap", "B"]:
		await _tap(KEY_ENTER)
		await _settle()
		_check("empty again", empty.call())
		if way == "B":
			await _pad(JOY_BUTTON_B)
		else:
			await _tap(KEY_ESCAPE)
		await _settle()
		_check("full again after %s" % way, full.call() and _cards())
	await _tap(KEY_ENTER)
	await _settle()
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	_check("full again behind the pace", full.call() and _paces())
	await _tap(KEY_ESCAPE)
	await _settle()
	_check("empty when the page comes back", empty.call())
	# Deux Échap de suite, le fondu en cours ; puis l'écran libéré d'un coup.
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	await _until(_nobody_leaves)
	_check("full again in the menu", _screen() == &"home" and full.call())
	await _open("darter")
	_check("empty before the end", empty.call())
	_pick().free()
	_check("full again when all is dropped", full.call())
	current_scene._ui.open(&"home")
	await _wait(0.3)


func _is_between(share: float) -> bool:
	return share > 0.0 and share < 1.0


## Un corps lent se prépare, il n'est pas refusé : l'autre se montre, puis lui fait sa place sans
## saut. Un corps refusé le dit dans sa carte.
func _refused_skin() -> void:
	await _write(_small_then_large(), GLEANER)
	await _open_cards()
	await _focus("gleaner", "Recommencer")
	await _tap(KEY_ENTER)
	var page: Control = _pick()._page
	var bodies: Array = page._portraits.duplicate()
	var late: Sprite2D = page._pictures[1]
	bodies[1]._build.set_process(false)
	_check("both are on their way", _count_of(SOON) == 2)
	await _until(func() -> bool: return page._pictures[0].modulate.a == 1.0)
	_check("the small one does not wait", bodies[0]._far > 0.0 and not bodies[1].is_ready())
	bodies[1]._age = 1000.0
	await _wait(0.5)
	_check("the slow one is still on its way", _count_of(SOON) == 1 and not _reads(NO_BODY))
	var alone: float = bodies[0]._far
	bodies[1]._build.set_process(true)
	await _until(func() -> bool: return bodies[1].is_ready())
	var trail: Array[float] = [alone]
	var early := false
	while page._moved < 1.0 or trail.size() == 1:
		await process_frame
		trail.append(bodies[0]._far)
		early = early or (page._moved < 1.0 and late.modulate.a > 0.0)
	var most := 0.0
	for i in range(1, trail.size()):
		most = maxf(most, absf(trail[i] - trail[i - 1]))
	var whole := absf(trail[-1] - alone)
	print("LINEAGE: from %.2f m to %.2f m, by %.2f at most" % [alone, trail[-1], most])
	_check("its place is made in %d steps" % trail.size(), whole > 0.1 and most < whole * 0.5)
	_check("before it is seen", not early)
	await _shown()
	_check("then the same scale", bodies[0]._far == bodies[1]._far and bodies[1]._far == page._to.y)
	_check("and nothing left to say", _count_of(SOON) == 0 and not _reads(NO_BODY))
	await _escape_all()
	await _write(_life(), GLEANER)
	await _open_cards()
	await _focus("darter", "Recommencer")
	await _tap(KEY_ENTER)
	page = _pick()._page
	bodies = page._portraits.duplicate()
	bodies[0]._build.set_process(false)
	await _until(func() -> bool: return bodies[0]._build.body.skin_ready())
	bodies[0]._build._growing = false
	await _until(func() -> bool: return bodies[1].is_ready())
	await _shown()
	_says([NO_BODY, "Ton premier corps", "Ton dernier corps"])
	_check("the other is there", page._portraits == [bodies[1]] and page._pictures.size() == 1)
	_check("and seen", bodies[1]._far > 0.0 and _count_of(SOON) == 0)
	await _place_can_be_taken("refused skin")


func _count_of(words: String) -> int:
	var labels := _pick()._page.find_children("*", "Label", true, false)
	return labels.filter(func(l: Label) -> bool: return l.text == words and l.visible).size()


## La partie est tenue par un autre programme : la page le dit, et le bouton dit ce qu'il coûte.
func _held_elsewhere() -> void:
	var now := [{"age": "busy"}]
	var held := {"darter": "Ouverte ailleurs"}
	await _open_cards()
	var fake := LineagePick.new(
		current_scene._stage, held, func(_id: String) -> Dictionary: return now[0]
	)
	_pick().free()
	current_scene._ui.root().add_child(fake)
	await _settle()
	await _focus("darter", "Recommencer")
	await _tap(KEY_ENTER)
	await _settle()
	_says([BUSY, LEAVE, AFTER])
	_check("no body, no day", _pick()._page._portraits.is_empty() and not _reads("Tes jours"))
	await _tap(KEY_RIGHT)
	_check("the button is at hand", _named(root.gui_get_focus_owner()) == LEAVE)
	# L'autre programme la rend : la page se relit à chaque ouverture.
	await _tap(KEY_ESCAPE)
	await _settle()
	now[0] = _life()
	await _tap(KEY_ENTER)
	_says(["Ton premier corps", "Tes jours : 12"])
	_check("nobody holds it any more", not _reads(BUSY))
	fake.free()
	current_scene._ui.open(&"home")
	await _wait(0.3)
	# La même chose par le vrai menu et de vrais fichiers.
	await _open_cards()
	await _write(_life({"day": 13}), DARTER)
	await _focus("darter", "Recommencer")
	await _tap(KEY_ENTER)
	_says(["Tes jours : 13"])
	await _escape_all()
	await _write(_life(), DARTER)


## Deux appuis de suite n'emportent rien : ni à l'entrée des cartes, ni sur la carte, ni sur la
## page, ni en revenant au menu.
func _double_press() -> void:
	await _focus("", "Nouvelle lignée")
	await _twice(KEY_ENTER)
	await _wait(0.3)
	_check("twice in the menu: the cards, nothing resumed", _pick() != null and _cards())
	await _settle()
	(_pick().get_node("Back").find_children("*", "Button", true, false)[0] as Button).grab_focus()
	await _twice(KEY_ENTER)
	await _wait(0.3)
	_check("twice on the way back: still the menu", _screen() == &"home" and _still_home())
	await _until(_nobody_leaves)
	await _open_cards()
	await _focus("darter", "Recommencer")
	await _twice(KEY_ENTER)
	_check("twice on the card: still the page", _pick()._page != null and _pick()._paces == null)
	_check("the focus is on the way back", root.gui_get_focus_owner().text == "Retour")
	await _settle()
	await _tap(KEY_RIGHT)
	_check("the other button is at hand", _named(root.gui_get_focus_owner()) == LEAVE)
	await _twice(KEY_ENTER)
	await _wait(0.3)
	_check("twice on the page: the pace is still asked", _picked.is_empty() and _paces())
	await _escape_all()
	await _long_second_press()


## Aucun texte ne sort de sa vésicule : les allures, la page d'une lignée et les deux catalogues du
## Kyste. Une explication trop longue passe à la ligne, et le bouton grandit.
func _paces_hold() -> void:
	# Sans affichage, la fenêtre a 64 points de côté : rien ne s'y range.
	var narrow := root.size
	root.size = Vector2i(1920, 1080)
	await _wait(0.3)
	await _open("darter")
	for button: Button in _told_within(_pick()._page, 1, "the page"):
		_is_tall(button, 112.0)
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	_check("the paces are open", _paces())
	if not _paces():
		return
	var paces: Control = _pick()._paces
	for button: Button in _told_within(paces, 3, "the paces"):
		_check("%s: one line" % _named(button), _detail(button).get_line_count() == 1)
		_is_tall(button, 96.0)
	var rough: Button = _told_within(paces, 3, "the paces")[2]
	var back: Button = paces.find_children("*", "Button", true, false)[3]
	var short := _detail(rough).text
	_detail(rough).text = " ".join([short, short, short])
	await _wait(0.3)
	_told_within(paces, 3, "a long pace")
	_check("a long pace: on more lines", _detail(rough).get_line_count() > 1)
	_check("a long pace: a taller glass", rough.size.y > 96.0)
	var end := rough.get_global_rect().end.y
	_check("a long pace: nothing below is covered", back.get_global_rect().position.y >= end)
	_detail(rough).text = short
	await _wait(0.3)
	_is_tall(rough, 96.0)
	await _escape_all()
	for panel: Colony in [CystPanel.new(), _kyste_catalogue()]:
		panel.theme = THEME
		root.add_child(panel)
		panel.show()
		await _wait(0.3)
		for button: Button in _told_within(panel, 6, "the Kyste"):
			_is_tall(button, 72.0)
		panel.free()
	root.size = narrow


func _is_tall(button: Button, tall: float) -> void:
	var said := "%s: %.1f px tall, for %.1f" % [_named(button), button.size.y, tall]
	_check(said, is_equal_approx(button.size.y, tall))


## Le catalogue de `kyste_ui.gd`, à sa largeur.
func _kyste_catalogue() -> Colony:
	var made := Colony.new(380.0)
	for entry: Array in KysteUi.CATALOGUE:
		var row := VesicleButton.new(entry[1], entry[0])
		row.add_detail(entry[2], entry[3])
		made.add_button(row)
	return made


func _detail(button: Button) -> Label:
	var lines: Array[Node] = button.find_children("*", "VBoxContainer", false, false)
	return lines[0].get_child(1) if not lines.is_empty() else null


## Les boutons à explication de `within`, après avoir mesuré chaque ligne contre son verre.
func _told_within(within: Control, count: int, what: String) -> Array[Button]:
	var found: Array[Button] = []
	for button: Button in within.find_children("*", "Button", true, false):
		if _detail(button) == null:
			continue
		found.append(button)
		var glass := button.get_global_rect()
		for label: Label in _detail(button).get_parent().get_children():
			var held := label.get_global_rect()
			var room := "%.0f px left" % (glass.end.x - held.end.x)
			_check(
				"%s: « %s » is within its glass, %s" % [what, label.text, room],
				glass.encloses(held) and glass.end.x - held.end.x >= 20.0
			)
			var tall := label.get_line_count() * label.get_line_height()
			_check("%s: « %s » is whole" % [what, label.text], label.size.y >= tall - 8.0)
	_check("%s: %d buttons with a detail" % [what, count], found.size() == count)
	return found


## Le second appui naît trop tôt et se relâche une fois le calme venu : il n'emporte rien non plus.
func _long_second_press() -> void:
	await _focus("", "Nouvelle lignée")
	await _tap(KEY_ENTER)
	await _wait(0.1)
	await _hold_early(_key_down)
	_check("held on the cards: still there", _cards() and not _paces())
	_pick().picked.connect(
		func(id: String, resume: bool, temper: int) -> void: _picked.append([id, resume, temper])
	)
	await _focus("darter", "Recommencer")
	await _tap(KEY_ENTER)
	await _hold_early(_key_down)
	_check("held on the page: still there", _pick()._page != null and _pick()._page.visible)
	var ways := {"key": _key_down, "pad": _pad_down, "mouse": _mouse_down}
	for way: String in ways:
		await _settle()
		for button: Button in _pick()._page.find_children("*", "Button", true, false):
			if _named(button) == LEAVE:
				button.grab_focus()
		await _wait(0.3)
		ways[way].call(true)
		await _wait(0.5)
		_check("%s: nothing before it is let go" % way, not _paces())
		ways[way].call(false)
		await process_frame
		await process_frame
		_check("%s: a calm press, even long, leads to the pace" % way, _paces())
		await _hold_early(ways[way])
		_check("%s: held too early, nothing is picked" % way, _picked.is_empty() and _paces())
		await _tap(KEY_ESCAPE)
	await _settle()
	await _tap(KEY_ESCAPE)
	for way: String in ways:
		await _settle()
		(
			(_pick().get_node("Back").find_children("*", "Button", true, false)[0] as Button)
			. grab_focus()
		)
		await _tap(KEY_ENTER)
		await _focus("", "Nouvelle lignée")
		ways[way].call(true)
		await _until(_nobody_leaves)
		await _wait(0.2)
		ways[way].call(false)
		await _wait(0.3)
		_check("%s: held on the way back: still the menu" % way, _screen() == &"home")
		_check("%s: and no lineage" % way, _pick() == null and _still_home())
		await _open_cards()
	await _escape_all()


func _hold_early(press: Callable) -> void:
	var pick := _pick()
	await _until(func() -> bool: return pick._calm >= 0.2)
	_check("it is early", pick._calm < LineagePick.CALM)
	press.call(true)
	await _until(func() -> bool: return pick._calm >= LineagePick.CALM + 0.15)
	press.call(false)
	await _wait(0.3)


func _key_down(down: bool) -> void:
	_send(KEY_ENTER, down)


func _pad_down(down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	Input.parse_input_event(event)


## Le clic gauche au milieu du bouton qui a le focus.
func _mouse_down(down: bool) -> void:
	var button := root.gui_get_focus_owner()
	var to_screen := root.get_final_transform() * button.get_global_transform_with_canvas()
	var spot: Vector2 = to_screen * (button.size * 0.5)
	root.notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	var move := InputEventMouseMotion.new()
	move.position = spot
	move.global_position = spot
	Input.parse_input_event(move)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = spot
	click.global_position = spot
	click.pressed = down
	Input.parse_input_event(click)


## Chaque pas se défait, et les fichiers n'ont pas bougé.
func _way_back() -> void:
	var before := _all()
	await _open("darter")
	await _tap(KEY_ENTER)
	await _settle()
	_check("back, by its button", _pick()._page == null and _cards())
	_check("the focus returns", root.gui_get_focus_owner().text == "Recommencer")
	await _tap(KEY_ENTER)
	await _settle()
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	_check("the pace after the page", _paces())
	await _tap(KEY_ESCAPE)
	await _settle()
	_check("back to the page", _pick()._page.is_visible_in_tree() and not _paces())
	_check("and its focus", root.gui_get_focus_owner().text == "Retour")
	await _pad(JOY_BUTTON_B)
	await _settle()
	_check("back to the cards, by the pad", _pick()._page == null and _cards())
	await _escape_all()
	_check("back in the menu", _screen() == &"home")
	_check("nothing picked", _picked.is_empty())
	_check("the files to the byte", _all() == before)


## D'une autre version du monde : le corps et le lieu, pas les jours.
func _old_lives() -> void:
	for version: int in [1, OpenWorld.SAVE_VERSION - 1]:
		await _write(_life({"version": version}), GLEANER)
		await _open("gleaner")
		_says(["Ton premier corps", "Ton dernier corps", "Ton lieu : La Saumure"])
		_check("version %d: no day made up" % version, not _reads("Tes jours"))
		await _place_can_be_taken("version %d" % version)
	# Plus récente que ce jeu : la page le dit, et ne propose pas de la laisser.
	_lay_raw(OpenDoor.beside(GLEANER), 1, _life({"version": 99}))
	await _open("gleaner")
	_says([load("res://game/life_cards.gd").NEWER])
	_check("newer: it cannot be left", not _reads(LEAVE) and not _reads("Tes jours"))
	_check("newer: the way back is held", root.gui_get_focus_owner().text == "Retour")
	_check("newer: alone, it is not tall", root.gui_get_focus_owner().size.y < 80.0)
	await _escape_all()
	# Avant le monde ouvert : une rive, puis une cellule.
	_forget(GLEANER)
	var shore := {"age": "shore", "seed": "5", "site": "red_pit", "day": 3, "body": _pack(_last)}
	SaveFile.new(GLEANER).write(shore)
	await _open("gleaner")
	_says(["Ton dernier corps", "Tes jours sur la rive : 3", "Ton lieu : La Fosse Rouge"])
	_check("only the body it has", _pick()._page._portraits.size() == 1)
	await _place_can_be_taken("shore")
	_forget(GLEANER)
	SaveFile.new(GLEANER).write(_cell())
	await _open("gleaner")
	_says(["Ta cellule", "Palier V", "Ton lieu : La Saumure"])
	_check("the cell fills its card", _cell_fills())
	_check("its lashes stay above its name", _lashes_are_clear())
	await _place_can_be_taken("cell")


## Abîmée, ou d'un jeu qui écrit autrement : la page réduite, et la place se reprend.
func _broken_lives() -> void:
	var cases := {
		"torn body": [{"body": "pas du base64 !"}, ["Ton premier corps", "Tes jours : 12"], 1],
		"cut body": [{"born": _pack(_first.slice(0, 9))}, ["Ton dernier corps"], 1],
		"no body":
		[{"born": "", "body": ""}, ["Ton corps ne peut plus être montré.", "Tes jours : 12"], 0],
		"other shapes":
		[
			{"born": {"v": 9}, "body": [1], "cell": 4, "trame": "x", "day": "douze", "site": 7},
			["Ton corps ne peut plus être montré.", AFTER],
			0
		],
		"unknown place": [{"site": "mars", "day": -4}, ["Ton premier corps", AFTER], 2],
	}
	for name: String in cases:
		await _write(_life(cases[name][0]), HOARDER)
		await _open("hoarder")
		_says(cases[name][1])
		var shown: int = _pick()._page._portraits.size()
		_check("%s: %d bodies shown" % [name, shown], shown == cases[name][2])
		if name in ["other shapes", "unknown place"]:
			_check("%s: nothing made up" % name, not _reads("Tes jours") and not _reads("Ton lieu"))
		await _place_can_be_taken(name)
	_forget(HOARDER)
	SaveFile.new(HOARDER).write(_cell({"recipe": _pack(_first), "tier": null}))
	await _open("hoarder")
	_says(["Ta cellule ne se lit plus."])
	await _place_can_be_taken("torn cell")
	# Vie coupée en deux : sa copie d'avant prend le relais.
	_forget(HOARDER)
	await _write(_life({"day": 11}), HOARDER)
	await _write(_life(), HOARDER, false)
	_halve(OpenDoor.beside(HOARDER))
	await _open("hoarder")
	_says(["Tes jours : 11", "Ton premier corps"])
	await _place_can_be_taken("torn file")
	# Tout est coupé : la place est libre, sans page.
	_forget(HOARDER)
	SaveFile.new(HOARDER).write(_cell())
	_halve(HOARDER)
	await _open_cards()
	await _focus("hoarder", "Choisir")
	await _tap(KEY_ENTER)
	await _settle()
	_check("all torn: the place is free", _paces())
	await _escape_all()
	_forget(HOARDER)


## Quitter la page pendant que les corps poussent ne retient pas le menu et ne laisse rien.
func _left_early() -> void:
	# Un corps jamais vu : sa peau n'est pas en mémoire.
	var young: PackedByteArray = CreatureBody.litter(_last, {"swim": 1000}, 9)[1]["recipe"]
	await _write(_life({"body": _pack(young)}), GLEANER)
	await _open("gleaner")
	var bodies: Array = _pick()._page._portraits.duplicate()
	_check("a new body is not there yet", bodies.size() == 2 and not bodies[1].is_ready())
	var since := Time.get_ticks_msec()
	await _escape_all()
	print("LINEAGE: left in %d ms" % (Time.get_ticks_msec() - since))
	_check("still growing when we leave", is_instance_valid(bodies[1]) and bodies[1]._left)
	var dressed := false
	while not bodies.all(_is_gone) and Time.get_ticks_msec() - since < PATIENCE * 1000.0:
		dressed = dressed or (is_instance_valid(bodies[1]) and bodies[1]._build._skin != null)
		await process_frame
	print("LINEAGE: gone after %d ms" % (Time.get_ticks_msec() - since))
	_check("nothing is dressed for nobody", not dressed)
	_check("then they leave", bodies.all(_is_gone))


## La lignée laissée : rien ne bouge avant la première écriture, puis l'ancienne est de côté.
func _left_alone() -> void:
	var before := _all()
	await _open("darter")
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	await _tap(KEY_ENTER)
	_check("picked: %s" % [_picked], _picked == [["darter", false, 1]])
	var game := current_scene
	await _until(func() -> bool: return game._stage != null and "world_seed" in game._stage)
	await _wait(1.0)
	_check("nothing moved before the birth", _all() == before)
	game._changing = false
	game._on_site_chosen(&"red_pit")
	await _until(func() -> bool: return game._stage != null and "cell_scene" in game._stage)
	await _wait(2.0)
	await _tap(KEY_ENTER)
	await _until(func() -> bool: return game._world != null)
	await _wait(2.0)
	_check("still nothing moved", _all() == before)
	_check("the new lineage is written", game._store())
	var now := _all()
	for end: String in ["", ".monde"]:
		var name := DARTER.get_file() + end
		_check("%s is aside, to the byte" % name, now.get(name + ".ancienne") == before[name])
	_check("the old life has left", not now.has(DARTER.get_file() + ".monde"))
	var fresh := SaveFile.new(DARTER).read()
	_check("the place is the new one's", fresh.get("site") == "red_pit" and fresh["age"] == "cell")
	for name: String in before:
		if not name.begins_with(DARTER.get_file()):
			_check("%s is untouched" % name, now.get(name) == before[name])


## Les images à regarder : deux corps, un seul, une cellule, une partie abîmée.
func _images() -> void:
	if DisplayServer.get_name() == "headless" or _out.is_empty():
		_check("images need a window and --out", false)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	# Avec sa barre de titre, une fenêtre de 1080 est rognée par la barre des tâches.
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	await _wait(0.5)
	var video := [
		VideoSettings.PRESETS[VideoSettings.preset_index()],
		VideoSettings.value("scale"),
		root.size.x,
		root.size.y
	]
	print("LINEAGE: video setting « %s », scale %.2f, %d x %d" % video)
	var lives := {
		"deux-corps": _life(),
		"petit-grand": _small_then_large(),
		"cellule": {},
		"abimee": _life({"born": "", "body": ""}),
	}
	for i in FAMILIES.size():
		lives["un-corps-" + FAMILIES[i]] = _of_family(i)
	for name: String in lives:
		if not _shots.is_empty() and not BACKDROPS.keys().any(_is_wanted.bind(name)):
			continue
		_forget(GLEANER)
		if lives[name].is_empty():
			SaveFile.new(GLEANER).write(_cell())
		else:
			_write(lives[name], GLEANER)
		await _open("gleaner")
		await _grown()
		var under := ColorRect.new()
		under.set_anchors_preset(Control.PRESET_FULL_RECT)
		_pick().add_child(under)
		_pick().move_child(under, 1)
		for backdrop: String in BACKDROPS:
			# Le fond ne change rien d'une famille à l'autre.
			if not _is_wanted(backdrop, name):
				continue
			if _shots.is_empty() and name.begins_with("un-corps") and backdrop != "eau":
				continue
			under.visible = BACKDROPS[backdrop] != null
			if under.visible:
				under.color = BACKDROPS[backdrop]
			await _wait(1.0)
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.save_png(_out.path_join("page-%s-%s.png" % [name, backdrop]))
			_read_contrast(image, "%s, %s" % [name, backdrop])
		await _escape_all()


func _is_wanted(backdrop: String, name: String) -> bool:
	return _shots.is_empty() or _shots.has("%s-%s" % [name, backdrop])


## Chaque ligne de la page : l'encre contre le verre, mesurés sur l'image.
func _read_contrast(image: Image, what: String) -> void:
	var texts := _pick()._page.find_children("*", "Label", true, false)
	texts.append_array(_pick()._page.find_children("*", "Button", true, false))
	for text: Control in texts:
		# Un bouton à deux lignes n'a pas de mots à lui : ses lignes sont lues plus haut.
		if text.text.is_empty():
			continue
		var place := root.get_final_transform() * text.get_global_transform_with_canvas()
		var room := Rect2i(place * Rect2(Vector2.ZERO, text.size))
		var found := contrast(image, room.intersection(Rect2i(Vector2i.ZERO, image.get_size())))
		_check("%s: contrast %.1f of « %s »" % [what, found, text.text], found >= LEAST_CONTRAST)


## L'encre est la teinte la plus éloignée du fond, qui est la plus courante ; 0,5 % des points pour
## ne pas lire un grain.
static func contrast(image: Image, room: Rect2i) -> float:
	var tones := PackedFloat32Array()
	for y in range(room.position.y, room.end.y):
		for x in range(room.position.x, room.end.x):
			tones.append(image.get_pixel(x, y).srgb_to_linear().get_luminance() + 0.05)
	if tones.is_empty():
		return 0.0
	tones.sort()
	var few := tones.size() / 200
	var ground := tones[tones.size() / 2]
	return maxf(ground / tones[few], tones[tones.size() - 1 - few] / ground)


func _place_can_be_taken(what: String) -> void:
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	_check("%s: the place can be taken" % what, _paces())
	await _escape_all()
