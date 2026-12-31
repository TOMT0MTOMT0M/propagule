extends Node
## Les corps qui entrent dans l'eau, en sortent et nagent dans le monde ouvert (spec 032,
## `docs/son/eau-touchee.md`) : l'écoute du signal `touched` de `landscape/water_stir.gd`, joueur et
## bêtes. Aucun rythme inventé ici, aucune recette neuve. `open_world_sound.gd` le crée si
## `water_heard`, et relaie `moved` et `clear`. Au-dessus de la force 1, une grande chute : un choc
## plus grave, la cavité qui se referme, la pluie qui retombe, aux instants de l'image, et presque
## plus de bulles.
##   setup(ambience)                  une fois : le nœud `world_ambience`
##   touched(kind, at, force, body)   relié au signal ; `step` n'est pas écouté
##   dive(entering, speed)            la tête du joueur passe la surface (m/s)
##   follow(delta, ear, own)          à chaque image, après l'eau : c'est ici que tout sonne

## Un son vient de partir. `id` : le numéro d'objet du corps ; `db` : au départ du lecteur ; `own` :
## c'est le joueur.
signal heard(kind: StringName, id: int, at: Vector3, db: float, own: bool)

const HerdSteps := preload("res://audio/voice/herd_steps.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const World := preload("res://audio/ambience/world_ambience.gd")

## Les sons d'ici et leur nombre de variantes, pris à la rive et à la sortie de l'eau.
const FAMILIES := {
	"wake_land": 3, "dive_in": 3, "dive_out": 3, "wake_eddy": 4, "mouth_drip": 4, "boue": 4
}

# --- Niveau (dB au départ du lecteur, corps de `KG` kg) ---
const KG := 20.0
## À force 0, puis à force 1.
const SLIP_DB := Vector2(-18.0, -10.5)
const SPLASH_DB := Vector2(-20.0, -12.5)
const LEAVE_DB := Vector2(-18.3, -11.7)
const STROKE_DB := Vector2(-17.5, -12.0)
## Le glissement d'un petit corps (`x`) devient un plongeon (`y`) : force × (masse / `KG`)^(1/6).
const PLUNGE := Vector2(0.2, 0.6)
## Au-delà de cette force, des gouttes retombent : tant de dB sous le plongeon, et tant de secondes
## après, à pleine force (une goutte lancée à 3,4 m/s retombe en 0,7 s).
const SPRAY_FROM := 0.5
const SPRAY_DB := -4.0
const SPRAY_S := 0.7
## dB par décade de masse, et hauteur du plus lourd au plus léger.
const HEFT_DB := 5.0
const PITCH := Vector2(0.65, 1.2)
const MOST_DB := -9.5
## Le plafond d'une entrée, plus bas pour laisser sa place à une grande chute, et rejoint en
## arrondi à partir de `x` : un corps plus lourd n'est jamais plus discret. Au-dessus de la force 1,
## il remonte à `MOST_DB` sur `LEAP_FADE`.
const LEAP_DB := Vector2(-14.0, -13.1)
const LEAP_FADE := 0.31
## Une brasse est plus basse que les remous dont elle est faite.
const STROKE_PITCH := 0.78

# --- Une grande chute : l'image ---
## La loi de `landscape/water_stir_burst.gd`, recopiée pour que chaque son tombe avec ce qu'on
## voit ; `water_touch_proof.gd` compare les deux. Force : v / `FULL_MS`, 1 au plus, plus les
## décades d'énergie au-delà de `OVER_J`, sur `OVER_SPAN`.
const FULL_MS := 5.0
const OVER_J := 1000.0
const OVER_SPAN := 1.5
## Nappe : part de v²/2g, au plus tant de fois la taille du corps. Colonne : tant de fois la nappe,
## plus tant selon ce que la force dépasse.
const CROWN := Vector2(0.68, 3.2)
const COLUMN := Vector2(0.35, 0.25)
const CROWN_J := Vector2(120.0, 900.0)
const CROWN_MS := Vector2(3.2, 5.0)
## Les gouttes les plus hautes volent tant de fois plus longtemps que la nappe, que la colonne.
const LAST_DROP := Vector2(1.12, 1.02)
## Rayon de la boule d'eau du même poids, en tailles du corps ; la cavité se referme après tant de
## √(rayon / g) : selon la taille du corps, presque pas la hauteur (Glasheen et McMahon 1996).
const BALL := 0.62
const SEAL := 2.2
const G := 9.81

# --- Une grande chute : le son, dosé par ce que la force dépasse 1, à l'entrée seulement ---
## Ce qui s'ajoute ou se retire le fait en fondu sur ce début : pas de marche à force 1.
const OVER_FADE := 0.15
## D'un bond un peu fort (`x`) à une vraie chute (`y`).
const GROWN := Vector2(0.25, 0.7)
## Le choc : à force 2, tant de fois plus grave.
const SLAM_PITCH := 0.7
## `dive_in` claque pendant `STRIKE_S` (à sa hauteur d'origine), un bruit large ; puis il
## glougloute, et chaque bulle est une note. Le claquement monte de `STRIKE_DB` ; les bulles tombent
## à `GURGLE_DB.x`, puis à `y` quand la pluie culmine, et s'arrêtent avec elle.
const STRIKE_DB := 2.0
const STRIKE_S := 0.075
const STRIKE_FADE_S := 0.06
const GURGLE_DB := Vector2(-9.0, -17.0)
const SILENT_DB := -60.0
## La cavité qui se referme : une succion, d'autant plus grave que la bulle est grosse (fréquence
## propre en 1 / rayon, et plus basse quand la chute est rapide : Liu et coll. 2026). Le son gonfle
## pendant `SEAL_LEAD_S` à sa hauteur d'origine : il part d'autant plus tôt. Il gonfle deux fois ;
## `SEAL_CUT_S` ne garde que la première.
const SEAL_DB := Vector2(-14.0, -6.0)
const SEAL_PITCH := Vector2(0.3, 0.7)
const SEAL_BALL_M := 0.153
const SEAL_DROP := 0.8
const SEAL_LEAD_S := 0.12
const SEAL_CUT_S := Vector2(0.16, 0.25)
## La nappe déchirée, puis les gouttes qui retombent en pluie : l'averse de la rive, ralentie, sous
## une enveloppe. La déchirure (`TORN_DB`, contre la pluie) élargit le choc d'un corps léger ; un
## lourd est déjà au plafond, elle n'y ferait que travailler le limiteur.
const RAIN := "downpour"
const RAIN_DB := Vector2(-4.5, -1.0)
const RAIN_PITCH := Vector2(0.75, 0.5)
const RAIN_FLOOR_DB := -40.0
const RAIN_DIP_DB := -16.0
const TORN_DB := Vector2(5.5, -14.0)
## Les gouttes s'arrêtent avec l'image ; l'eau brassée continue, une mousse qui pétille et
## s'éteint : la même averse, tant de dB sous la pluie, jusqu'à `x` secondes pour un corps de `KG`
## kg à la force 1, `y` fois plus à la force 2, et plus pour un gros corps, comme les bulles d'un
## bond.
const FOAM_DB := -17.0
const FOAM := Vector2(2.1, 1.2)
const FOAM_LEAST_S := 0.3

# --- Ne pas faire une machine ---
## Écarts tirés à chaque son : niveau (dB), hauteur ; puis ceux d'une brasse, et son retard (s).
const JITTER_DB := Vector2(-1.5, 1.0)
const JITTER_PITCH := 0.05
const STROKE_JITTER_DB := Vector2(-3.0, 1.0)
const STROKE_JITTER_PITCH := 0.1
const STROKE_LATE_S := 0.12
## Une brasse du joueur sous cette force se tait une fois sur tant, jamais deux de suite.
const FAINT := 0.3
const FAINT_ODDS := 0.4

# --- Une entrée, un son ---
## Le corps et la tête qui passent la surface à moins de tant de secondes ne font qu'un son.
const TWICE_S := 1.0
## Le plus bas de `dive` ici (dB) : à -19, il se perdait sous la boucle sourde de l'immersion.
const DIVE_DB := -9.0

# --- Nombre ---
## Voix du joueur : la plus vieille cède, un son du joueur n'est jamais sauté.
const OWN_SLOTS := 4
## Voix des bêtes, toutes ensemble ; au-delà, seul un son bien plus fort prend une place.
const SLOTS := 5
const PARTS := 4
## Secondes entre deux brasses de bêtes, toutes confondues : un troupeau à la nage se devine.
const STROKE_EVERY := Vector2(0.15, 0.45)
## Vitesse (dB/s) à laquelle un son parti s'éteint de lui-même, pour savoir lequel céder.
const DECAY_DB_S := 20.0
## Une voix finie reste placée tant de secondes : le mélangeur rend sa dernière tranche après coup.
const TAIL_S := 0.5
const BUS := "WorldHerdWater%d"

var _ambience: Node
var _rng := RandomNumberGenerator.new()
var _time := 0.0
## Événements de l'image : {kind, at, force, mass, id, seen}.
var _queue: Array[Dictionary] = []
var _own: Array[Dictionary] = []
var _herd: Array[Dictionary] = []
## Toutes les voix, celles du joueur d'abord.
var _slots: Array[Dictionary] = []
## Secondes où il reste une voix à suivre d'une image à l'autre ; 0 : rien ne sonne ni n'attend.
var _awake := 0.0
## Dernière variante de chaque famille : celles du joueur, puis celles des bêtes.
var _last: Array[Dictionary] = [{}, {}]
var _hushed := false
var _next_stroke := 0.0
## Le dernier passage de la surface par le joueur : {entering, head, at}.
var _pass := {}


func setup(ambience: Node) -> void:
	_ambience = ambience
	_rng.seed = hash("water touch")
	# Le monde ouvert ne prépare l'averse que si la météo est branchée.
	_ambience._bank.prepare([RAIN] as Array[String])
	# Le bus des pas des troupeaux : même limiteur, même recul devant un cri. `herd_steps.gd` le
	# termine ; créé ici d'abord, car un bus ne se déverse que dans un bus né avant lui.
	Mix.bus(HerdSteps.ALL)
	AudioServer.set_bus_send(AudioServer.get_bus_index(HerdSteps.ALL), World.AIR)
	for i in OWN_SLOTS:
		_own.append(_new_slot(World.MOVES))
	for i in SLOTS:
		var bus := StringName(BUS % i)
		var filter := Mix.bus(bus)
		var index := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_send(index, HerdSteps.ALL)
		if AudioServer.get_bus_effect_count(index) < 2:
			AudioServer.add_bus_effect(index, AudioEffectPanner.new())
		var slot := _new_slot(bus)
		slot["filter"] = filter
		slot["pan"] = AudioServer.get_bus_effect(index, 1)
		_herd.append(slot)
	_slots = _own + _herd


## Une voix : ses lecteurs, un par couche d'un même événement, et le dernier pour la pluie d'une
## grande chute. `late` : ceux qui attendent leur heure, [heure, lecteur]. `shaped` : ceux dont le
## niveau suit une courbe, {player, at, curve, db}.
func _new_slot(bus: StringName) -> Dictionary:
	var players: Array[AudioStreamPlayer] = []
	for i in PARTS + 1:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		add_child(player)
		players.append(player)
	var slot := {"players": players, "late": [], "shaped": [], "leaving": false}
	return slot.merged({"at": Vector3.ZERO, "reach": 1.0, "db": -80.0, "since": -INF})


# --- Ce qu'on lui dit ---


func touched(kind: StringName, at: Vector3, force: float, body: Node3D) -> void:
	if kind == &"step" or not at.is_finite():
		return
	(
		_queue
		. append(
			{
				"kind": kind,
				"at": at,
				"force": clampf(force, 0.0, 2.0 if kind == &"enter" else 1.0),
				"mass": maxf(body.motor.mass, 0.05),
				"id": body.get_instance_id(),
				"seen": body.is_visible_in_tree(),
			}
		)
	)


## La tête du joueur passe la surface. Muet si son corps vient de le faire entendre.
func dive(entering: bool, speed: float) -> void:
	if not _passes(entering, true):
		_ambience.dive(entering, speed, DIVE_DB)


## Vrai si l'autre moitié de ce passage, la tête ou le corps, vient de sonner.
func _passes(entering: bool, head: bool) -> bool:
	var twin: bool = (
		not _pass.is_empty()
		and _pass["entering"] == entering
		and _pass["head"] != head
		and _time - _pass["at"] < TWICE_S
	)
	_pass = {"entering": entering, "head": head, "at": _time}
	return twin


func follow(delta: float, ear: Transform3D, own: Node3D) -> void:
	_time += delta
	if _awake > 0.0:
		_follow_slots(delta, ear)
	if _queue.is_empty():
		return
	var others: Array[Dictionary] = []
	for event in _queue:
		if event["id"] == own.get_instance_id():
			_sound_own(event)
		elif event["seen"]:
			event["db"] = _far_db(event, ear)
			others.append(event)
	_queue.clear()
	others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["db"] > b["db"])
	for event in others:
		_sound_other(event, ear)


