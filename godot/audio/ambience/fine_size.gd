extends RefCounted
## Les bruits fins selon la taille du corps qui écoute (`docs/son/danger-et-taille.md`). Fonctions
## pures, sans état : une masse et un genre donnent un gain et une coupure. De 15 à 20 kg, la
## taille de départ, rien ne change.
##   FineSize.of(60.0, &"insect")   Vector2(gain en dB, coupure en Hz)
##   FineSize.answer(60.0)          hauteur de ce que ce corps fait bruire (1 : inchangée)

## Le corps de départ (kg) : sans effet entre les deux.
const START_KG := Vector2(15.0, 20.0)
## L'oreille s'éloigne du sol comme la longueur du corps, masse^(1/3), et le son faiblit de 6 dB
## quand la distance double : 20/3 dB par décade de masse.
const DB_PER_DECADE := -20.0 / 3.0
## Part de cette loi pour chaque genre : ce qui vit au ras du sol la suit en entier, la goutte et la
## feuille tombent aussi à hauteur d'oreille.
const KINDS := {&"insect": 1.0, &"scratch": 1.0, &"leaf": 0.8, &"drop": 0.7}
const GAIN_DB := Vector2(-12.0, 6.0)
## Une grosse tête entend moins haut. La vraie pente (10,5 kHz pour un éléphant) ne s'entendrait pas
## sur des sons déjà sourds : elle est forcée ici, en octaves par décade de masse.
const OPEN_HZ := 16000.0
const OCTAVES := -2.3
const LOWEST_HZ := 2200.0
## Hauteur de ce que le corps fait bruire : exposant de la masse, et bornes.
const ANSWER_POWER := -0.12
const ANSWER := Vector2(0.7, 1.2)


## Une masse nulle ou négative veut dire « inconnue » : aucun effet.
static func of(mass_kg: float, kind: StringName) -> Vector2:
	var far := decades(mass_kg)
	var db := DB_PER_DECADE * far * float(KINDS.get(kind, 0.0))
	var hz := OPEN_HZ * pow(2.0, OCTAVES * maxf(far, 0.0))
	return Vector2(clampf(db, GAIN_DB.x, GAIN_DB.y), clampf(hz, LOWEST_HZ, OPEN_HZ))


static func answer(mass_kg: float) -> float:
	return clampf(pow(10.0, ANSWER_POWER * decades(mass_kg)), ANSWER.x, ANSWER.y)


## Décades de masse au-dessus (positif) ou au-dessous du corps de départ.
static func decades(mass_kg: float) -> float:
	if mass_kg <= 0.0:
		return 0.0
	return log(mass_kg / clampf(mass_kg, START_KG.x, START_KG.y)) / log(10.0)
