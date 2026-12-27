extends SceneTree
## Preuve des nuages qui avancent (spec 036, étape 2), sans fenêtre et sans carte graphique : le calendrier,
## le glissement et la lumière. L'image et la couture des textures se jugent en jeu.
##
##   godot --headless --path godot --script res://weather/open_clouds_proof.gd
##
## Règles 2 (même graine, même heure, même ciel), 3 (la dérive), 6 (travail par image) et 9 (recentrage, voyage,
## mort, gîte, couture est-ouest). Et les rayons coupés en parts : bornes du tampon et des boucles, lues dans le texte
## du shader, ordre des reprises et cases écrites, lus dans le carnet de `open_clouds_bake.gd`. Enfin les gardes : sans
## option rien n'est créé, la rive et le monde ouvert ont chacun leur voûte fixe, fenêtre réduite rien ne part. Rend `OPEN-CLOUDS: PASS`.

const Clouds := preload("res://weather/open_clouds.gd")
const Plan := preload("res://weather/open_clouds_plan.gd")
const Light := preload("res://world/open_light.gd")
const CloudGlsl := preload("res://weather/open_clouds_glsl.gd")
const GpuBake := preload("res://landscape/gpu_bake.gd")
const Shore := preload("res://shore/landscape_stage.gd")
const OpenLand := preload("res://world/open_land.gd")
const SKY := preload("res://landscape/shaders/sky.gdshader")
const MEADOW := Vector2(39178.0, 24452.0)
const TICK := 100.0 / 3.0
## Mètres qu'un nuage peut sauter de trop en une image : 0,9 m à 1 350 m, quatre centièmes de degré.
const SKIP := 1.2
## Part de l'image qui change de voûte en une image de 1/60 s, au plus (fondu de trois secondes).
const SWAP := 0.006
## Groupes par image, à 60 images par seconde : la charge sur laquelle les durées d'envoi ont été mesurées.
const USUAL := 77


class Stand:
	extends Node3D
	## Un paysage de doublure, pour la vraie lumière du monde ouvert.
	var _environment := Environment.new()


class Walk:
	extends RefCounted
	## Une vie jouée image par image : ce qu'elle a fait de pire.
	var clouds: Clouds
	var plan: Plan
	var clock := 100_000.0
	var at := MEADOW
	var turns := 0
	var images := 0
	var fewest := 1_000_000
	var most := 0
	var swap := 0.0
	var skip := 0.0
	var late := 0.0
	var shared := 0
	var astray := 0
	var hours: Array[int] = []
	## Fenêtre réduite, puis moteur qui ne compte plus d'image dessinée. Les envois faits, et le plus par image comptée.
	var hidden := false
	var stuck := false
	var sends := 0
	var crowd := 0
	var _drawn := 0
	var _since := 0
	var _before := {}
	var _made := 0

	func _init(seed_of_world: int, sun: Light, from := 100_000.0, where := MEADOW) -> void:
		clouds = Clouds.new(seed_of_world, sun)
		plan = clouds.plan
		clock = from
		at = where
		plan.begin(_told(), Clouds._mm(at))

	func _told() -> int:
		return int(floorf(clock / TICK) * TICK)

	## `speed` en m/s, `pace` : allure de l'horloge ; `leap` et `shift` : déplacement (m), saut d'heure (ms).
	func step(delta: float, speed := Vector2.ZERO, pace := 1.0, leap := Vector2.ZERO, shift := 0.0) -> void:
		at += speed * delta + leap
		clock += pace * delta * 1000.0 + shift
		var back := plan.back
		if not stuck:
			_drawn += 1
			_since = 0
		if not plan.opens(not hidden, _drawn):
			return
		var run := plan.advance(_told(), Clouds._mm(at), speed, delta)
		sends += 1
		_since += 1
		crowd = maxi(crowd, _since)
		most = maxi(most, run.y)
		if run.y > 0:
			_made += 1
			shared += int(plan.next.slot == plan.front.slot or plan.next.slot == plan.back.slot)
		if plan.front == back:
			turns += 1
			fewest = mini(fewest, _made)
			_made = 0
			hours.append(plan.front.at_ms)
			late = maxf(late, plan.shown - plan.front.at_ms)
		var now := {
			plan.front: [1.0 - plan.mix(), plan.slide(plan.front)],
			plan.back: [plan.mix(), plan.slide(plan.back)],
		}
		# Un nuage bouge à l'écran de la marche de l'œil et du vent, pas plus.
		var allowed := (speed.length() + 7.505 * pace) * delta
		for dome: Plan.Dome in now:
			var share: float = now[dome][0]
			var slid: Vector2 = now[dome][1]
			var old: Array = _before.get(dome, [0.0, slid])
			if not _before.is_empty():
				swap = maxf(swap, absf(share - float(old[0])) / maxf(delta * 60.0, 1.0))
			if maxf(share, old[0]) > 0.02:
				skip = maxf(skip, slid.distance_to(old[1]) * 1000.0 - allowed)
			var here := Plan.near(plan._eye - clouds.drift(int(plan.shown)))
			var there := Plan.near(dome.eye - dome.drift)
			var gap := Vector2(Plan.near(here - there)) / 1_000_000.0
			astray += int(gap.length() < Plan.SLIDE and gap.distance_to(slid) > 0.00001)
		for dome: Plan.Dome in _before:
			if not now.has(dome):
				swap = maxf(swap, float(_before[dome][0]) / maxf(delta * 60.0, 1.0))
		_before = now
		images += 1