func _follow_slots(delta: float, ear: Transform3D) -> void:
	for slot in _herd:
		_place(slot, ear)
	# En pause, un lecteur ne se dit plus actif : il le redeviendra.
	var busy := not can_process()
	for slot in _slots:
		if not slot["late"].is_empty():
			for part: Array in slot["late"]:
				if part[0] <= _time:
					part[1].play()
			slot["late"] = slot["late"].filter(func(part: Array) -> bool: return part[0] > _time)
		if not slot["shaped"].is_empty():
			slot["shaped"] = slot["shaped"].filter(_shape)
		busy = busy or _busy(slot)
	_awake = TAIL_S if busy else _awake - delta


func moved(by: Vector3) -> void:
	for slot in _herd:
		slot["at"] -= by
	for event in _queue:
		event["at"] -= by


## Voyage : ce qui sonne s'éteint en fondu, ce qui attendait ne viendra pas.
func clear() -> void:
	_queue.clear()
	_pass = {}
	for slot in _slots:
		slot["late"] = []
		slot["shaped"] = []
		slot["leaving"] = true


## Hors de `follow`, que personne n'appelle pendant un voyage.
func _process(delta: float) -> void:
	if _awake <= 0.0:
		return
	for slot in _slots:
		if not slot["leaving"]:
			continue
		for player: AudioStreamPlayer in slot["players"]:
			if player.playing:
				player.volume_db -= HerdSteps.RAMP_DB_S * delta
				if player.volume_db < -70.0:
					player.stop()


