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
## Vitesse à partir de laquelle ce corps galope (`Capabilities`) ; `INF` s'il ne galope pas.
var gallop_from := INF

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
var _flank := 0.5


func setup(pair_count: int, height: float, leg_reach: float, leg_spread: float) -> void:
	pairs = pair_count
	hip_height = height
	reach = leg_reach
	spread = leg_spread
	_lag = 0.5 / pairs


## Vitesse qui donne un nombre de Froude, donc la même allure à toutes les tailles.
func speed_at(target_froude: float) -> float:
	return sqrt(target_froude * GRAVITY * hip_height)


func advance(speed: float, delta: float) -> void:
	froude = speed * speed / (GRAVITY * hip_height)
	var quick := smoothstep(0.12, 0.62, froude)
	var goal_duty: float
	if pairs >= 3:
		goal_duty = lerpf(1.0 - 0.8 / pairs, 0.54, smoothstep(0.02, 0.6, froude))
	else:
		goal_duty = lerpf(0.70, 0.60 if pairs == 1 else 0.56, smoothstep(0.03, 0.4, froude))
		goal_duty = lerpf(goal_duty, 0.42, smoothstep(0.4, 1.0, froude))
		goal_duty = lerpf(goal_duty, 0.32, smoothstep(1.0, 3.2, froude))
	var blend := 1.0 - exp(-5.0 * delta)
	duty = lerpf(duty, goal_duty, blend)
	run = lerpf(run, smoothstep(0.4, 1.0, froude) if pairs < 3 else 0.0, blend)
	var bound := (
		smoothstep(0.82 * gallop_from, 1.05 * gallop_from, speed) if gallop_from < INF else 0.0
	)
	gallop = lerpf(gallop, bound if pairs == 2 else 0.0, blend * 0.6)
	# Galop : les postérieurs presque ensemble, puis les antérieurs, et deux temps de vol (bref
	# membres tendus, long membres groupés).
	goal_duty = lerpf(goal_duty, 0.25, gallop)
	duty = lerpf(duty, goal_duty, blend * gallop)
	_lag = lerpf(_lag, lerpf(lerpf(0.5 / pairs, 0.5, quick), 0.45, gallop), blend)
	_flank = lerpf(0.5, 0.09, gallop)
	# Longueur de foulée selon le nombre de Froude (Alexander), bornée par ce que la patte atteint.
	stride = 2.3 * hip_height * pow(maxf(froude, 0.01), 0.3)
	var travel := (
		1.65
		* sqrt(maxf(pow(reach * 0.96, 2.0) - pow(hip_height * 0.89, 2.0) - spread * spread, 0.01))
	)
	travel = minf(travel, 1.25 * reach)
	stride = minf(stride, travel / duty)
	frequency = speed / maxf(stride, 0.01)
	cycle = fposmod(cycle + frequency * delta, 1.0)


## 0 quand un pied porte, jusqu'à 1 au milieu d'un temps de vol du galop (ramassé ou étendu).
func flight() -> float:
	return gallop * maxf(_bump(0.89, 0.14), 0.55 * _bump(0.40, 0.09))


func _bump(center: float, half: float) -> float:
	var away := absf(wrapf(cycle - center, -0.5, 0.5))
	return pow(cos(PI * 0.5 * minf(away / half, 1.0)), 2.0)


## Phase d'une patte : 0 à la pose, `duty` au lever.
func phase(pair: int, side: int) -> float:
	return fposmod(cycle - pair * _lag - (0.0 if side > 0 else _flank), 1.0)


func swing_time() -> float:
	var scale := sqrt(hip_height)
	return clampf((1.0 - duty) / maxf(frequency, 0.05), 0.16 * scale, 0.55 * scale)


func stance_time() -> float:
	return duty / maxf(frequency, 0.05)


func name() -> String:
	if pairs == 1:
		return "course" if run > 0.5 else "marche"
	if pairs == 2:
		if gallop > 0.5:
			return "galop"
		return "trot" if _lag > 0.42 else "pas"
	if _lag > 0.45:
		return "tripode"
	return "vague" if _lag < 0.25 else "intermédiaire"
