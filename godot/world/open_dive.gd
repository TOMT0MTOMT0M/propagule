extends Node
## La vue de plongée du monde ouvert : quitter le dos du corps, passer la surface comme derrière une vitre bombée,
## et rester aux yeux de la créature tant qu'elle est sous l'eau. Page : `docs/systemes/sous-l-eau.md`.
##
## Une entrée : A, l'œil passe au-dessus du dos jusqu'aux yeux ; B, la ligne d'eau monte à l'écran ; C, l'œil
## rejoint la tête. Une sortie : D, la ligne descend ; E, l'eau coule sur l'œil ; F, l'œil recule. Ce ne sont pas des
## scènes jouées : trois avancées de 0 à 1 (`_near`, `_cross`, `_sit`), que l'on remonte ou redescend de là où l'on
## est. La main garde le regard et la direction d'un bout à l'autre.
##
## La vue est celle d'un œil nu, pas d'une caméra : flou dès que l'eau le touche, il s'y fait ; ressorti, l'eau coule
## sur la cornée, la netteté revient, l'iris se ferme, le bord sèche le dernier.
##
## Ce nœud ne garde aucune place du monde d'une image à l'autre, hors le niveau de l'eau : le recentrage ne le
## connaît pas.

const Creature := preload("res://locomotion/creature.gd")
const Controls := preload("res://shore/controls.gd")
const UnderWater := preload("res://landscape/under_water.gd")
const DiveVeil := preload("res://landscape/dive_veil.gd")
const GLASS := preload("res://world/shaders/dive_glass.gdshader")

## Champ aux yeux (degrés) ; derrière le corps, c'est celui de la caméra.
const EYE_FOV := 50.0
## Durées (s) : A, B, C ; puis D, D d'un bond, E, F.
const APPROACH := 0.45
const CROSS := 0.70
const SETTLE := 0.45
const LEAVE := 0.50
const LEAP := 0.25
const HOLD := 0.30
const RETREAT := 0.70
## En sortant, l'œil lâche la tête pour la surface en ce temps-là (s).
const UNSETTLE := 0.15
## Tombé de haut ou déjà profond : A et B passent tant de fois plus vite.
const HASTE := 2.2
const FALL := 4.0
const SUNK := 1.5
## La vue de derrière déjà sous l'eau : elle rejoint les yeux en ce temps-là (s), le corps caché dès le départ.
const JOIN := 0.12
## Flou de l'œil nu, rayon en part de la hauteur d'écran : l'eau sur la cornée, puis l'air à travers l'eau qui reste.
## Bien moins que le vrai, qui ne laisserait rien voir ; et le temps que la netteté met à revenir (s). À l'air, un
## pixel de flou en 1080p au bout de 0,55 s, quand l'œil recule ; d'un bond il recule plus tôt, et le flou décroît.
const HAZE_WET := 0.008
const HAZE_DRY := 0.010
const FOCUS_WET := 0.40
const FOCUS_DRY := 0.35
## La couche d'eau : ce qu'elle dévie au plus (part de la hauteur d'écran : douze pixels en 1080p, bord compris), ce
## qu'il en reste au bord de l'œil, le temps qu'elle s'amincisse, puis que le bord sèche (s).
const FILM := 0.008
const FILM_EDGE := 0.003
const FILM_THIN := 0.45
const DRY_FROM := 0.4
const DRY := 1.4
## L'éblouissement : sa force de jour, l'attente avant que l'iris bouge, puis le temps qu'il se ferme (s).
const GLARE := 0.28
const IRIS_WAIT := 0.20
const IRIS := 0.35
## Ce qui reste avec « Réduire les secousses » : du flou, de l'eau qui dévie, de l'éblouissement.
const CALM := Vector3(0.5, 0.35, 0.3)
## Rayon de la vitre (m), et au moins tant de plans proches.
const GLASS_LEAST := 0.20
const GLASS_MOST := 0.60
const GLASS_NEARS := 3.0
## Houle au calme, clapot de l'entrée, puis de la sortie (m) ; le clapot s'éteint de deux tiers en ce temps-là (s).
const SWELL := 0.004
const CHOP_IN := 0.022
const CHOP_OUT := 0.008
const CHOP_FADE := 0.13
## Au-delà de la ligne qui sort de l'écran, l'œil va encore tant plus loin, en part du rayon : plus que houle et
## clapot réunis, sinon la ligne apparaîtrait d'un coup.
const MARGIN := 0.18
## Hors du passage, l'œil ne s'approche pas plus que cela de la surface (m), comme derrière le corps.
const CLEAR := 0.13
## Vitesse à laquelle l'œil suit la tête (par seconde), puis avec « Réduire les secousses ».
const HEAD_RATE := 9.0
const HEAD_CALM := 3.0
## Part de l'approche passée laquelle le corps se cache ; à moins de tant de rayons de tête aussi.
const HIDE_FROM := 0.72
const HIDE_NEAR := 1.5
## Nouveaux nœuds du corps caché, cherchés à ce pas (s).
const SEEK_EVERY := 0.5
## Points de l'écran où l'on juge la ligne.
const ACROSS := 13
const DOWN := 9