# --- La loi ---


## Les couches d'un événement : [famille, niveau (dB), hauteur, retard (s)], la plus forte d'abord.
## Une grande chute y ajoute une courbe à certaines : [secondes après le choc, dB].
static func parts_of(kind: StringName, blow: float, mass_kg: float) -> Array[Array]:
	var force := minf(blow, 1.0)
	var ratio := maxf(mass_kg, 0.05) / KG
	var heft := HEFT_DB * log(ratio) / log(10.0)
	var pitch := clampf(pow(ratio, -0.15), PITCH.x, PITCH.y)
	var parts: Array[Array] = []
	match kind:
		&"enter":
			var plunge := smoothstep(PLUNGE.x, PLUNGE.y, force * pow(ratio, 1.0 / 6.0))
			if plunge > 0.0:
				var db := lerpf(SPLASH_DB.x, SPLASH_DB.y, force) + linear_to_db(sqrt(plunge))
				parts.append(["dive_in", db, pitch * lerpf(1.1, 0.9, force), 0.0])
				if force > SPRAY_FROM:
					parts.append(["mouth_drip", db + SPRAY_DB, pitch, SPRAY_S * force])
			if plunge < 1.0:
				var db := lerpf(SLIP_DB.x, SLIP_DB.y, force) + linear_to_db(sqrt(1.0 - plunge))
				parts.append(["wake_land", db, pitch, 0.0])
		&"leave":
			parts.append(["dive_out", lerpf(LEAVE_DB.x, LEAVE_DB.y, force), pitch, 0.0])
		&"stroke":
			var db := lerpf(STROKE_DB.x, STROKE_DB.y, force)
			parts.append(["wake_eddy", db, pitch * STROKE_PITCH, 0.0])
	var top := -INF
	for part in parts:
		top = maxf(top, part[1] + heft)
	var most := minf(top, MOST_DB)
	if kind == &"enter":
		most = lerpf(_leap_db(top), most, smoothstep(0.0, LEAP_FADE, blow - 1.0))
	for part in parts:
		part[1] += heft
		if most < top:
			part[1] += most - top
	if kind == &"enter" and blow > 1.0:
		parts = _big_fall(parts, blow, mass_kg)
	parts.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return parts


