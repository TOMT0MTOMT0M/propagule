extends RefCounted
## Compteurs de temps par étape du calcul d'un corps : où part le temps d'une image. Éteints par
## défaut (`timed`), allumés par `--clock` sur les bancs ; alors chaque `mark` ferme une étape et
## `report` écrit le coût moyen par image, tous corps confondus.

static var timed := false
## Par étape : microsecondes cumulées, nombre d'appels.
static var sums := {}
static var _lap := 0


## Début d'un corps : le temps passé hors de son calcul n'est compté nulle part.
static func start() -> void:
	if timed:
		_lap = Time.get_ticks_usec()


## Ferme l'étape en cours : tout le temps écoulé depuis la marque d'avant.
static func mark(stage: StringName) -> void:
	if not timed:
		return
	var now := Time.get_ticks_usec()
	var sum: Vector2i = sums.get(stage, Vector2i.ZERO)
	sums[stage] = sum + Vector2i(now - _lap, 1)
	_lap = now


static func report(frames: int) -> void:
	var total := 0
	for stage: StringName in sums:
		total += sums[stage].x
	var names := sums.keys()
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return sums[a].x > sums[b].x)
	var shown := maxi(frames, 1)
	print("CLOCK total %.3f ms/image sur %d images" % [total * 0.001 / shown, frames])
	for stage: StringName in names:
		var sum: Vector2i = sums[stage]
		var share := 100.0 * sum.x / maxi(total, 1)
		var each := float(sum.x) / maxi(sum.y, 1)
		print(
			(
				"CLOCK %-14s %7.3f ms/image %5.1f %% %7.1f us/appel"
				% [stage, sum.x * 0.001 / shown, share, each]
			)
		)
