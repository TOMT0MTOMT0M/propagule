extends RefCounted
## Les sens du joueur, mis à l'écran : la chasseuse qui s'annonce (phrase, marque au bord, cri,
## coup d'œil de la caméra) et la distance d'où gîte et pousses sont pointés, selon les yeux du
## corps. La règle dit tout (`ShoreSim`) : ici on affiche.

const SEEN := 1
const HEARD := 2
## Distance de pointage d'un corps ordinaire, en mètres, avant `spotting`.
const SPOT_REACH := 30.0
## Dès le crépuscule, la distance du gîte est dite d'où qu'on soit ; avant, seulement d'aussi
## loin que les yeux portent (le repère, lui, reste : on ne perd jamais le chemin du gîte).
const DEN_KNOWN := 1.0
const HUNGRY := 0.4
## Portée supposée d'un chasseur quand la règle n'en donne pas, en mètres.
const FAR := 40.0
## Rang de la phrase : sous l'avertissement (3), qui ne se coupe pas.
const RANK := 2
## Un même chasseur perdu puis retrouvé n'est pas redit avant ce délai, en secondes.
const RETOLD := 25.0
## Une phrase par genre (0 Coureuse, 1 Affût, 2 Aplomb) : vue, puis entendue.
const SIGHTED: Array[String] = [
	"Tu aperçois une chasseuse %s.",
	"Tu aperçois quelque chose de tapi %s.",
	"Tu aperçois une ombre qui plane %s.",
]
const NOISES: Array[String] = [
	"Tu entends des pas %s.",
	"Tu entends un remous %s.",
	"Tu entends des ailes %s.",
]

var _stage: Node
## Durée d'une phrase à l'écran, en secondes.
var _hold: float
## Heure de la dernière phrase par genre de chasseur.
var _told := {}


func _init(stage: Node, hold: float) -> void:
	_stage = stage
	_hold = hold


## Une image : signalements neufs, marques au bord, repère du gîte ou d'une pousse.
func show() -> void:
	var sim: RefCounted = _stage._sim
	var marks: Array[Dictionary] = []
	# Vidé même la partie finie : rien d'ancien ne doit ressortir ensuite.
	var fresh: Array = sim.drain_sightings()
	if not _stage._finished:
		for sighting: Dictionary in fresh:
			_announce(sighting)
		for sighting: Dictionary in sim.sightings():
			var how := int(sighting["how"])
			if how != SEEN and how != HEARD:
				continue
			var far: float = sim.sight(int(sighting["by"]))
			var near := 1.0 - clampf(float(sighting["gap"]) / (far if far > 0.0 else FAR), 0.0, 1.0)
			marks.append({"angle": _angle(sighting["toward"]), "near": near, "heard": how == HEARD})
	_stage._hud.perceive(marks)
	_point()


func _announce(sighting: Dictionary) -> void:
	var how := int(sighting["how"])
	var by := int(sighting["by"])
	if (how != SEEN and how != HEARD) or by < 0 or by >= SIGHTED.size():
		return
	var angle := _angle(sighting["toward"])
	if how == SEEN:
		_stage._camera.glance(angle)
	var busy: bool = _stage._line_age < _hold and _stage._line_rank > RANK
	var recent: bool = _stage._time - float(_told.get(by, -RETOLD)) < RETOLD
	if not _stage.talks or busy or recent:
		return
	_told[by] = _stage._time
	_stage._cry_of(by, "call")
	var line: String = SIGHTED[by] if how == SEEN else NOISES[by]
	var words := line % _side(angle)
	_stage._line_rank = RANK
	_stage._line_age = 0.0
	_stage.spoke.emit(words, false)
	if _stage.options.has("autoplay"):
		print("SHORE: %5.1f s  %s" % [_stage._time, words])


## Côté par rapport à la caméra : 0 devant, positif à droite.
func _angle(toward: Vector2) -> float:
	var yaw: float = _stage._camera.seen_yaw()
	return Vector2(-sin(yaw), -cos(yaw)).angle_to(toward)


func _side(angle: float) -> String:
	if absf(angle) <= PI * 0.25:
		return "devant toi"
	if absf(angle) >= PI * 0.75:
		return "derrière toi"
	return "à ta droite" if angle > 0.0 else "à ta gauche"


## Le gîte le soir, sinon une pousse quand le ventre se creuse : seulement d'aussi loin que les
## yeux portent. Le décor, lui, reste entier.
func _point() -> void:
	var hud: Control = _stage._hud
	var now: Dictionary = _stage.now
	if _stage._finished or now["sheltered"]:
		hud.point(Vector2.INF, "")
		return
	var share: float = _stage._sim.spotting()
	var reach := SPOT_REACH * (share if share > 0.0 else 1.0)
	var at: Vector2 = _stage.player.motor.position
	var camera: Camera3D = _stage.land.walker.camera
	var den: Node3D = _stage.den
	var gap := at.distance_to(_stage.den.place)
	var hour: float = now["hour"]
	if hour > 0.7 and gap > 3.0:
		var roof := den.position + Vector3.UP * 2.6
		var known := gap <= reach or hour >= DEN_KNOWN
		hud.point(_stage._on_screen(camera, roof), "Gîte  %d m" % roundi(gap) if known else "Gîte")
		return
	if now["hunger"] < HUNGRY:
		var plant: Vector2 = _stage.nearest_plant(at)
		var far := at.distance_to(plant)
		if far > 2.0 and far <= reach:
			var ground: float = _stage.land.ground.height(plant.x, plant.y)
			var spot := Vector3(plant.x, ground + 0.4, plant.y)
			hud.point(_stage._on_screen(camera, spot), "Pousse  %d m" % roundi(far))
			return
	hud.point(Vector2.INF, "")