static func _leap_db(db: float) -> float:
	var room := LEAP_DB.y - LEAP_DB.x
	return db if db <= LEAP_DB.x else LEAP_DB.y - room * exp((LEAP_DB.x - db) / room)


## 0 pour un bond, 1 pour une vraie chute.
static func _grown(blow: float) -> float:
	return smoothstep(GROWN.x, GROWN.y, blow - 1.0)


## Les couches d'un bond, changées en celles d'une chute de cette force : le claquement plus
## grave et plus fort, les bulles qui s'effacent, plus de gouttes isolées (de pures
## notes), et la cavité.
static func _big_fall(parts: Array[Array], blow: float, mass_kg: float) -> Array[Array]:
	var over := minf(blow - 1.0, 1.0)
	var fall := fall_of(blow, mass_kg)
	var part_in := smoothstep(0.0, OVER_FADE, over)
	var found: Array[Array] = []
	for part in parts:
		if part[0] == "dive_in":
			var strike := STRIKE_DB * _grown(blow)
			part[1] += strike
			part[2] *= lerpf(1.0, SLAM_PITCH, over)
			var till: float = STRIKE_S / part[2]
			var full := maxf(fall["full"], till + 0.1)
			part.append(
				[
					[0.0, 0.0],
					[till, 0.0],
					[till + STRIKE_FADE_S, part_in * (GURGLE_DB.x - strike)],
					[full, part_in * (GURGLE_DB.y - strike)],
					[maxf(fall["end"], full + 0.05), part_in * SILENT_DB]
				]
			)
		elif part[0] == "mouth_drip":
			if part_in >= 1.0:
				continue
			part[1] += linear_to_db(sqrt(1.0 - part_in))
		found.append(part)
	var deep := clampf(SEAL_PITCH.y * SEAL_BALL_M / fall["ball"], SEAL_PITCH.x, SEAL_PITCH.y)
	deep = maxf(deep * lerpf(1.0, SEAL_DROP, over), SEAL_PITCH.x)
	var db := lerpf(SEAL_DB.x, SEAL_DB.y, over) + _fade_in(over)
	var late := maxf(fall["seal"] - SEAL_LEAD_S / deep, 0.0)
	var cut := [
		[0.0, 0.0], [late + SEAL_CUT_S.x / deep, 0.0], [late + SEAL_CUT_S.y / deep, SILENT_DB]
	]
	found.append(["boue", db, deep, late, cut])
	return found


