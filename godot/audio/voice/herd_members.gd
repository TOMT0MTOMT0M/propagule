extends RefCounted
## Ce que `herd_voices.gd` retient des bêtes et des groupes d'une image à l'autre. Des champs typés,
## et non des dictionnaires : tout le troupeau passe ici à chaque image.

## `core_sim::herds::Posture` : celles qui font crier un groupe.
const WATCH := 1
const FLEE := 3


## Ce qu'on retient d'une bête, relu à chaque image dans sa fiche.
class Beast:
	var id := 0
	var species := 0
	var posture := 0
	var since := -INF
	var threat_at := -INF
	## Où elle était la dernière fois qu'elle avait un corps ; `here` : elle en a un à cette image.
	var at := Vector3.ZERO
	var placed := false
	var here := false
	var group: Variant = null
	## Ce que disait sa fiche : fixe-t-elle quelque chose (nul : pas dit), a-t-elle un regard.
	var wary: Variant = null
	var told := false
	## Le groupe où elle compte à cette image ; nul pour une morte.
	var crowd: Crowd
	## Le numéro qui fait sa hauteur à elle.
	var own := 0
	## Vrai tant qu'aucune posture n'a été lue.
	var fresh := true
	## Image où sa fiche a été lue, et heure où elle est sortie des fiches.
	var seen := 0
	var left := 0.0

	func _init(first: Dictionary) -> void:
		id = first["id"]
		species = int(first["species"])
		own = int(first.get("seed", id))
		posture = first["posture"]


## Un groupe : son décompte à cette image, et sa mémoire.
class Crowd:
	var key: Variant
	var seen := 0
	var size := 0
	## Bêtes en fuite ; `running` : celles d'entre elles qui ont un corps.
	var fleeing := 0
	var running := 0
	## Têtes levées.
	var watching := 0
	## Bêtes qui fixent quelque chose, si leurs fiches le disent (`minded`) ; `told` : à défaut, elles
	## disent au moins un regard.
	var wary := 0
	var minded := false
	var told := false
	var alert_armed := false
	var alert_at := -INF
	var held := 0.0
	var loose := 0.0
	var flight_armed := false
	var fled_at := -INF
	## {contact_at : heure du prochain contact}, partagé avec `_groups` ; vide avant sa première image.
	var touch := {}

	## Une image neuve : les comptes repartent de zéro, la mémoire reste.
	func restart(frame: int) -> void:
		seen = frame
		size = 0
		fleeing = 0
		running = 0
		watching = 0
		wary = 0
		minded = false
		told = false

	func add(beast: Beast) -> void:
		beast.crowd = self
		size += 1
		if beast.posture == FLEE:
			fleeing += 1
			running += int(beast.here)
		elif beast.posture == WATCH:
			watching += 1
		if beast.wary == null:
			told = told or beast.told
		else:
			minded = true
			wary += int(beast.wary)

	## Ses bêtes, dans l'ordre des fiches (`row`). Dressé au besoin : la plupart des images n'en ont
	## pas l'usage.
	func ids(row: Array[Beast]) -> Array[int]:
		var out: Array[int] = []
		for beast in row:
			if beast.crowd == self:
				out.append(beast.id)
		return out

	## Celles qui ont un corps.
	func posed(row: Array[Beast]) -> Array[int]:
		var out: Array[int] = []
		for beast in row:
			if beast.crowd == self and beast.here:
				out.append(beast.id)
		return out