## L'œil est aux yeux : le regard s'ouvre vers le haut, et plus rien ne le ramène derrière le corps.
var at_eyes := false
## Le corps n'est pas dessiné (son ombre, si).
var hidden := false
## Part mouillée de l'écran, de 0 à 1 ; pour le son.
var wet := 0.0

var _world: Node3D
var _land: Node3D
var _under: UnderWater
var _veil: DiveVeil
var _layer := CanvasLayer.new()
var _glass := ShaderMaterial.new()
var _warmup: ShaderWarmup

var _near := 0.0
var _cross := 0.0
var _sit := 0.0
var _zoom := 0.0
## Le corps était sous l'eau à l'image d'avant ; il en a bondi ; il y est entré vite.
var _inside := false
var _leapt := false
var _haste := 1.0
## L'œil a été mouillé : en sortant, l'eau coulera dessus. Le flou de cette entrée est parti.
var _soaked := false
var _plunged := false
## Secondes depuis que l'œil est passé dans l'eau, puis dans l'air ; négatif : rien.
var _plunge := -1.0
var _air := -1.0
## Chemin coulé par la couche d'eau (hauteurs d'écran), et part de nuit de la dernière image.
var _fall := 0.0
var _night := 0.0
var _chop := 1.0
var _phase := 0.0
## Niveau de l'eau où l'on plonge (m), et la tête par rapport au corps, lissée.
var _level := 0.0
var _head := Vector3.ZERO
var _headed := false
## Champ de la vue de derrière, à rendre.
var _fov_behind := 58.0
## Hauteur de l'œil sur l'eau, rayon de la vitre, houle, clapot (m).
var _shape := Vector4.ZERO
var _blur_cut := false
## Identité d'un nœud du corps caché -> [nœud, globe ?, on l'a éteint ?, son ombre d'avant].
var _parts := {}
var _seek := 0.0


## `world` : `open_world.gd`, une fois le paysage et `_under` prêts.
func setup(world: Node3D) -> void:
	_world = world
	_land = world.land
	_under = world._under
	_veil = _land._dive_veil
	# Après le paysage et `under_water.gd`, qui réécrivent leurs réglages à chaque image.
	process_priority = 2


func _ready() -> void:
	_glass.shader = GLASS
	var sheet := ColorRect.new()
	sheet.material = _glass
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Avant la lentille de l'eau (-1), après l'étalonnage (-10).
	_layer.layer = -2
	_layer.visible = false
	_layer.add_child(sheet)
	add_child(_layer)


## Au chargement, derrière le rideau : la vitre compilée avant la première plongée.
func warm() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Le nœud reste : un shader libéré perd ce qu'il a compilé.
	_warmup = ShaderWarmup.new()
	add_child(_warmup)
	_warmup.add_canvas(_glass)
	await _warmup.run()