static func _fade_in(over: float) -> float:
	return linear_to_db(maxf(sqrt(smoothstep(0.0, OVER_FADE, over)), 0.001))


## Ce que l'image montre d'une grande chute, retrouvé de sa force et de la masse du corps : `over`,
## ce que la force doit à l'énergie ; `ball` (m) ; `seal`, la cavité se referme (s) ; `crown` et
## `column`, durées de vol de la nappe et de la colonne (s) ; `landed`, tout est retombé (s) ;
## `full` et `end`, la pluie culmine puis se tait (s).
static func fall_of(force: float, mass_kg: float) -> Dictionary:
	# La vitesse d'entrée : la seule qui donne cette force à cette masse.
	var low := 0.0
	var high := 60.0
	for i in 24:
		var middle := 0.5 * (low + high)
		if minf(middle / FULL_MS, 1.0) + _over(0.5 * mass_kg * middle * middle) < force:
			low = middle
		else:
			high = middle
	var joules := 0.5 * mass_kg * high * high
	var over := _over(joules)
	var size := pow(mass_kg / 1000.0, 1.0 / 3.0)
	var drop := high * high / (2.0 * G)
	var tall := minf(CROWN.x * drop, CROWN.y * size)
	var jet := tall * (COLUMN.x + COLUMN.y * over) if over > 0.0 else 0.0
	var whole := smoothstep(CROWN_J.x, CROWN_J.y, joules) * smoothstep(CROWN_MS.x, CROWN_MS.y, high)
	var tempo := sqrt(BALL * size / G)
	var crown := 2.0 * sqrt(2.0 * tall * lerpf(0.6, 1.0, whole) / G)
	var column := 2.0 * sqrt(2.0 * jet / G)
	var seal := SEAL * tempo
	var landed := maxf(LAST_DROP.x * crown + tempo, seal + tempo + LAST_DROP.y * column)
	var found := {"over": over, "ball": BALL * size, "seal": seal, "landed": landed}
	found.merge({"crown": crown, "column": column, "full": 0.9 * crown})
	found["end"] = maxf(landed, maxf(seal + column, found["full"] + 0.1)) + 0.1
	return found


