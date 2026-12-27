extends SceneTree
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
const SaveFile := preload("res://game/save_file.gd")
const OpenDoor := preload("res://game/open_door.gd")
const OpenWorld := preload("res://world/open_world.gd")
const Lineages := preload("res://editor/lineages.gd")
const LineagePick := preload("res://game/lineage_pick.gd")
const Rules := preload("res://editor/trame_rules.gd")
const TramePassage := preload("res://game/trame_passage.gd")
const Robe := preload("res://editor/trame_robe.gd")
const PATIENCE := 120.0
const DARTER := "user://partie-darter.sav"
const GLEANER := "user://partie-gleaner.sav"
const HOARDER := "user://partie-hoarder.sav"
const LEAVE := "Laisser vivre sans toi"
const AFTER := "Une autre lignée va naître.\nTu ne pourras plus reprendre celle-ci."
const BUSY := "Un autre programme tient cette partie. Ferme-le avant de continuer."
## Une peau se calcule en bien plus d'images que cela.
const TOO_FAST := 3
const LEAST_CONTRAST := 4.5
## Ce qu'on glisse sous la page ; vide : l'eau du menu.
const FAMILIES: Array[String] = ["eventail", "dalle", "echasses", "chapelet"]
const BACKDROPS := {"eau": null, "clair": Color(0.9, 0.92, 0.9), "noir": Color(0.01, 0.02, 0.02)}

var _bad := 0
var _count := 0
var _first := PackedByteArray()
var _last := PackedByteArray()
var _picked := []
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
	await process_frame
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


## Un corps qui ne se bâtit pas le dit dans sa carte, et l'autre se montre.
func _refused_skin() -> void:
	await _open_cards()
	await _focus("darter", "Recommencer")
	await _tap(KEY_ENTER)
	var page: Control = _pick()._page
	var bodies: Array = page._portraits.duplicate()
	bodies[0]._build.set_process(false)
	await _until(func() -> bool: return bodies[1].is_ready())
	await _wait(0.5)
	_check(
		"one body waits for the other", not page._framed and not _reads("Ton corps ne peut plus")
	)
	bodies[0]._age = bodies[0].PATIENCE + 1.0
	await _until(func() -> bool: return page._framed)
	await _wait(0.5)
	_says(["Ton corps ne peut plus être montré.", "Ton premier corps", "Ton dernier corps"])
	_check("the other is there", page._portraits == [bodies[1]] and page._pictures.size() == 1)
	_check("and seen", page._pictures[0].modulate.a == 1.0 and bodies[1]._far > 0.0)
	await _place_can_be_taken("refused skin")


## La partie est tenue par un autre programme : la page le dit, et le bouton dit ce qu'il coûte.
func _held_elsewhere() -> void:
	var lives := {"darter": {"age": "busy"}}
	var held := {"darter": "Occupée par un autre programme"}
	await _open_cards()
	var fake := LineagePick.new(current_scene._stage, held, lives)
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
	fake.free()
	current_scene._ui.open(&"home")
	await _wait(0.3)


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
	for version: int in [1, 99]:
		await _write(_life({"version": version}), GLEANER)
		await _open("gleaner")
		_says(["Ton premier corps", "Ton dernier corps", "Ton lieu : La Saumure"])
		_check("version %d: no day made up" % version, not _reads("Tes jours"))
		await _place_can_be_taken("version %d" % version)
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
	await _until(func() -> bool: return bodies.all(_is_gone))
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


# --- Les parties ---


func _pack(recipe: PackedByteArray) -> String:
	return SaveFile.pack(recipe)


func _cell(other := {}) -> Dictionary:
	var made := {"age": "cell", "seed": "5", "site": "brine", "tier": 4, "temper": 1}
	made["recipe"] = _pack(Lineages.recipe("darter"))
	return made.merged(other, true)