## Une image, à la toute fin de la caméra : `camera` porte déjà la vue de derrière, `yaw` et `pitch` sont ceux de la
## main. Rien n'est écrit tant qu'on ne plonge pas.
func follow(delta: float, player: Creature, camera: Camera3D, yaw: float, pitch: float) -> void:
	if _world == null:
		return
	var on: bool = Controls.option("dive_eyes", true)
	var able: bool = _world._moves.can_act()
	if not on or not able or not _under.enabled:
		reset()
		return
	var motor := player.motor
	var inside := motor.under
	if not inside and not _is_busy():
		_inside = false
		_headed = false
		return
	var calm: bool = Controls.option("calm_shake", false)
	var behind := camera.global_transform
	_fov_behind = camera.fov
	var level: float = _world._water_over(motor.position)
	if is_finite(level):
		_level = level
	var live := _live_eye(player, delta, calm)
	var close := camera.near * GLASS_NEARS
	var radius := clampf(maxf(GLASS_LEAST, close), GLASS_LEAST, GLASS_MOST)
	var steep := minf(absf(pitch) + deg_to_rad(EYE_FOV) * 0.5, PI * 0.5)
	# Hauteur à laquelle la ligne est juste hors de l'écran, en haut comme en bas.
	var rise := radius * clampf(sin(steep) + MARGIN, 0.5, 1.0 + MARGIN)
	if inside and _near <= 0.0:
		if not is_finite(level) or not _is_deep(live, rise, close):
			inside = false
		elif not _inside:
			_begin(behind.origin.y, live.y)
	if inside and not _inside:
		_haste = HASTE if motor.rise < -FALL or _level - live.y > SUNK else 1.0
	if not inside and _inside:
		_leapt = motor.air == Creature.Motor.Air.FLIGHT and motor.rise > 0.0
		_chop = 0.0
	_inside = inside
	_advance(delta, inside)
	_age(delta, inside)

	var share := smoothstep(0.0, 1.0, _near)
	var eye := behind.origin
	if _near > 0.0:
		eye = _place(player, behind.origin, live, rise, close, share)
		var own := Basis.from_euler(Vector3(pitch, yaw, 0.0))
		var view := behind.basis.orthonormalized().slerp(own, share)
		# L'horizon reste droit.
		view = Basis.looking_at(-view.z)
		if inside:
			_zoom = maxf(_zoom, share * (0.5 + 0.5 * _cross))
		else:
			_zoom = minf(_zoom, share)
		camera.fov = lerpf(_fov_behind, EYE_FOV, _zoom)
		camera.global_transform = Transform3D(view, eye)
	else:
		_zoom = 0.0
	at_eyes = _near >= 1.0 or (inside and _near > 0.5)
	_cover_body(player, share, eye, delta)
	_cut_blur(_near > 0.5)
	_shape_glass(camera, radius, calm)


## La couleur et l'épaisseur de l'eau, une fois `under_water.gd` passé. `night`, de 0 à 1.
func paint(night: float) -> void:
	if _world == null:
		return
	_night = night
	var split := _under.split
	if _veil != null:
		_veil.enabled = split
		if split:
			var camera: Camera3D = _land.walker.camera
			_veil.viewport = camera.get_viewport().get_viewport_rid()
			_veil.near = camera.near
			_veil.far = camera.far
			_veil.water = _under.veil_light
			_veil.density = _under.veil_density
			_veil.glass = _shape
			_veil.phase = _phase
	if not _layer.visible:
		return
	var deep := Color(_under.veil_light.x, _under.veil_light.y, _under.veil_light.z).linear_to_srgb()
	var tint := Vector3(clampf(deep.r, 0.0, 1.0), clampf(deep.g, 0.0, 1.0), clampf(deep.b, 0.0, 1.0)) * 0.5
	_glass.set_shader_parameter("body_tint", tint)
	# De nuit, un filet plus pâle mais jamais éteint : c'est lui qui dit où est la surface.
	_glass.set_shader_parameter("rim_light", Vector3(0.85, 0.95, 1.0).lerp(Vector3(0.17, 0.24, 0.30), night))


## Le menu de pause vient de reposer les réglages d'image : ce que les yeux coupent le reste.
func hold() -> void:
	if _blur_cut:
		_land._focus.enabled = false


## Tout est rendu, d'un coup : voyage, mort, changement de corps, vol libre, réglage éteint. Deux fois de suite, la
## seconde ne fait rien.
func reset() -> void:
	_inside = false
	_headed = false
	if _world == null or not _is_busy():
		return
	if _near > 0.0:
		var camera: Camera3D = _land.walker.camera
		camera.fov = _fov_behind
	_near = 0.0
	_cross = 0.0
	_sit = 0.0
	_zoom = 0.0
	_leapt = false
	_soaked = false
	_plunged = false
	_plunge = -1.0
	_air = -1.0
	at_eyes = false
	wet = 0.0
	_show_body()
	_cut_blur(false)
	_close_glass()


