extends RefCounted
## Allure déduite du nombre de pattes et de la vitesse. Une seule loi pour tous les corps : une
## vague qui remonte de l'arrière vers l'avant de chaque flanc, les deux flancs en opposition.
## Le retard entre deux pattes voisines d'un même flanc passe de 1/(2n) à basse vitesse à 1/2 à
## haute vitesse (n = nombre de paires) :
##   1 paire : bipède, puis course avec phase de vol ;
##   2 paires : pas (1/4), puis trot (1/2), puis galop (les flancs se rapprochent) ;
##   3 paires et plus : vague, puis tétrapode, puis tripode.

const GRAVITY := 9.81
## Hauteur des hanches en marche, en part de la hauteur debout. Nos angles au repos sont ceux d'un
## mi-appui en marche lente (`anatomie-mammiferes`, § 2) : une bête qui marche ne s'accroupit pas.
## Le plus bas ne sert qu'à gagner de la portée, lancée. Les trois valeurs sont estimées.
const HIGHEST := 0.97
const LOWEST := 0.86
## Plancher d'un quadrupède au pas et au trot : en pente, la foulée raccourcit (décision 325).
const WALKING := 0.927
## Il cède pour que la cadence reste sous cette part de celle du passage au galop : au-delà, la bête
## trottinerait. Estimé.
const UNHURRIED := 0.85
## Nombre de Froude sous lequel un corps est à l'arrêt : aucune foulée à faire, rien à céder.
const STILL := 0.001
## Appui le plus bref, en part du cycle : galop, puis course à deux pattes. Estimés.
const BRIEFEST := [0.17, 0.24]
## Au grand trot, part de ce raccourcissement déjà permise.
const BRISK := 0.4
## Part du chemin de la loi qu'une patte en colonne garde au moins, au pas.
const COLUMN_PATH := 0.92


## Ce que balaie une paire de pattes dressées, en mètres.
class Span:
	## De la hanche à l'articulation des doigts, patte presque tendue.
	var reach := 1.0
	## Hauteur de la hanche au-dessus de cette articulation, debout.
	var height := 1.0
	var spread := 0.0
	## Avancée du pied devant la hanche, au repos.
	var ahead := 0.0
	## Ce que l'omoplate glisse, dans chaque sens.
	var slide := 0.0
	## Part de la patte en colonne : au pas, elle reste tendue et la foulée est courte.
	var column := 0.0

	## Distance à plat où une patte de portée `square` (au carré) touche un sol qui descend de `fall`
	## par mètre, sa hanche à `high` au-dessus de lui. Négatif : il monte.
	static func farthest(square: float, high: float, fall: float) -> float:
		var whole := 1.0 + fall * fall
		return (sqrt(maxf(square * whole - high * high, 0.0)) - fall * high) / whole

	## Chemin du corps au-dessus du pied posé, à cette hauteur de marche, sur un sol qui descend de
	## `grade` par mètre d'un côté.
	func travel(at: float, grade: float, centred: float) -> float:
		var square := reach * reach - spread * spread
		var half := maxf(farthest(square, height * at, grade), 0.1 * reach)
		return 2.0 * maxf(half - absf(ahead) * (1.0 - centred) + slide, 0.1 * reach)

	## Hauteur la plus basse admise, en part de celle debout. Une colonne reste tendue, mais descend
	## s'il le faut pour garder presque tout le chemin que veut la loi, `path`.
	func floor_at(speed_number: float, grade: float, centred: float, path: float) -> float:
		var slack := column * (1.0 - smoothstep(0.25, 0.9, speed_number))
		slack *= 1.0 - smoothstep(0.0, 0.2, grade)
		var enough := maxf(lowest(COLUMN_PATH * path, grade, centred), LOWEST)
		return minf(lerpf(LOWEST, HIGHEST, slack), enough)

	## Hauteur, en part de celle debout, qui laisse faire ce chemin.
	func lowest(path: float, grade: float, centred: float) -> float:
		var half := maxf(path * 0.5 + absf(ahead) * (1.0 - centred) - slide, 0.0)
		var square := reach * reach - spread * spread - half * half
		return (sqrt(maxf(square, 0.0)) - grade * half) / height


var pairs := 1
var hip_height := 1.0
var reach := 1.0
## Écart latéral du pied à la hanche : il mange une part de la portée.
var spread := 0.0
## Hauteur de marche, en part de la hauteur debout : une patte trop juste oblige à s'accroupir
## pour garder une foulée normale, comme le font les petits animaux.
var low := 0.89
## Vitesse à partir de laquelle ce corps galope (`Capabilities`) ; `INF` s'il ne galope pas.
var gallop_from := INF
## Nom d'allure donné par le pont quand la pose se calcule en Rust ; vide : déduit ici.
var called := ""