func _life(other := {}) -> Dictionary:
	var made := {"age": "world", "version": OpenWorld.SAVE_VERSION, "seed": "5", "site": "brine"}
	made.merge({"planet": OpenWorld.planet(), "cell": _pack(Lineages.recipe("darter"))})
	made.merge({"born": _pack(_first), "body": _pack(_last), "trame": {"robe": {"tint": 2}}})
	made.merge({"x_mm": 1, "y_mm": 2, "heading": 0.5, "life": "AAAA", "day": 12, "temper": 1})
	return made.merged(other, true)


func _lay_all() -> void:
	_clean()
	for slot: String in [DARTER, GLEANER, HOARDER]:
		_write(_life(), slot)


## La cellule, puis la vie à côté. `clear` : sans copie d'avant.
func _write(life: Dictionary, slot: String, clear := true) -> void:
	if clear:
		_forget(slot)
	SaveFile.new(slot).write(_cell())
	var good := OpenWorld.book(OpenDoor.beside(slot)).write(life)
	if not good:
		_check("the trial life is written", false)


func _forget(slot: String) -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with(slot.get_file()):
			DirAccess.remove_absolute("user://" + name)


func _clean() -> void:
	_forget("user://partie")


func _halve(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, bytes.size() / 2))
	file.close()


## Toutes les parties, à l'octet.
func _all() -> Dictionary:
	var found := {}
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("partie"):
			found[name] = FileAccess.get_file_as_bytes("user://" + name)
	return found


# --- L'écran et les mains ---


func _screen() -> StringName:
	var ui: Variant = current_scene.get("_ui") if current_scene != null else null
	return ui.screen if ui != null else &""


func _pick() -> LineagePick:
	for child in current_scene._ui.root().get_children():
		if child is LineagePick and not child.is_queued_for_deletion() and not child._leaving:
			return child
	return null


func _paces() -> bool:
	return _pick() != null and _pick()._paces != null


func _cards() -> bool:
	return _pick()._cards.all(func(card: Control) -> bool: return card.visible)


func _is_gone(what: Variant) -> bool:
	return not is_instance_valid(what)


func _open_cards() -> void:
	await _focus("", "Nouvelle lignée")
	await _tap(KEY_ENTER)
	await _wait(0.3)
	_picked.clear()
	if _pick() == null:
		_check("the lineages are open", false)
		return
	_pick().picked.connect(
		func(id: String, resume: bool, temper: int) -> void: _picked.append([id, resume, temper])
	)
	await _settle()


## Du menu à la page d'une lignée.
func _open(id: String) -> void:
	await _open_cards()
	await _focus(id, "Recommencer")
	await _tap(KEY_ENTER)
	_check("the page of %s" % id, _pick() != null and _pick()._page != null)
	await _settle()


## Le focus sur un bouton, sans les flèches : la page et ses pas, eux, se jouent aux touches.
func _focus(id: String, words: String) -> void:
	var where: Node = root
	if not id.is_empty():
		var number := Lineages.ALL.find_custom(func(e: Dictionary) -> bool: return e["id"] == id)
		where = _pick()._cards[number]
	for button: Button in where.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == words:
			button.grab_focus()
			await process_frame
			return
	_check("a button named %s" % words, false)


## Du titre à la première ligne, comme d'une ligne à l'autre, d'une ligne de base à la suivante.
func _even_lines(lines: Control) -> bool:
	var title: Label = lines.get_child(0)
	var small: Label = lines.get_child(1)
	var face := small.get_theme_font("font")
	var px := small.get_theme_font_size("font_size")
	var tall := title.get_theme_font("font").get_ascent(title.get_theme_font_size("font_size"))
	var first := small.position.y + face.get_ascent(px) - title.position.y - tall
	var next := face.get_height(px) + small.get_theme_constant("line_spacing")
	print("LINEAGE: button lines %.1f then %.1f px" % [first, next])
	return small.get_line_count() == 2 and absf(first - next) <= 1.0