func _process(_delta: float) -> void:
	# Le paysage l'a réécrit : aux yeux, aucun sujet devant qui resterait net, le flou de bougé salirait tout.
	if _near > 0.0:
		_land._optics.steady = 1.0


# --- Le temps ---


## Quelque chose reste à montrer ou à rendre.
func _is_busy() -> bool:
	return _near > 0.0 or _plunge >= 0.0 or _air >= 0.0 or _layer.visible


## Assez d'eau sous la surface pour y tenir la vitre ; sinon, on reste derrière le corps.
func _is_deep(at: Vector3, rise: float, close: float) -> bool:
	var bed: float = _land.ground.height(at.x, at.z)
	return _level - bed > rise * 2.0 + close


## Une plongée commence. L'image d'avant était déjà sous l'eau (réglage rallumé, eau qui s'approfondit, arrivée au
## fond, tête déjà profonde) : il n'y a pas de surface à passer. `eye`, la vue de derrière de cette image, ne suffit
## pas à le dire : elle saute sous la surface dès que le corps plonge (`_cross_surface`), et la ligne d'eau ne se
## montrerait jamais.
func _begin(eye: float, head: float) -> void:
	var drowned: bool = _under.under or (eye < _level and _level - head > SUNK)
	_cross = 1.0 if drowned else 0.0
	_sit = _cross


func _advance(delta: float, inside: bool) -> void:
	if inside:
		_leapt = false
		if _near < 1.0:
			_near = minf(_near + delta * (1.0 / JOIN if _cross >= 1.0 else _haste / APPROACH), 1.0)
		elif _cross < 1.0:
			if _cross <= 0.0:
				_chop = 0.0
			_cross = minf(_cross + delta * _haste / CROSS, 1.0)
		else:
			_sit = minf(_sit + delta / SETTLE, 1.0)
		_soaked = _soaked or _cross > 0.5
		return
	_sit = maxf(_sit - delta / UNSETTLE, 0.0)
	if _near < 1.0 and _cross > 0.0:
		# Ressorti avant d'être aux yeux, l'œil déjà sous l'eau : la surface se passe d'un coup.
		_cross = 0.0
		_soaked = false
	elif _cross > 0.0:
		if _soaked:
			_soaked = false
			_air = 0.0
			_fall = 0.0
			_glass.set_shader_parameter("film_seed", randf() * 50.0)
		_cross = maxf(_cross - delta / (LEAP if _leapt else LEAVE), 0.0)
	# L'œil perce au milieu de D : le temps de l'air part de là.
	elif _near > 0.0 and (_leapt or _air < 0.0 or _air >= LEAVE * 0.5 + HOLD):
		_near = maxf(_near - delta / RETREAT, 0.0)
	if _cross <= 0.0:
		_plunged = false


func _age(delta: float, inside: bool) -> void:
	_chop += delta
	_phase = fmod(_phase + delta * 4.0, TAU * 10.0)
	if inside and not _plunged and _cross > 0.5:
		_plunged = true
		_plunge = 0.0
	elif _plunge >= 0.0:
		_plunge += delta
		if _plunge > FOCUS_WET * 2.6:
			_plunge = -1.0
	if _air >= 0.0:
		# Elle coule vite, puis de moins en moins : elle s'amincit.
		_fall += delta * lerpf(0.15, 1.1, exp(-_air / FILM_THIN))
		if inside or _cross <= 0.5:
			_air += delta
		if _air > DRY:
			_air = -1.0


# --- L'œil ---


## Les yeux de la créature dans le monde, lissés par rapport au corps : ni la nage ni un recentrage ne secouent.
func _live_eye(player: Creature, delta: float, calm: bool) -> Vector3:
	var motor := player.motor
	var body := Vector3(motor.position.x, motor.height, motor.position.y)
	var ahead := motor.forward()
	var girth := player.plan.bones[player.plan.head].radius_head
	var head := player.sight_point() + Vector3(ahead.x, 0.0, ahead.y) * girth * 0.6 - body
	if _headed:
		_head = _head.lerp(head, 1.0 - exp(-(HEAD_CALM if calm else HEAD_RATE) * delta))
	else:
		_head = head
		_headed = true
	var eye := body + _head
	# Au bord, l'eau manque parfois sous le museau : la place du corps, elle, en a.
	var there: float = _world._water_over(Vector2(eye.x, eye.z))
	if not is_finite(there):
		eye.x = body.x
		eye.z = body.z
	return eye