## Position dans le cycle, de 0 à 1.
var cycle := 0.0
## Part du cycle pendant laquelle une patte est au sol.
var duty := 0.7
## Cycles par seconde.
var frequency := 0.0
var stride := 0.0
var froude := 0.0
## 0 au pas, 1 à la course (phase de vol ou appuis brefs).
var run := 0.0
## 0 sauf chez les quadrupèdes lancés.
var gallop := 0.0

## Pattes dressées : la foulée, l'appui et la hauteur se règlent ensemble. Vide : pattes étalées ou
## trois paires et plus, qui gardent leur loi. Train arrière, puis train avant.
var spans: Array[Span] = []
var mass := 1.0

## Pente du sol sous le corps, dans son sens de marche, sans signe : une des deux moitiés de l'appui
## est en contrebas.
var grade := 0.0
## De 0 à 1 : l'appui se centre sous la hanche dès que le corps avance.
var centred := 0.0
## Marche redressée demandée (décision 325). Faux : la loi d'avant, celle du joueur, au bit près. Ne se lit que par
## `upright`.
var tall := false

var _lag := 0.25
## Retard du flanc droit, train arrière puis train avant.
var _flank := PackedFloat32Array([0.5, 0.5])


func setup(pair_count: int, height: float, leg_reach: float, leg_spread: float) -> void:
	pairs = pair_count
	hip_height = height
	reach = leg_reach
	spread = leg_spread
	_lag = 0.5 / pairs
	var room := pow(reach * 0.96, 2.0) - spread * spread - pow(0.55 * hip_height, 2.0)
	low = clampf(sqrt(maxf(room, 0.0)) / hip_height, 0.78, 0.89)


## Règle la marche sur la masse, en kilogrammes, et sur ce que chaque paire atteint.
func fit(kilograms: float, pair_spans: Array[Span]) -> void:
	if pairs < 3 and not sprawled():
		low = HIGHEST
		mass = kilograms
		spans = pair_spans


func fitted() -> bool:
	return not spans.is_empty()


## Marche redressée, pour de bon : quatre pattes dressées seulement. Un bipède, une patte étalée ou trois paires
## gardent la loi d'avant, à l'arrêt compris.
func upright() -> bool:
	return tall and pairs == 2 and fitted()


## Part de ses règles qui vaut à cette allure : tout au pas et au trot, rien lancé (Froude 2).
func upright_share() -> float:
	return 1.0 - smoothstep(1.0, 2.0, froude) if upright() else 0.0


## Place de reste devant la hanche à la pose, au-delà d'un appui centré.
func room(pair: int) -> float:
	if spans.is_empty():
		return INF
	return maxf(spans[mini(pair, 1)].travel(low, grade, centred) - stride * duty, 0.0) * 0.5


## Où en est le va-et-vient de l'omoplate : 1 à la pose, -1 au lever.
func sway(pair: int, side: int) -> float:
	var at := phase(pair, side)
	if spans.is_empty():
		return cos(TAU * at)
	return cos(PI * (at / duty if at < duty else 1.0 + (at - duty) / (1.0 - duty)))


## Cadence d'un animal de cette masse au passage du trot au galop, en foulées par seconde :
## 4,19 M^-0,15 (Heglund et Taylor 1988, dans `science-du-vivant`).
static func passage(kilograms: float) -> float:
	return 4.19 * pow(maxf(kilograms, 0.001), -0.15)


## Pattes écartées sur le côté, genoux plus hauts que le corps.
func sprawled() -> bool:
	return spread > 0.5 * hip_height


## Vitesse qui donne un nombre de Froude, donc la même allure à toutes les tailles.
func speed_at(target_froude: float) -> float:
	return sqrt(target_froude * GRAVITY * hip_height)