## Le nom d'un bouton, qu'il ait une seconde ligne ou non.
func _named(button: Button) -> String:
	if not button.text.is_empty():
		return button.text
	return (button.find_children("*", "Label", true, false)[0] as Label).text


## Encore au menu, et rien ne s'y lance.
func _still_home() -> bool:
	return current_scene._world == null and not current_scene._changing


## Plus aucun écran de lignées ne finit de partir.
func _nobody_leaves() -> bool:
	return not current_scene._ui.root().get_children().any(
		func(c: Node) -> bool: return c is LineagePick
	)


## La cellule prend en haut la part de la carte que prend un corps.
func _cell_fills() -> bool:
	var page: Script = _pick()._page.get_script()
	var cell: Node = (
		_pick()._page.find_children("*", "MultiMeshInstance2D", true, false)[0].get_parent()
	)
	var ends := PackedFloat32Array()
	for point: Vector2 in cell._world.source().call("cell_outline", Lineages.recipe("darter"), 64):
		ends.append(point.x * cell.radius)
	ends.sort()
	var share: float = (ends[-1] - ends[0]) / (page.SLOT_HEIGHT - page.CAPTION_HEIGHT)
	print(
		"LINEAGE: the cell takes %d %% of its card, radius %.0f px" % [share * 100.0, cell.radius]
	)
	return share > 0.65 and share < 0.9


## Les cils les plus bas, le balancement compris, s'arrêtent avant le haut du mot.
func _lashes_are_clear() -> bool:
	var page: Script = _pick()._page.get_script()
	var cell: Node2D = (
		_pick()._page.find_children("*", "MultiMeshInstance2D", true, false)[0].get_parent()
	)
	var low := 0.0
	for part: Dictionary in cell._world.source().call("cell_organelles", Lineages.recipe("darter")):
		if part["kind"] == 0:
			# L'avant est en haut : vers le bas, c'est l'arrière. 0,97 : aucun cil ne va plus loin.
			var tip: Vector2 = part["pos"] + Vector2.from_angle(part["angle"]) * part["size"] * 0.97
			low = maxf(low, -tip.x)
	var middle: float = (page.SLOT_HEIGHT - page.CAPTION_HEIGHT) * 0.5
	var foot: float = middle + cell.position.y + low * cell.radius * 1.012 + 4.0
	print("LINEAGE: lashes down to %.0f px, the name from %.0f px" % [foot, middle * 2.0])
	return low > 0.0 and foot < middle * 2.0


func _reads(words: String) -> bool:
	for label: Label in _pick()._page.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.begins_with(words):
			return true
	return false


func _says(lines: Array) -> void:
	for words: String in lines:
		_check("it says: %s" % words, _reads(words))


func _tap(code: Key) -> void:
	for down: bool in [true, false]:
		_send(code, down)
		await process_frame
		await process_frame


## Un double appui : tout dans le même souffle.
func _twice(code: Key) -> void:
	for i in 2:
		await _tap(code)


func _send(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _pad(code: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
		await process_frame


## Échap jusqu'au menu.
func _escape_all() -> void:
	for i in 4:
		if _screen() == &"home":
			break
		await _tap(KEY_ESCAPE)
		await _wait(0.1)
	await _wait(0.3)
	await _until(_nobody_leaves)
	_check("the menu again", _screen() == &"home")


## Les boutons du nouvel écran répondent : le calme se compte en images, plus lentes sans carte.
func _settle() -> void:
	await _wait(0.1)
	await _until(func() -> bool: return _pick() == null or _pick()._calm >= LineagePick.CALM)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable) -> void:
	var since := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
			_check("in time", false)
			return
		await process_frame


func _check(what: String, good: bool) -> void:
	_count += 1
	if not good:
		_bad += 1
	if not good or OS.get_cmdline_user_args().has("--say"):
		print("LINEAGE: %s: %s" % [what, "yes" if good else "NO"])
