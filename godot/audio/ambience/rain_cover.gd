extends RefCounted
## La pluie sur les pas : sous l'averse, un corps s'entend à `HALF` fois sa distance au sec, dans
## les deux sens (proposition de `dir-jeu`, pas encore une règle). Fonction pure : rien n'est
## retenu, rien ne sonne ici. Page : `docs/son/nuit-dehors-et-pluie.md`.
##   cover(pluie, mètres, portée, genre)   x : gain (dB) à ajouter ; y : part de la coupure gardée
##   share_of(pluie)                       part de la distance où l'on s'entend encore

## La règle, en un seul nombre : tout le reste en découle.
const HALF := 0.5
## Force de pluie (0..1) où l'effet commence, puis où il est entier.
const RAIN := Vector2(0.05, 0.6)

const OWN := &"own"
const SCUFF := &"scuff"
const THUD := &"thud"
## Perte (dB) par décade de distance : celles de `herd_steps.gd`, pour les bêtes seulement.
const FALL_DB := {SCUFF: 14.0, THUD: 10.0}
const NEAR_M := 6.0
const EDGE := 0.55
## Coupure au bout de la portée, sur celle de près (`FAR_HZ` sur `MOVE_TOP_HZ` × l'allure moyenne).
const FAR_SHARE := 0.32

## Ce que le bruit de l'averse couvre déjà à lui seul (dB, mesuré), et où il monte (force de pluie).
## La loi ne retire que ce qui manque pour faire `HALF`, ou rend ce que la pluie prend de trop.
const MASK_DB := 9.0
const MASK_RAIN := Vector2(0.25, 1.0)

# --- Bornes ---
const MOST_DB := 5.0
const LEAST_DB := -40.0
## Notre corps se fond, sans jamais devenir muet.
const OWN_LEAST_DB := -2.0
const LEAST_SHARE := 0.5


static func share_of(rain: float) -> float:
	return lerpf(1.0, HALF, smoothstep(RAIN.x, RAIN.y, rain))


static func cover(rain: float, metres: float, reach: float, kind: StringName) -> Vector2:
	var share := share_of(rain)
	if share >= 1.0:
		return Vector2(0.0, 1.0)
	var given := MASK_DB * smoothstep(MASK_RAIN.x, MASK_RAIN.y, rain)
	if kind == OWN:
		# Nos pas sont à nos pieds : ils perdent en émergence ce qu'une oreille perd à cette part de
		# la distance, en champ libre.
		return Vector2(clampf(linear_to_db(share) + given, OWN_LEAST_DB, MOST_DB), 1.0)
	var away := metres / share
	var decade: float = FALL_DB[kind]
	var gain := fall_db(away, reach, decade) - fall_db(metres, reach, decade) + given
	var far := minf(away / reach, 1.0) - minf(metres / reach, 1.0)
	return Vector2(clampf(gain, LEAST_DB, MOST_DB), maxf(pow(FAR_SHARE, far), LEAST_SHARE))


## La loi de distance de `herd_steps.gd`, recopiée : ce fichier-là lira celui-ci. La sonde vérifie
## qu'elles disent la même chose.
static func fall_db(metres: float, reach: float, per_decade: float) -> float:
	var edge := 1.0 - smoothstep(EDGE * reach, reach, metres)
	var fall := -per_decade * log(maxf(metres, NEAR_M) / NEAR_M) / log(10.0)
	return fall + linear_to_db(maxf(edge, 0.0001))
