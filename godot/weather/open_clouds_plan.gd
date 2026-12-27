extends RefCounted
## Le calendrier des nuages qui avancent (spec 036, étape 2) : quelles voûtes on montre, de combien elles
## glissent, laquelle se calcule et combien par image. Des nombres seulement : ni carte graphique, ni image.
##
## Deux voûtes se montrent, `front` puis `back`, calculées pour des heures du monde multiples de `STEP_MS` ;
## l'image passe en fondu de l'une à l'autre. Pendant ce temps `next` se calcule, par petites parts. Places en
## millimètres entiers, repliées dans `LOOP` : à la couture est-ouest, rien ne change.

## Largeur du monde (mm). Le champ de nuages se répète avec elle, du nord au sud aussi.
const LOOP := 64_512_000
## Une voûte toutes les dix secondes du monde.
const STEP_MS := 10_000
## Secondes réelles que prend un calcul : moins que l'écart entre deux voûtes, il en reste pour un retard.
## À 9, un envoi perd un dixième de son travail, mais des à-coups répétés coûtent moitié plus de retard.
const SPAN := 8.0
## Un calcul, en groupes de 8 x 8 points : une ligne, puis le tout.
const ROW := 192
const GROUPS := ROW * ROW
## Groupes par image, au plus : une voûte prend 290 images au moins. À 60 images par seconde il n'en part que 77 ;
## ce plafond ne sert qu'aux images lentes. Durées mesurées et attendues : `docs/systemes/nuages.md`.
const MOST := 128
## Un rayon se calcule en autant de parts, une par image : le début d'un morceau, la suite des deux précédents.
const PARTS := 3
## Secondes réelles que dure un fondu, au moins.
const FADE := 3.0
## Au-delà (m, puis m/s), l'œil n'a pas marché : on l'a déplacé. Au-delà (ms), l'horloge a sauté.
const LEAP := 20.0
const LEAP_SPEED := 150.0
const LEAP_MS := 1_000
## L'horloge avance par pas de 33 ms (`TICK_HZ`) ; `shown` la suit sans à-coup.
const TICK_MS := 34.0
## Le plus vite que coure l'horloge : 8 au gîte, 60 dans le menu de debug.
const QUICKEST := 100.0
## Secondes sur lesquelles se lit cette allure.
const PACE_OVER := 0.5
## Œil prévu : pas plus loin que ce temps (s) ni plus vite que cela (m/s).
const LEAD := 25.0
const LEAD_SPEED := 60.0
## Glissement le plus long (km), pour une voûte très en retard.
const SLIDE := 1.2


class Dome:
	extends RefCounted
	## Laquelle des trois paires de textures.
	var slot := 0
	## L'heure du monde qu'elle montre (ms), l'œil et la dérive de son calcul (mm, repliés).
	var at_ms := 0
	var eye := Vector2i.ZERO
	var drift := Vector2i.ZERO
	## Groupes déjà commencés, puis images à attendre pour que les derniers soient finis.
	var done := 0
	var tail := PARTS - 2


## Images dessinées au dernier envoi permis, et vrai depuis qu'une image s'est tournée sans être dessinée.
var _drawn := -1
var _slept := false

var front: Dome
var back: Dome
var next: Dome
## L'heure montrée (ms), lissée entre deux pas de l'horloge.
var shown := 0.0
## Millisecondes du monde par milliseconde réelle.
var pace := 1.0

var _drift: Callable
var _eye := Vector2i.ZERO
var _told := 0
var _from := 0.0
var _to := 0.0
var _gone := PACE_OVER * 1000.0
var _real := PACE_OVER * 1000.0
var _owed := 0.0
var _mixed := 0.0


## `drift` : rend la dérive repliée (mm, Vector2i) à une heure du monde (ms, int).
func _init(drift: Callable) -> void:
	_drift = drift


static func fold(at: Vector2i) -> Vector2i:
	return Vector2i(posmod(at.x, LOOP), posmod(at.y, LOOP))


## Le même écart, par le plus court chemin autour du monde.
static func near(gap: Vector2i) -> Vector2i:
	var half := LOOP / 2
	return Vector2i(posmod(gap.x + half, LOOP) - half, posmod(gap.y + half, LOOP) - half)


func is_begun() -> bool:
	return front != null


## Repart de zéro : les deux voûtes de cette heure, à calculer en entier avant de montrer.
func begin(clock_ms: int, eye: Vector2i) -> void:
	var from := floori(float(clock_ms) / STEP_MS) * STEP_MS
	front = _dome(0, from, eye)
	back = _dome(1, from + STEP_MS, eye)
	next = null
	_eye = eye
	_told = clock_ms
	shown = float(clock_ms)
	pace = 1.0
	_gone = PACE_OVER * 1000.0
	_real = _gone
	_owed = 0.0
	_from = float(from)
	_to = _from + STEP_MS
	_mixed = _due()


## Le garde, à demander avant `advance` : aucun envoi fenêtre réduite, et un seul par image comptée par le moteur. Il faut
## les deux conditions : mesuré le 27/12, projet vide, `drawn` monte aussi fenêtre réduite, d'un par image, et les envois
## partent alors un par un. La seconde ne sert que si le moteur cessait de dessiner sans fermer la fenêtre : ce qu'on
## demande à l'appareil qui dessine s'enregistre aussitôt, et s'entasserait.
## `can_draw` : `DisplayServer.window_can_draw()` ; `drawn` : `Engine.get_frames_drawn()`.
func opens(can_draw: bool, drawn: int) -> bool:
	if not can_draw or drawn == _drawn:
		_slept = true
		return false
	_drawn = drawn
	return true