## Où est l'œil : la vraie place de la caméra, dont tout le reste se déduit.
func _place(player: Creature, behind: Vector3, live: Vector3, rise: float, close: float, share: float) -> Vector3:
	# Lent au milieu, quand la ligne est au centre de l'écran.
	var way := 1.0 - 2.0 * _cross
	var high := rise * (0.55 * way + 0.45 * way * way * way)
	var goal := live
	goal.y = lerpf(_level + high, minf(live.y, _level - rise), smoothstep(0.0, 1.0, _sit))
	# Un corps qui bondit emporte l'œil qui recule.
	if _cross <= 0.0:
		goal.y += maxf(live.y - goal.y, 0.0) * (1.0 - share)
	var eye := behind.lerp(goal, share)
	if _near < 1.0:
		if _cross >= 1.0:
			eye.y = minf(eye.y, _level - CLEAR)
		else:
			# Par-dessus le dos, et jamais à fleur d'eau : la surface se passe aux yeux.
			eye.y += player.plan.hip_height * 0.6 * sin(PI * share)
			eye.y = maxf(eye.y, _level + minf(rise, CLEAR))
	var bed: float = _land.ground.height(eye.x, eye.z)
	eye.y = maxf(eye.y, bed + close)
	return eye


# --- La vitre ---


## Règle la ligne d'eau de cette image, partout où elle coupe ou se dessine, et dit qui voile l'eau.
func _shape_glass(camera: Camera3D, radius: float, calm: bool) -> void:
	var high := camera.global_position.y - _level
	# La vitre n'est là que pour passer la surface, aux yeux.
	var crossing := _near >= 1.0 and absf(high) < radius * 1.5
	var swell := 0.0 if calm or not crossing else SWELL
	var chop := 0.0 if calm or not crossing else (CHOP_IN if _inside else CHOP_OUT) * exp(-_chop / CHOP_FADE)
	_shape = Vector4(high, radius if crossing else 0.0, swell, chop)
	var view := camera.global_basis
	var size := camera.get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(camera.fov) * 0.5)
	var spread := Vector2(tall * size.x / maxf(size.y, 1.0), tall)
	var split := false
	if crossing:
		var seen := _judge_line(view, spread, high, radius)
		var margin := swell + chop + radius * 0.05
		wet = seen.z
		# Le moteur ne sait que tout voiler, l'œil dessous, ou rien, l'œil dessus : entre les deux, la passe.
		var is_all_wet := seen.y < -margin and high < 0.0
		var is_all_dry := seen.x > margin and high > 0.0
		split = not is_all_wet and not is_all_dry
	else:
		wet = 1.0 if _near > 0.0 and high < 0.0 else 0.0
	_under.split = split and _veil != null and _veil.ready
	_under.split_level = _level
	_under.set_glass(_shape, _phase)

	var soft: float = CALM.x if calm else 1.0
	# Sous l'eau : plein flou tant que l'eau monte sur l'œil, puis il s'y fait.
	var haze_wet := 0.0
	if _plunge >= 0.0:
		haze_wet = HAZE_WET * soft * _fading(_plunge, FOCUS_WET)
	elif _inside and not _plunged and _cross > 0.0:
		haze_wet = HAZE_WET * soft
	# Dans l'air : flou, eau qui coule et clarté, chacun à son pas.
	var haze_dry := 0.0
	var film := 0.0
	var edge := 0.0
	var glare := 0.0
	if _air >= 0.0:
		var bent: float = CALM.y if calm else 1.0
		haze_dry = HAZE_DRY * soft * _fading(_air, FOCUS_DRY)
		film = FILM * bent * _fading(_air, FILM_THIN)
		edge = FILM_EDGE * bent * (1.0 - smoothstep(DRY_FROM, DRY, _air))
		glare = GLARE * (CALM.z if calm else 1.0) * (1.0 - _night) * exp(-maxf(_air - IRIS_WAIT, 0.0) / IRIS)
	# Le côté mouillé paraît plus gros le temps du passage, puis le champ resserré prend le relais.
	var bigger := clampf(_cross * 6.0, 0.0, 1.0) * (1.0 - _sit) if _near >= 1.0 else 0.0
	_layer.visible = crossing or haze_wet > 0.0 or _air >= 0.0 or bigger > 0.0
	if not _layer.visible:
		return
	_glass.set_shader_parameter("tilt", Vector3(view.x.y, view.y.y, view.z.y))
	_glass.set_shader_parameter("spread", spread)
	_glass.set_shader_parameter("glass", _shape)
	_glass.set_shader_parameter("phase", _phase)
	_glass.set_shader_parameter("line_share", 1.0 if crossing else 0.0)
	_glass.set_shader_parameter("swell_share", bigger)
	_glass.set_shader_parameter("haze_wet", haze_wet)
	_glass.set_shader_parameter("haze_dry", haze_dry)
	_glass.set_shader_parameter("film_bend", film)
	_glass.set_shader_parameter("film_rest", edge)
	_glass.set_shader_parameter("film_fall", _fall)
	_glass.set_shader_parameter("glare", glare)