var _bad := 0


func _initialize() -> void:
	var land := Stand.new()
	var light := Light.new(land)
	light.runs = true
	_nothing()
	_fixed()
	_kept()
	_given_up(light)
	_calendar(light)
	_drift(light)
	_same_sky(light)
	_work(light)
	_no_leap(light)
	_lamp(light)
	_still(light)
	_hidden(light)
	_bounds()
	_loading()
	_ledger("60 images/s", 1.0 / 60.0, 2400, 0)
	_ledger("30 images/s", 1.0 / 30.0, 1200, 0)
	_ledger("60 images/s, un voyage toutes les 13 s", 1.0 / 60.0, 2400, 780)
	_ledger("4 images/s, un voyage toutes les 82 s", 0.25, 700, 330)
	land.free()
	print("OPEN-CLOUDS: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	quit(0 if _bad == 0 else 1)


## Sans option, le monde ouvert ne crée rien : ni appareil, ni texture, ni envoi. En premier : rien n'est encore créé ici.
func _nothing() -> void:
	var asked := [Clouds.wanted(""), Clouds.wanted("still"), Clouds.wanted("off"), Clouds.wanted("move")]
	_check("sans option, les nuages %s ; `still` les fige, `move` les met en marche" % ["avancent" if asked[0] else "sont fixes"],
			asked == [Clouds.MOVES, false, false, true])
	var world := FileAccess.get_file_as_string("res://world/open_world.gd")
	var guarded := RegEx.create_from_string("\\tif OpenClouds\\.wanted\\(options\\.get\\(\"clouds\", \"\"\\)\\):\\r?\\n\\t\\t_clouds = OpenClouds\\.new\\(")
	_check("le monde ouvert ne les crée que derrière cette question",
			guarded.search_all(world).size() == 1 and world.count("OpenClouds.new(") == 1)
	_check("la question ne crée rien (%d calculs créés)" % Clouds.Bake.made, Clouds.Bake.made == 0)


## Deux voûtes fixes, deux textes, deux fichiers : aucune ne peut prendre la place de l'autre, ni l'effacer.
func _fixed() -> void:
	var shore: Node = Shore.new()
	var open: Node = OpenLand.new()
	var asked := [shore._soft_clouds(), open._soft_clouds()]
	shore.free()
	open._nothing.free() # sa doublure, hors de l'arbre tant qu'il n'est pas monté
	open.free()
	_check("la rive prend sa voûte, le monde ouvert la voûte adoucie", asked == [false, true])
	var texts := [GpuBake.cloud_source(false), GpuBake.cloud_source(true)]
	var soft := [0, 0]
	for i in 2:
		for mark: String in ["float shade_at(", "SUNNY = 1.59;", "float worn = ", "float rim = 1.0 - against"]:
			soft[i] += int(texts[i].contains(mark))
	_check("les quatre retouches : %d sur la rive, %d dans le monde ouvert" % soft, soft == [0, 4])
	var moving := CloudGlsl.source(true)
	_check("la voûte fixe adoucie et les voûtes en marche : un même texte, à `MOVING` près",
			moving != texts[1] and moving.replace("#define MOVING\n", "") == texts[1])
	var files := [GpuBake.cloud_file(1536, Vector3.UP, false), GpuBake.cloud_file(1536, Vector3.UP, true)]
	var ends := [GpuBake.cloud_ending(false), GpuBake.cloud_ending(true)]
	var apart: bool = files[0].get_file().left(20) != files[1].get_file().left(20)
	for i in 2:
		apart = apart and files[i].ends_with(ends[i]) and not files[i].ends_with(ends[1 - i])
	_check("deux clés sur le disque, chacune n'efface que les siennes (%s, %s)" % [files[0].get_file(), files[1].get_file()], apart)


## Une voûte coupée pendant l'écriture n'est pas relue ; une entière, si, et le fichier provisoire ne reste pas.
func _kept() -> void:
	var path := "user://landscape_proof_clouds_kept.bin"
	var whole := PackedByteArray()
	whole.resize(4096)
	whole.fill(7)
	var cut := FileAccess.open(path, FileAccess.WRITE)
	cut.store_buffer(whole.slice(0, 1000))
	cut.close()
	var refused: bool = GpuBake.read_whole(path, 4096).is_empty()
	GpuBake.write_whole(path, whole)
	var read: bool = GpuBake.read_whole(path, 4096) == whole and not FileAccess.file_exists(path + ".part")
	DirAccess.remove_absolute(path)
	_check("une voûte gardée incomplète est refaite, une entière est relue", refused and read)


## Un envoi trop long : la voûte fixe revient partout, puis les textures en marche sont rendues.
func _given_up(sun: Light) -> void:
	var clouds := Clouds.new(1, sun)
	var fixed := PlaceholderTexture2D.new()
	var sky := ShaderMaterial.new()
	var water := ShaderMaterial.new()
	for matter: ShaderMaterial in [sky, water]:
		matter.shader = SKY
	sky.set_shader_parameter(&"dome", fixed)
	clouds.bind(sky)
	clouds.bind(water)
	clouds.plan.begin(1000, Vector2i.ZERO)
	clouds._shown = null
	clouds._tell()
	var moved: bool = sky.get_shader_parameter(&"dome_moves") == 1.0 and sky.get_shader_parameter(&"dome_next") != fixed
	var bake: WeakRef = weakref(clouds._bake)
	clouds._give_up()
	var back := 0
	for matter: ShaderMaterial in [sky, water]:
		back += int(matter.get_shader_parameter(&"dome_moves") == 0.0)
		for key: StringName in [&"dome", &"dome_reach_map", &"dome_next", &"dome_next_reach_map"]:
			back += int(matter.get_shader_parameter(key) == fixed)
	clouds._let_go(false)
	for i in Clouds.LINGER - 1:
		clouds._let_go(true)
	var waits: bool = bake.get_ref() != null
	clouds._let_go(true)
	var gone: bool = bake.get_ref() == null
	clouds.follow(2000, MEADOW, Vector2.ZERO, 0.016)
	_check("abandon : la voûte fixe revient (%d réglages sur 10), les textures sont rendues %d images après" % [back, Clouds.LINGER],
			moved and back == 10 and waits and gone)


func _calendar(_sun: Light) -> void:
	var wrong := 0
	for i in 3000:
		var at := i * 4_001
		var told := Clouds.day_hour(at)
		wrong += int(absi(Clouds.clock_ms(told[0], told[1]) - at) > 1)
	_check("le jour et l'heure disent le temps écoulé, et l'inverse (%d faux)" % wrong, wrong == 0)
	_check("la nuit finit où le jour commence", Clouds.clock_ms(1, 3.0) == Clouds.clock_ms(2, 0.0))


func _drift(sun: Light) -> void:
	var clouds := Clouds.new(1, sun)
	var worst := 0.0
	for at: int in [0, 1, 7_777, 600_000, 9_924_923, 60_000_000_000]:
		var told := Vector2(clouds.drift(at))
		var x := fposmod(at * 6.5, Plan.LOOP)
		var y := fposmod(at * -3.75, Plan.LOOP)
		worst = maxf(worst, Vector2(told.x - x, told.y - y).length())
	_check("règle 3 : la dérive est vitesse fois durée, à %.0f mm près" % worst, worst < 12.0)
	var second := Plan.near(clouds.drift(51_000) - clouds.drift(50_000))
	var pace := Vector2(second).length() / 1000.0
	_check("règle 4 : %.2f m/s vers l'est-nord-est" % pace, absf(pace - 7.5) < 0.02 and second.x > 0 and second.y < 0)


## Une vie longue et une vie qui s'ouvre à la même heure voient le même morceau du champ.
func _same_sky(sun: Light) -> void:
	var long := Walk.new(7, sun)
	var same := 0
	var hours := 0
	var tries := 0
	for i in 60 * 60:
		long.step(1.0 / 60.0, Vector2(9.0, -4.0) if i % 900 < 500 else Vector2(-11.0, 2.0))
		if i % 600 != 299:
			continue
		tries += 1
		var fresh := Walk.new(7, sun, long.clock, long.at)
		same += int(Vector2(Plan.near(_field(long) - _field(fresh))).length() < 400.0)
		hours += int(long.plan.front.at_ms == fresh.plan.front.at_ms and long.plan.back.at_ms == fresh.plan.back.at_ms)
	_check("règle 2 : %d ciels sur %d au même endroit du champ" % [same, tries], same == tries)
	_check("règle 2 : %d sur %d aux mêmes heures de voûte" % [hours, tries], hours == tries)
	var one: Dictionary = long.clouds._job(long.plan.front)
	var other: Dictionary = Clouds.new(7, sun)._job(long.plan.front)
	var third: Dictionary = Clouds.new(8, sun)._job(long.plan.front)
	_check("règle 2 : même graine, même calcul ; autre graine, autre champ", one == other and one.place != third.place)
	var whole := 0
	for at in long.hours:
		whole += int(at % Plan.STEP_MS == 0)
	_check("une voûte toutes les dix secondes du monde (%d)" % whole, whole == long.hours.size() and whole >= 5)


## Le morceau du champ au-dessus de l'œil (mm), d'après la voûte montrée et son glissement. L'heure
## montrée est lissée entre deux pas de l'horloge : à 34 ms près, le vent fait 25 cm.
func _field(walk: Walk) -> Vector2i:
	var dome := walk.plan.front
	var slid := Vector2i((walk.plan.slide(dome) * 1_000_000.0).round())
	return Plan.fold(dome.eye - dome.drift + slid)


func _work(sun: Light) -> void:
	for rate: float in [144.0, 60.0, 30.0, 12.0, 4.0]:
		var walk := Walk.new(1, sun)
		for i in int(rate * 80.0):
			walk.step(1.0 / rate)
		var good := walk.most <= Plan.MOST and walk.turns >= 1 and walk.fewest >= 60 and walk.shared == 0
		var told := [rate, walk.most, walk.fewest, walk.late / 1000.0]
		_check("règle 6 : %.0f images/s, %d groupes au plus, %d images par voûte, retard %.1f s" % told, good)
		if rate >= 30.0:
			_check("règle 6 : à l'heure à %.0f images/s" % rate, walk.late < 100.0)
		if rate == 60.0:
			_check("règle 6 : à 60 images/s, %d groupes, comme à l'essai" % walk.most, walk.most <= USUAL)
	var hitch := Walk.new(1, sun)
	for i in 4000:
		hitch.step(0.7 if i % 97 == 0 else 1.0 / 60.0)
	_check("règle 6 : après un à-coup, %d groupes au plus" % hitch.most, hitch.most <= Plan.MOST)


func _no_leap(sun: Light) -> void:
	_lived("course et demi-tours", Walk.new(1, sun), func(walk: Walk, time: float) -> void:
		walk.step(1.0 / 60.0, Vector2(14.0, 0.0) if int(time / 7.0) % 2 == 0 else Vector2(-14.0, 3.0)))
	_lived("couture est-ouest", Walk.new(1, sun, 100_000.0, Vector2(64_300.0, 40.0)), func(walk: Walk, _time: float) -> void:
		walk.step(1.0 / 60.0, Vector2(12.0, -3.0)))
	_lived("gîte, horloge huit fois plus vite", Walk.new(1, sun, 380_000.0), func(walk: Walk, time: float) -> void:
		walk.step(1.0 / 60.0, Vector2.ZERO, 8.0 if time > 15.0 and time < 55.0 else 1.0))
	_lived("pause", Walk.new(1, sun), func(walk: Walk, time: float) -> void:
		walk.step(1.0 / 60.0, Vector2.ZERO, 0.0 if time > 15.0 and time < 35.0 else 1.0))
	_lived("voyage de 30 km", Walk.new(1, sun), func(walk: Walk, time: float) -> void:
		var gone := absf(time - 23.0) < 0.008
		walk.step(1.0 / 60.0, Vector2.ZERO, 1.0, Vector2(30_000.0, -9_000.0) if gone else Vector2.ZERO))
	_lived("mort, 300 m et une heure plus tôt", Walk.new(1, sun, 500_000.0), func(walk: Walk, time: float) -> void:
		var gone := absf(time - 23.0) < 0.008
		walk.step(1.0 / 60.0, Vector2.ZERO, 1.0, Vector2(300.0, 0.0) if gone else Vector2.ZERO, -200_000.0 if gone else 0.0))
	var moved := Clouds._mm(Vector2(512.0 + 3.0 * 1536.0, 20.0)) == Clouds._mm(Vector2(512.0 + 3.0 * 1536.0 + 64_512.0, 20.0))
	_check("règle 9 : un tour du monde plus loin, la même place", moved)


## Fenêtre réduite, ou moteur qui ne compte plus d'image : rien ne s'entasse, rien n'est rattrapé, le ciel reprend.
func _hidden(sun: Light) -> void:
	for case: Array in [["fenêtre réduite", 20.0], ["fenêtre réduite", 0.4], ["aucune image comptée", 20.0]]:
		var gone: float = case[1]
		var walk := Walk.new(1, sun)
		var during := 0
		for i in 60 * 75:
			var time := i / 60.0
			var off := time >= 23.0 and time < 23.0 + gone
			walk.hidden = off and case[0] == "fenêtre réduite"
			walk.stuck = off and not walk.hidden
			var before := walk.sends
			walk.step(1.0 / 60.0, Vector2(5.0, 0.0) if time < 20.0 else Vector2.ZERO)
			during += walk.sends - before if off else 0
		var good := during == 0 and walk.crowd == 1 and walk.most <= USUAL and walk.shared == 0 and walk.swap < SWAP
		# Moins d'une seconde : le ciel rattrape l'heure, le vent n'a fait que 3 m. Au-delà, il reprend où il en était.
		good = good and walk.turns > 2 and walk.skip < SKIP + (gone * 7.505 if gone < 1.0 else 0.0)
		_check("%s %.1f s : %d envois pendant, %d par image au plus, %d groupes au plus, saut %.2f m, %d voûtes" % [
				case[0], gone, during, walk.crowd, walk.most, walk.skip, walk.turns], good)


func _lived(what: String, walk: Walk, act: Callable) -> void:
	for i in 60 * 75:
		act.call(walk, i / 60.0)
	var good := walk.swap < SWAP and walk.skip < SKIP and walk.shared == 0 and walk.astray == 0 and walk.turns > 2
	good = good and walk.most <= Plan.MOST
	_check("règle 9 : %s, saut %.2f m, fondu %.4f par image, %d voûtes" % [what, walk.skip, walk.swap, walk.turns], good)


func _lamp(sun: Light) -> void:
	var clouds := Clouds.new(1, sun)
	var low := INF
	var pale := INF
	var apart := 0.0
	for i in 600:
		var ways := clouds.light(i * 1000)
		low = minf(low, ways[0].y)
		pale = minf(pale, ways[1].y)
		apart = maxf(apart, absf(ways[0].length() - 1.0))
	var floors := low >= sin(deg_to_rad(Clouds.LOWEST)) - 0.001 and pale >= sin(deg_to_rad(Clouds.TONE_LOW)) - 0.001
	_check("la lumière qui sculpte ne passe pas sous 3°, sa couleur sous 14°", floors and apart < 0.001)
	sun.runs = false
	var fixed := clouds.light(195_000)
	sun.runs = true
	_check("heure figée : le soleil de la voûte fixe", absf(rad_to_deg(asin(fixed[0].y)) - 14.0) < 0.01 and fixed[0] == fixed[1])
	var noon := clouds.light(195_000)[0]
	_check("à midi, le soleil est à %.0f°" % rad_to_deg(asin(noon.y)), noon.y > sin(deg_to_rad(24.0)))
	var morning := clouds.light(4_000)[0]
	var evening := clouds.light(380_000)[0]
	var turned := rad_to_deg(Vector2(morning.x, morning.z).angle_to(Vector2(evening.x, evening.z)))
	_check("du matin au soir, il tourne de %.0f°" % absf(turned), absf(turned) > 120.0)


## Sans affichage, aucune voûte : le ciel garde la sienne et rien ne casse.
func _still(sun: Light) -> void:
	var clouds := Clouds.new(1, sun)
	var matter := ShaderMaterial.new()
	matter.shader = SKY
	clouds.bind(matter)
	clouds.follow(1000, MEADOW, Vector2.ZERO, 0.016)
	_check("sans calcul, rien n'est écrit sur le ciel", matter.get_shader_parameter(&"dome_moves") == null)


## Le tampon des rayons arrêtés et les boucles du calcul, d'après le texte même du shader.
func _bounds() -> void:
	var text := CloudGlsl.source(true)
	var ring := _told(text, "RING = (\\d+)u;")
	var seek := _told(text, "SEEK = (\\d+);")
	var cuts := _told(text, "CUTS = (\\d+);")
	_check("un tampon : %d groupes de 64 points, 32 octets" % ring, ring > 0 and ring * 64 * 32 == Clouds.Bake.HELD_SIZE)
	var most := maxi(Plan.MOST, Clouds.Bake.LOAD_RUN) * (Plan.PARTS - 1)
	_check("les groupes gardés à la fois (%d) y tiennent, et la voûte en fait le tour juste" % most,
			most <= ring and Plan.GROUPS % maxi(ring, 1) == 0)
	_check("la dernière part d'un rayon ne garde rien", not _last_writes(text))
	var free := RegEx.create_from_string("\\b(held|kept)\\[(?!\\]|slot\\]|slot \\+ 1u\\])").search_all(text).size()
	var held := text.contains("slot = min((group % RING * 64u + gl_LocalInvocationIndex) * 2u, max(room, 2u) - 2u);")
	held = held and text.contains("room = uint(min(held.length(), kept.length()));") and text.count("slot = ") == 1
	_check("tout indice du tampon est borné par sa taille (%d libres)" % free, free == 0 and held)
	# Chaque boucle a un nombre de tours écrit : un nombre, SEEK, `cuts` (borné par CUTS), ou un compte reçu en clair.
	var loops := text.count("for (")
	var good := RegEx.create_from_string("for \\(int (\\w+) = (0|-1); \\1 (<|<=) (\\d+|SEEK|cuts|n|steps)(;| &&)[^;)]*;? ?\\1\\+\\+\\)")
	var bound := good.search_all(text).size()
	var tame := text.contains("cuts = clamp(int(ceil(len / CUT)), 1, CUTS);") and not text.contains("while")
	_check("%d boucles sur %d ont une fin écrite, %d points au plus par part" % [bound, loops, seek * cuts],
			loops > 0 and bound == loops and tame and seek * cuts == 440)


## Vrai si la dernière part d'un rayon écrit dans le tampon : hors de `keep`, ou sans que `keep` l'en empêche.
func _last_writes(text: String) -> bool:
	var kept := RegEx.create_from_string("\\bkept\\[[^\\]]*\\] = ")
	var keep := RegEx.create_from_string("void keep\\([^)]*\\) \\{\\s*if \\(\\(p\\.leg & ENDS\\) != 0\\) return;([^}]*)\\}").search(text)
	return keep == null or kept.search_all(keep.get_string(1)).size() != kept.search_all(text).size()


func _told(text: String, pattern: String) -> int:
	var found := RegEx.create_from_string(pattern).search(text)
	return int(found.get_string(1)) if found != null else 0


class Cells:
	extends RefCounted
	## Ce que chaque envoi lit et écrit, d'après le vrai carnet, sans la carte. Les morceaux d'un envoi vont de front.
	var ring := 1
	## Ce que fait le texte du shader : la dernière part écrit-elle aussi dans le tampon ?
	var last_writes := false
	var wrong := 0
	## Cases du tampon, puis points de l'image, écrits deux fois dans un même envoi.
	var crossed := 0
	var twice := 0
	var most := 0
	var finished := {}
	var _before := {}

	func send(line: Array[Array]) -> void:
		var after := {}
		var written := {}
		var drawn := {}
		for bit: Array in line:
			var dome: Variant = bit[0].dome
			var part: int = bit[3]
			var last := part == Plan.PARTS - 1
			for group in range(int(bit[1]), int(bit[1]) + int(bit[2])):
				var cell: int = group % ring
				if part > 0:
					var had: Array = _before.get(cell, [])
					wrong += int(had.is_empty() or had[0] != dome or had[1] != group or had[2] != part - 1)
				if not last or last_writes:
					crossed += int(written.has(cell))
					written[cell] = true
				if not last:
					after[cell] = [dome, group, part]
				var point: int = int(bit[0].slot) * Plan.GROUPS + group
				twice += int(drawn.has(point))
				drawn[point] = true
			if last:
				finished[dome] = int(finished.get(dome, 0)) + int(bit[2])
		most = maxi(most, drawn.size())
		_before = after

	func clean() -> bool:
		return wrong == 0 and crossed == 0 and twice == 0


func _cells() -> Cells:
	var cells := Cells.new()
	cells.ring = maxi(_told(CloudGlsl.source(true), "RING = (\\d+)u;"), 1)
	cells.last_writes = _last_writes(CloudGlsl.source(true))
	return cells


## Le chargement, par le même carnet : trois morceaux de 96 groupes, plus que le tampon n'en garde.
func _loading() -> void:
	var bake := Clouds.Bake.new()
	var cells := _cells()
	for slot in 2:
		var job := {"dome": slot, "slot": slot}
		for from in range(0, Plan.GROUPS + (Plan.PARTS - 1) * bake.LOAD_RUN, bake.LOAD_RUN):
			cells.send(bake.book(job, from, bake.LOAD_RUN if from < Plan.GROUPS else 0))
	var whole: bool = cells.finished.get(0, 0) == Plan.GROUPS and cells.finished.get(1, 0) == Plan.GROUPS
	_check("au chargement, %d groupes par envoi : %d cases écrites deux fois, %d reprises fausses" % [
			cells.most, cells.crossed + cells.twice, cells.wrong], whole and cells.clean())


## Le vrai calendrier et le vrai carnet, sans la carte : chaque reprise lit ce que l'envoi juste avant a écrit pour
## elle, deux morceaux n'écrivent jamais la même case, dernière part comprise, et une voûte n'est montrée que finie.
## `leap` : images entre deux voyages.
func _ledger(what: String, delta: float, images: int, leap: int) -> void:
	var bake := Clouds.Bake.new()
	var plan := Plan.new(func(_at: int) -> Vector2i: return Vector2i.ZERO)
	var eye := Vector2i(1_000_000, 1_000_000)
	plan.begin(0, eye)
	var cells := _cells()
	cells.finished = {plan.front: Plan.GROUPS, plan.back: Plan.GROUPS}
	var early := 0
	var shown := 0
	var clock := 0.0
	for image in images:
		clock += delta * 1000.0
		if leap > 0 and image % leap == leap - 1:
			eye += Vector2i(5_000_000, 0)
		var back := plan.back
		var run := plan.advance(int(clock), Plan.fold(eye), Vector2.ZERO, delta)
		var send: Array[Array] = bake.book({"dome": plan.next, "slot": plan.next.slot}, run.x, run.y)
		if send.is_empty():
			continue
		cells.send(send)
		if plan.back != back:
			shown += 1
			early += int(cells.finished.get(plan.back, 0) != Plan.GROUPS)
	_check("rayons repris, %s, %d groupes par envoi : %d cases écrites deux fois, %d reprises fausses, %d voûtes montrées, %d avant leur fin" % [
			what, cells.most, cells.crossed + cells.twice, cells.wrong, shown, early], cells.clean() and early == 0 and shown > 0)


func _check(what: String, good: bool) -> void:
	_bad += int(not good)
	print("OPEN-CLOUDS: %s %s" % ["ok  " if good else "RATÉ", what])