## Une image. `eye` : place repliée (mm) ; `speed` : m/s ; `delta` : s réelles. Rend la part de `next` à
## calculer : premier groupe, puis combien ; elle est comptée comme faite.
func advance(clock_ms: int, eye: Vector2i, speed: Vector2, delta: float) -> Vector2i:
	var walked := near(eye - _eye)
	if Vector2(walked).length() > (LEAP + LEAP_SPEED * delta) * 1000.0:
		_carry(walked)
	_eye = eye
	if _slept:
		_wake(clock_ms)
	_follow_clock(clock_ms, delta)
	# Quand l'horloge accélère, le fondu en cours garde sa durée à l'écran.
	_mixed = minf(_due(), _mixed + delta / FADE)
	if next != null and next.done >= GROUPS and next.tail <= 0 and _mixed >= 1.0:
		_turn()
	if next == null:
		_order(speed)
	if next.done >= GROUPS:
		next.tail -= 1
		return Vector2i.ZERO
	# Ce qui dépasse le plafond est perdu, pas rattrapé : la voûte arrive plus tard.
	_owed = minf(_owed + GROUPS * delta / SPAN, float(MOST))
	var count := mini(int(_owed), GROUPS - next.done)
	_owed -= count
	var run := Vector2i(next.done, count)
	next.done += count
	return run


## Part de `back` dans l'image, de 0 à 1.
func mix() -> float:
	return _mixed


## De l'œil de son calcul à celui d'ici, dérive déduite (km, est et sud).
func slide(dome: Dome) -> Vector2:
	var now: Vector2i = _drift.call(int(shown))
	var gap := near(near(_eye - dome.eye) - near(now - dome.drift))
	return (Vector2(gap) / 1_000_000.0).limit_length(SLIDE)


func _due() -> float:
	return clampf((shown - _from) / (_to - _from), 0.0, 1.0)


func _dome(slot: int, at_ms: int, eye: Vector2i) -> Dome:
	var dome := Dome.new()
	dome.slot = slot
	dome.at_ms = at_ms
	dome.eye = fold(eye)
	dome.drift = _drift.call(at_ms)
	return dome


## `back` est seule à l'image : elle passe devant, et `next` entre en fondu.
func _turn() -> void:
	var quick := maxf(pace, 1.0)
	front = back
	back = next
	next = null
	# À l'heure, le fondu part de l'heure exacte de la voûte ; en retard, de maintenant, sans saut.
	var late := shown - front.at_ms
	_from = float(front.at_ms) if late >= 0.0 and late < 50.0 * quick else shown
	_to = clampf(float(back.at_ms), _from + FADE * 1000.0 * quick, _from + STEP_MS * quick)
	_mixed = _due()


## Commande la voûte d'après. Quand l'horloge court, celles qui n'auraient pas le temps sont sautées.
func _order(speed: Vector2) -> void:
	# Jamais deux fois la même heure : au moins une demi-voûte après celle qui entre en fondu.
	var ready := maxf(maxf(_to, back.at_ms + STEP_MS * 0.5), shown + pace * SPAN * 1000.0)
	var at := (floori(ready / STEP_MS) + 1) * STEP_MS
	var lead := minf((at - shown) / 1000.0 / maxf(pace, 1.0), LEAD)
	var ahead := Vector2i((speed.limit_length(LEAD_SPEED) * lead * 1000.0).round())
	_owed = 0.0
	next = _dome(3 - front.slot - back.slot, at, _eye + ahead)


## On a déplacé l'œil : les voûtes montrées le suivent, le ciel ne bouge pas ; la suivante est refaite ici.
func _carry(by: Vector2i) -> void:
	for dome: Dome in [front, back]:
		dome.eye = fold(dome.eye + by)
	next = null


func _follow_clock(clock_ms: int, delta: float) -> void:
	var gone := clock_ms - _told
	var real := delta * 1000.0
	_told = clock_ms
	if gone < -TICK_MS or gone > LEAP_MS + real * QUICKEST:
		_skip(clock_ms)
		return
	var keep := exp(-delta / PACE_OVER)
	_gone = _gone * keep + gone
	_real = _real * keep + real
	pace = clampf(_gone / maxf(_real, 1.0), 0.0, QUICKEST)
	var told := float(clock_ms)
	shown = maxf(shown, clampf(shown + real * pace, told, told + TICK_MS * maxf(pace, 1.0)))


## Le monde a tourné sans être dessiné : ce qui n'a pas été calculé est oublié, jamais rattrapé. Le ciel reprend tel quel.
func _wake(clock_ms: int) -> void:
	_slept = false
	if absi(clock_ms - _told) > LEAP_MS:
		_skip(clock_ms)
	_told = clock_ms
	shown = maxf(shown, float(clock_ms))


## L'horloge a sauté : même chose, dans le temps.
func _skip(clock_ms: int) -> void:
	var now: Vector2i = _drift.call(clock_ms)
	var before: Vector2i = _drift.call(int(shown))
	var by := near(now - before)
	var jump := clock_ms - shown
	for dome: Dome in [front, back]:
		dome.drift = fold(dome.drift + by)
		dome.at_ms += int(jump)
	_from += jump
	_to += jump
	shown = float(clock_ms)
	next = null