static func _over(joules: float) -> float:
	return clampf(log(maxf(joules, 1.0) / OVER_J) / log(10.0) / OVER_SPAN, 0.0, 1.0)


## La pluie d'une chute : son niveau et sa hauteur, et sa courbe, [secondes après le choc, dB].
## D'abord la nappe qui se déchire ; puis, à `from`, ses premières gouttes retombent : la pluie
## culmine avec les plus hautes, tient avec celles de la colonne et s'éclaircit jusqu'à la dernière,
## à `end` ; la mousse, elle, s'éteint après.
static func rain_of(force: float, mass_kg: float) -> Dictionary:
	var fall := fall_of(force, mass_kg)
	var over := clampf(force - 1.0, 0.0, 1.0)
	var crown: float = fall["crown"]
	var full: float = fall["full"]
	var held := maxf(fall["seal"] + 0.7 * fall["column"], full + 0.05)
	var late := maxf(fall["seal"] + fall["column"], held + 0.05)
	var torn := lerpf(TORN_DB.x, TORN_DB.y, over)
	var end := maxf(fall["end"], late + 0.05)
	var foam := FOAM.x * pow(mass_kg / KG, 0.15) * lerpf(1.0, FOAM.y, over)
	return {
		"db": lerpf(RAIN_DB.x, RAIN_DB.y, over) + _fade_in(over),
		"pitch": lerpf(RAIN_PITCH.x, RAIN_PITCH.y, over),
		"curve":
		[
			[0.0, torn - 6.0],
			[0.03, torn],
			[0.12, torn - 3.0],
			[0.55 * crown, RAIN_DIP_DB],
			[full, 0.0],
			[held, -3.0],
			[late, -13.0],
			[end, FOAM_DB],
			[maxf(foam, end + FOAM_LEAST_S), RAIN_FLOOR_DB]
		],
		"from": 0.55 * crown,
		"end": end,
	}


## Le niveau d'une bête à cette distance : la loi du joueur, puis le recul et la portée des pas.
static func _far_db(event: Dictionary, ear: Transform3D) -> float:
	var parts := parts_of(event["kind"], event["force"], event["mass"])
	if parts.is_empty():
		return -INF
	return parts[0][1] + _fall(event, ear)


static func _fall(event: Dictionary, ear: Transform3D) -> float:
	var away := ear.origin.distance_to(event["at"])
	var reach := HerdSteps.reach_of(event["mass"]).y
	return HerdSteps.BASE_DB + HerdSteps.fall_db(away, reach, HerdSteps.SCUFF_FALL_DB)


# --- Sonner ---


func _sound_own(event: Dictionary) -> void:
	var kind: StringName = event["kind"]
	if kind == &"stroke":
		_hushed = not _hushed and event["force"] < FAINT and _rng.randf() < FAINT_ODDS
		if _hushed:
			return
	elif _passes(kind == &"enter", false):
		return
	var found := _own[0]
	for slot in _own:
		if not _busy(slot):
			found = slot
			break
		if slot["since"] < found["since"]:
			found = slot
	_strike(found, event, 0.0, true)


func _sound_other(event: Dictionary, ear: Transform3D) -> void:
	var db: float = event["db"]
	var stroke: bool = event["kind"] == &"stroke"
	if db < HerdSteps.HUSH_DB or stroke and _time < _next_stroke:
		return
	var found := {}
	var lowest := db - HerdSteps.STEAL_DB
	for slot in _herd:
		if not _busy(slot):
			found = slot
			break
		var left: float = slot["db"] - DECAY_DB_S * (_time - slot["since"])
		if left < lowest:
			lowest = left
			found = slot
	if found.is_empty():
		return
	if stroke:
		_next_stroke = _time + _rng.randf_range(STROKE_EVERY.x, STROKE_EVERY.y)
	found["at"] = event["at"]
	found["reach"] = HerdSteps.reach_of(event["mass"]).y
	_place(found, ear)
	_strike(found, event, _fall(event, ear), false)


static func _busy(slot: Dictionary) -> bool:
	if not (slot["late"].is_empty() and slot["shaped"].is_empty()):
		return true
	for player: AudioStreamPlayer in slot["players"]:
		if player.playing:
			return true
	return false


