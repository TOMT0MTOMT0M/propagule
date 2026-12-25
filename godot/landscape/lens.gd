extends RefCounted
## Mise au point sur la créature du joueur, par l'optique d'un vrai objectif : le flou d'un point
## très lointain vaut f² / (N · distance), f étant la focale qui donne le champ de la caméra sur
## un capteur de 24 mm de haut. Une petite créature filmée de près a donc un fond bien plus flou
## qu'une géante. Deux écarts voulus avec le réel : rien ne se floute à moins de `KEPT` longueurs de
## corps derrière elle (ce qu'elle mange, chasse ou fuit se lit), et le flou est borné.
## Valeurs : docs/references/objectif.md.

const SENSOR := 24.0
## Ouverture du diaphragme.
const OPENING := 1.4
## Part gardée du flou réel, et rayon le plus large, en part de la hauteur (3 pixels en 1080p) :
## au-delà, une chasseuse se dissout dans le fond.
const SHARE := 0.8
const WIDEST := 0.003
## Longueurs de corps nettes derrière le sujet ; le flou est plein `FAR_FULL` fois plus loin,
## davantage pour un petit corps, cerné de choses plus grandes que lui (tailles en mètres).
const KEPT := 7.5
const FAR_FULL := 6.0
const FAR_FULL_SMALL := 10.0
const SMALL := 0.35
const TALL := 1.0
## Devant, tout est net jusqu'à cette part du chemin de l'objectif au sujet.
const NEAR_CLEAR := 0.35
## Le flou de devant est plein à cette part de la distance où il commence.
const NEAR_FULL := 0.55
## Le moteur compte `dof_blur_amount` en tranches de 64 pixels.
const ENGINE_UNIT := 64.0
## En pleine course, le flou perd cette part ; allures en longueurs de corps par seconde.
const RUN_LOSS := 0.45
const RUN_FROM := 2.5
const RUN_FULL := 7.0
## Une menace dans le cadre à moins de cette distance (mètres) reste nette : la zone nette s'étend
## jusqu'à elle, de cette marge en plus, comme un opérateur qui ferme le diaphragme.
const THREAT_FAR := 45.0
const THREAT_ROOM := 2.0
## La nuit, le flou perd cette part : les étoiles restent des points.
const NIGHT_LOSS := 0.85

var enabled := true
## De 0 (jour) à 1 (nuit).
var night := 0.0
## Milieu du corps qui chasse le joueur ; infini s'il n'y en a pas.
var threat := Vector3.INF
## De 0 à 1 : `threat` annonce ou frappe. Elle est nette à toute distance, devant le joueur aussi.
var alarm := 0.0

var _lens: CameraAttributesPractical
var _last := Vector3.INF
var _pace := 0.0
var _power := 0.0
var _pull := 0.0


func _init(lens: CameraAttributesPractical) -> void:
	_lens = lens


## Une image. `subject` : milieu du corps ; `size` : sa plus grande dimension, en mètres.
func follow(camera: Camera3D, subject: Vector3, size: float, delta: float) -> void:
	var eye := camera.global_position
	var away := (subject - eye).dot(-camera.global_basis.z)
	var moved := subject.distance_to(_last) if _last.is_finite() else 0.0
	var fresh := not _last.is_finite() or moved > maxf(3.0, size * 4.0)
	_last = subject
	var pace := 0.0 if fresh or delta <= 0.0 else moved / delta / maxf(size, 0.05)
	_pace = pace if fresh else lerpf(_pace, pace, 1.0 - exp(-3.0 * delta))
	# Le regard va ailleurs (chasseuse, plan fixe) : plus de sujet, plus de flou.
	var framed := away > camera.near and camera.is_position_in_frustum(subject)
	var wanted := 0.0
	if enabled and framed:
		wanted = 1.0 - RUN_LOSS * smoothstep(RUN_FROM, RUN_FULL, _pace)
		wanted *= 1.0 - NIGHT_LOSS * night
	_power = wanted if fresh or not enabled else lerpf(_power, wanted, 1.0 - exp(-lerpf(4.0, 15.0, alarm) * delta))
	var on := _power > 0.02
	_lens.dof_blur_far_enabled = on
	_lens.dof_blur_near_enabled = on
	if not on or not framed:
		return
	var tall := float(camera.get_viewport().get_visible_rect().size.y)
	var window := camera.get_window()
	if window != null and camera.get_viewport() == window:
		tall = float(window.size.y)
	var focal := SENSOR * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	var spot := focal * focal / (OPENING * away * 1000.0)
	var radius := minf(spot * 0.5 / SENSOR * SHARE, WIDEST) * tall * _power
	_lens.dof_blur_amount = radius / ENGINE_UNIT
	var begin := away + size * KEPT
	var blurred := begin * lerpf(FAR_FULL_SMALL, FAR_FULL, smoothstep(SMALL, TALL, size))
	_pull = lerpf(_pull, _pulled(camera, begin), 1.0 if fresh else 1.0 - exp(-lerpf(2.5, 15.0, alarm) * delta))
	begin += _pull
	_lens.dof_blur_far_distance = begin
	_lens.dof_blur_far_transition = maxf(blurred - begin, begin)
	# Devant : le sol reste net autour des pattes et bien avant ; sur une pente, il y en a beaucoup.
	var near := maxf(minf(away - size * 0.5, away * NEAR_CLEAR), camera.near * 2.0)
	if alarm > 0.0 and threat.is_finite():
		var closest := (threat - eye).dot(-camera.global_basis.z) - THREAT_ROOM
		near = lerpf(near, clampf(closest, camera.near * 2.0, near), alarm)
	_lens.dof_blur_near_distance = near
	_lens.dof_blur_near_transition = near * (1.0 - NEAR_FULL)


## Ce qu'il faut ajouter à la zone nette, qui finit à `begin`, pour y prendre la menace.
func _pulled(camera: Camera3D, begin: float) -> float:
	if not threat.is_finite() or (alarm <= 0.0 and not camera.is_position_in_frustum(threat)):
		return 0.0
	var away := (threat - camera.global_position).dot(-camera.global_basis.z)
	return maxf(away + THREAT_ROOM - begin, 0.0) if away < THREAT_FAR or alarm > 0.0 else 0.0