func advance(speed: float, delta: float) -> void:
	froude = speed * speed / (GRAVITY * hip_height)
	var quick := smoothstep(0.12, 0.62, froude)
	var goal_duty: float
	if pairs >= 3:
		goal_duty = lerpf(1.0 - 0.8 / pairs, 0.54, smoothstep(0.02, 0.6, froude))
		# Lancé, chaque appui se raccourcit : sans cela les pattes s'affolent.
		goal_duty = lerpf(goal_duty, 0.38, smoothstep(0.6, 3.0, froude))
	else:
		goal_duty = lerpf(0.70, 0.60 if pairs == 1 else 0.56, smoothstep(0.03, 0.4, froude))
		goal_duty = lerpf(goal_duty, 0.42, smoothstep(0.4, 1.0, froude))
		goal_duty = lerpf(goal_duty, 0.32, smoothstep(1.0, 3.2, froude))
	# Galop : les postérieurs presque ensemble, puis les antérieurs, et deux temps de vol (bref
	# membres tendus, long membres groupés).
	goal_duty = lerpf(goal_duty, 0.21, gallop)
	var blend := 1.0 - exp(-5.0 * delta)
	# Longueur de foulée selon le nombre de Froude (Alexander).
	var law := 2.3 * hip_height * pow(maxf(froude, 0.01), 0.3)
	var wish := law
	var most := INF
	var bottom := LOWEST
	if fitted():
		wish = maxf(law, speed / passage(mass))
		centred = lerpf(centred, smoothstep(0.005, 0.08, froude), blend)
		var wanted := law * goal_duty
		var rear := spans[0].floor_at(froude, grade, centred, wanted)
		var front := spans[1].floor_at(froude, grade, centred, wanted)
		# Lancé (Froude 2), rien ne change : `stand` vaut `LOWEST` tout juste, sous tout autre plancher.
		if upright():
			# Une patte qui marche reste à `stand`, et ne descend que pour faire le chemin d'une
			# cadence tranquille, `calm`.
			var stand := lerpf(LOWEST, WALKING, 1.0 - smoothstep(1.0, 2.0, froude))
			var calm := speed * goal_duty / (UNHURRIED * passage(mass))
			rear = maxf(rear, minf(stand, spans[0].lowest(calm, grade, centred)))
			front = maxf(front, minf(stand, spans[1].lowest(calm, grade, centred)))
		bottom = minf(rear, front)
		most = minf(
			spans[0].travel(rear, grade, centred), spans[1].travel(front, grade, centred)
		)
		# Une foulée plus longue que ce que la patte balaie : l'appui raccourcit, le corps vole.
		var least: float = minf(BRIEFEST[1] if pairs == 1 else BRIEFEST[0], goal_duty)
		var fast := smoothstep(1.0, 3.2, froude) if pairs == 1 else maxf(gallop, BRISK * run)
		goal_duty = clampf(most / wish, lerpf(goal_duty, least, fast), goal_duty)
	duty = lerpf(duty, goal_duty, blend)
	run = lerpf(run, smoothstep(0.4, 1.0, froude) if pairs < 3 else 0.0, blend)
	var bound := (
		smoothstep(0.82 * gallop_from, 1.05 * gallop_from, speed) if gallop_from < INF else 0.0
	)
	gallop = lerpf(gallop, bound if pairs == 2 else 0.0, blend * 0.6)
	# Au-delà de trois paires, l'onde reste lisible à toute vitesse : jamais une patte sur deux.
	var tight := 0.5 if pairs <= 3 else 0.32
	_lag = lerpf(_lag, lerpf(lerpf(0.5 / pairs, tight, quick), 0.45, gallop), blend)
	# Au galop les postérieurs poussent presque ensemble, les antérieurs se reçoivent l'un puis
	# l'autre.
	_flank[0] = lerpf(0.5, 0.09, gallop)
	_flank[1] = lerpf(0.5, 0.17, gallop)
	# Bornée par ce que la patte atteint.
	if fitted():
		stride = minf(wish, most / duty)
		var path := stride * duty
		if upright():
			path *= smoothstep(0.0, STILL, froude)
		var height := minf(spans[0].lowest(path, grade, centred), spans[1].lowest(path, grade, centred))
		low = lerpf(low, clampf(height, bottom, HIGHEST), blend)
	else:
		var travel := (
			1.65
			* sqrt(
				maxf(
					pow(reach * 0.96, 2.0) - pow(hip_height * low, 2.0) - spread * spread,
					0.01 * reach * reach
				)
			)
		)
		travel = minf(travel, 1.25 * reach)
		stride = minf(law, travel / duty)
	frequency = speed / maxf(stride, 0.0001)
	cycle = fposmod(cycle + frequency * delta, 1.0)


## 0 quand un pied porte, jusqu'à 1 au milieu d'un temps de vol du galop (ramassé ou étendu).
func flight() -> float:
	var gathered := _lag + _flank[1] + duty
	var stretched := _flank[0] + duty
	return (
		gallop
		* maxf(
			_bump((gathered + 1.0) * 0.5, maxf(1.0 - gathered, 0.02) * 0.75),
			0.4 * _bump((stretched + _lag) * 0.5, maxf(_lag - stretched, 0.02))
		)
	)


func _bump(center: float, half: float) -> float:
	var away := absf(wrapf(cycle - center, -0.5, 0.5))
	return pow(cos(PI * 0.5 * minf(away / half, 1.0)), 2.0)


## Phase d'une patte : 0 à la pose, `duty` au lever.
func phase(pair: int, side: int) -> float:
	return fposmod(cycle - pair * _lag - (0.0 if side > 0 else _flank[mini(pair, 1)]), 1.0)


func swing_time() -> float:
	var scale := sqrt(hip_height)
	# Une foulée longue laisse la patte plus longtemps en l'air.
	var most := 0.90 if fitted() else 0.55
	return clampf((1.0 - duty) / maxf(frequency, 0.05), 0.16 * scale, most * scale)


func stance_time() -> float:
	return duty / maxf(frequency, 0.05)


func name() -> String:
	if not called.is_empty():
		return called
	if pairs == 1:
		return "course" if run > 0.5 else "marche"
	if pairs == 2:
		if gallop > 0.5:
			return "galop"
		return "trot" if _lag > 0.42 else "pas"
	if _lag > 0.45:
		return "tripode"
	return "vague" if _lag < 0.25 else "intermédiaire"