## Muet tant que la banque n'a pas les sons.
func _strike(slot: Dictionary, event: Dictionary, fall: float, own: bool) -> void:
	var stroke: bool = event["kind"] == &"stroke"
	var spread := STROKE_JITTER_DB if stroke else JITTER_DB
	var bend := STROKE_JITTER_PITCH if stroke else JITTER_PITCH
	var shift := _rng.randf_range(spread.x, spread.y)
	var wait := _rng.randf_range(0.0, STROKE_LATE_S) if stroke else 0.0
	var tune := _rng.randf_range(1.0 - bend, 1.0 + bend)
	var parts := parts_of(event["kind"], event["force"], event["mass"])
	_awake = TAIL_S
	slot["late"] = []
	slot["shaped"] = []
	slot["players"][PARTS].stop()
	slot["leaving"] = false
	slot["since"] = _time
	slot["db"] = -80.0
	for i in PARTS:
		var player: AudioStreamPlayer = slot["players"][i]
		player.stop()
		if i >= parts.size():
			continue
		var part: Array = parts[i]
		player.stream = _ambience._bank.fetch(_variant(part[0], own))
		if player.stream == null:
			continue
		player.volume_db = part[1] + fall + shift
		player.pitch_scale = part[2] * tune
		slot["db"] = maxf(slot["db"], player.volume_db)
		if part.size() > 4:
			var curve: Array = part[4]
			slot["shaped"].append(
				{"player": player, "at": _time, "curve": curve, "db": player.volume_db}
			)
		if part[3] + wait > 0.0:
			slot["late"].append([_time + part[3] + wait, player])
		else:
			player.play()
	if slot["db"] > -80.0:
		if event["force"] > 1.0:
			_start_rain(slot, event, fall + shift, tune)
		heard.emit(event["kind"], event["id"], event["at"], slot["db"], own)


func _start_rain(slot: Dictionary, event: Dictionary, db: float, tune: float) -> void:
	var player: AudioStreamPlayer = slot["players"][PARTS]
	player.stream = _ambience._bank.fetch(RAIN)
	if player.stream == null:
		return
	var rain := rain_of(event["force"], event["mass"])
	player.pitch_scale = rain["pitch"] * tune
	var layer := {"player": player, "at": _time, "curve": rain["curve"], "db": rain["db"] + db}
	slot["shaped"].append(layer)
	_shape(layer)
	# Jamais deux fois le même morceau de l'averse.
	player.play(_rng.randf() * player.stream.get_length())


## Une image d'une couche qui suit sa courbe ; faux quand la courbe est finie. Une couche presque
## intacte (force à peine au-dessus de 1) garde alors son niveau et finit seule.
func _shape(layer: Dictionary) -> bool:
	var player: AudioStreamPlayer = layer["player"]
	var curve: Array = layer["curve"]
	var now: float = _time - layer["at"]
	if now >= curve[-1][0]:
		if curve[-1][1] <= RAIN_FLOOR_DB:
			player.stop()
		return false
	var next := 1
	while now >= curve[next][0]:
		next += 1
	var way := inverse_lerp(curve[next - 1][0], curve[next][0], now)
	player.volume_db = layer["db"] + lerpf(curve[next - 1][1], curve[next][1], way)
	return true


## Jamais celle d'avant.
func _variant(family: String, own: bool) -> String:
	var last := _last[0 if own else 1]
	var count: int = FAMILIES[family]
	last[family] = (int(last.get(family, -1)) + 1 + _rng.randi() % (count - 1)) % count
	return "%s_%d" % [family, last[family]]


## Plus sourd au loin, du côté de l'événement, comme un pas (`herd_steps.gd`).
func _place(slot: Dictionary, ear: Transform3D) -> void:
	var to: Vector3 = slot["at"] - ear.origin
	var away := to.length()
	var far := clampf(away / float(slot["reach"]), 0.0, 1.0)
	var top: float = World.MOVE_TOP_HZ
	slot["filter"].cutoff_hz = top * pow(HerdSteps.FAR_HZ / top, far)
	var side := to.dot(ear.basis.x.normalized()) / maxf(away, 0.01)
	var wide := lerpf(HerdSteps.PAN.x, HerdSteps.PAN.y, far)
	slot["pan"].pan = side * wide * smoothstep(1.0, 8.0, away)
