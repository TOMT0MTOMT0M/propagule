extends RefCounted
## Allure déduite du nombre de pattes et de la vitesse. Une seule loi pour tous les corps : une
## vague qui remonte de l'arrière vers l'avant de chaque flanc, les deux flancs en opposition.
## Le retard entre deux pattes voisines d'un même flanc passe de 1/(2n) à basse vitesse à 1/2 à
## haute vitesse (n = nombre de paires) :
##   1 paire : bipède, puis course avec phase de vol ;
##   2 paires : pas (1/4), puis trot (1/2), puis galop (les flancs se rapprochent) ;
##   3 paires et plus : vague, puis tétrapode, puis tripode.

const GRAVITY := 9.81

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
	# Longueur de foulée selon le nombre de Froude (Alexander), bornée par ce que la patte atteint.
	stride = 2.3 * hip_height * pow(maxf(froude, 0.01), 0.3)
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
	stride = minf(stride, travel / duty)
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
	return clampf((1.0 - duty) / maxf(frequency, 0.05), 0.16 * scale, 0.55 * scale)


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