## Ce qu'il reste à `since` secondes : d'abord presque tout, puis plus rien, sans à-coup.
func _fading(since: float, span: float) -> float:
	return exp(-(since / span) * (since / span))


## Hauteur sur l'eau du point le plus bas puis du plus haut de la vitre à l'écran, et part mouillée de l'image.
func _judge_line(view: Basis, spread: Vector2, high: float, radius: float) -> Vector3:
	var least := INF
	var most := -INF
	var count := 0
	for i in ACROSS:
		for j in DOWN:
			var x := (2.0 * i / (ACROSS - 1.0) - 1.0) * spread.x
			var y := (2.0 * j / (DOWN - 1.0) - 1.0) * spread.y
			var ray := view * Vector3(x, y, -1.0).normalized()
			var there := high + radius * ray.y
			least = minf(least, there)
			most = maxf(most, there)
			if there < 0.0:
				count += 1
	return Vector3(least, most, count / float(ACROSS * DOWN))


func _close_glass() -> void:
	_shape = Vector4.ZERO
	_layer.visible = false
	_under.split = false
	_under.set_glass(Vector4.ZERO, 0.0)
	if _veil != null:
		_veil.enabled = false


# --- Le corps et le flou ---


## Aux yeux, ni museau ni dos devant la vue ; l'ombre, elle, reste au fond de l'eau.
func _cover_body(player: Creature, share: float, eye: Vector3, delta: float) -> void:
	var girth := player.plan.bones[player.plan.head].radius_head
	var close := eye.distance_to(player.sight_point()) < girth * HIDE_NEAR
	if _near <= 0.0 or not (share > HIDE_FROM or close or _cross >= 1.0):
		_show_body()
		return
	_seek -= delta
	if not hidden or _seek <= 0.0:
		_seek = SEEK_EVERY
		_find_parts(player)
	hidden = true
	for id: int in _parts:
		var part: Array = _parts[id]
		if not is_instance_valid(part[0]):
			continue
		var node: GeometryInstance3D = part[0]
		# Ce qui n'a pas d'ombre n'a rien à garder. Les globes : la peau réécrit leur ombre à chaque image.
		if part[1] or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			if node.visible:
				part[2] = true
				node.visible = false
		elif node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			part[3] = node.cast_shadow
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _find_parts(player: Creature) -> void:
	var globes: Array = player._skin._globes if player._skin != null else []
	for node: GeometryInstance3D in player.find_children("*", "GeometryInstance3D", true, false):
		var id := node.get_instance_id()
		if not _parts.has(id):
			_parts[id] = [node, node is MeshInstance3D and globes.has(node), false, -1]


func _show_body() -> void:
	hidden = false
	if _parts.is_empty():
		return
	for id: int in _parts:
		var part: Array = _parts[id]
		if not is_instance_valid(part[0]):
			continue
		var node: GeometryInstance3D = part[0]
		if part[2]:
			node.visible = true
		if int(part[3]) >= 0 and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			node.cast_shadow = part[3]
	_parts.clear()


## La mise au point cherche le corps : sans lui devant, tout serait flou. Reposé à chaque image, un réglage la rallume.
func _cut_blur(cut: bool) -> void:
	if cut:
		_land._focus.enabled = false
	elif _blur_cut:
		_land._focus.enabled = _land._profile.dof and not "dof" in _land._muted
	_blur_cut = cut
