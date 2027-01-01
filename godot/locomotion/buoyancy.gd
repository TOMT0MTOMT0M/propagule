extends RefCounted
## Comment un corps flotte quand il nage en surface, tiré de sa forme seule. Une seule fonction,
## `of`, appelée par `Motor.float_with` : aucune autre formule de tirant d'eau dans le projet.
##
## Un quadrupède qui nage (cerf, chien, tapir) est presque tout entier dans l'eau : le dos à fleur,
## la croupe plus basse que le garrot, le cou relevé, la tête dehors. On cherche donc le tronc le
## plus à plat dont la tête reste dehors quand le dos affleure, puis on enfonce le corps jusque-là.

const Plan := preload("body_plan.gd")
## Part de l'épaisseur du tronc qui dépasse de l'eau, au plus haut du dos.
const BACK_OUT := 0.16
## Le corps n'est jamais noyé à moins de cela, même si la tête doit alors tremper un peu.
const LEAST_SUNK := 0.55
## Nez levé, selon que la tête est haute ou portée bas ; cou relevé au plus. Radians.
const TRIM_LOW := deg_to_rad(5.0)
const TRIM_MOST := deg_to_rad(20.0)
const NECK_MOST := deg_to_rad(55.0)
## L'axe du crâne passe au-dessus de l'eau d'autant de fois son rayon : le menton trempe, l'œil
## et la narine restent dehors. Nez et cou levés au plus, on en rabat `SKULL_DIP`.
const SKULL_OUT := 0.5
const SKULL_DIP := 0.2
const TRIES := 12
## Ce que la pose rend de l'assiette du tronc à la tête (`Rig._pose_head`).
const HEAD_SHARE := 0.6


## Tirant d'eau (m, des pieds d'un corps debout à la surface), nez levé, puis cou relevé (radians).
## `flesh` : l'épaisseur lue sur la peau, ou nul (celle des os). `rises` : faux, il nage à plat.
static func of(plan: Plan, flesh: RefCounted, rises := true) -> Vector3:
	var stand := 0.0
	for girdle in plan.girdles:
		stand += girdle.stand / plan.girdles.size()
	if plan.girdles.is_empty():
		stand = plan.hip_height
	var found := Vector3.ZERO
	for k in TRIES + 1 if rises else 1:
		var share := float(k) / TRIES
		var trim := lerpf(TRIM_LOW, TRIM_MOST, share) if rises else 0.0
		var neck := NECK_MOST * share if not plan.neck.is_empty() else 0.0
		# Hauteurs au-dessus du milieu des hanches, le corps penché.
		var back := -INF
		var belly := INF
		var tilt := Basis(Vector3.RIGHT, -trim)
		for i in plan.trunk:
			var bone := plan.bones[i]
			for end in 2:
				var at := (tilt * ((bone.tail if end else bone.head) - plan.center)).y
				var girth := _girth(plan, flesh, i, end)
				back = maxf(back, at + girth)
				belly = minf(belly, at - girth)
		var thick := back - belly
		var wanted := back - BACK_OUT * thick
		var most := _face(plan, trim, neck)
		# `sink` : hauteur de l'eau au-dessus du milieu des hanches.
		var sink := minf(wanted, most + SKULL_DIP * plan.bones[plan.head].radius_head)
		found = Vector3(stand + maxf(sink, belly + LEAST_SUNK * thick), trim, neck)
		if most >= wanted:
			break
	found.x = maxf(found.x, 0.05)
	return found


static func _girth(plan: Plan, flesh: RefCounted, bone: int, end: int) -> float:
	if flesh != null and flesh.count > bone:
		return flesh.thick[bone] + flesh.taper[bone] * end
	return plan.bones[bone].radius_tail if end else plan.bones[bone].radius_head


## Jusqu'où l'eau peut monter sans couvrir la tête, au-dessus du milieu des hanches. Un corps à mât
## regarde et respire par son mât.
static func _face(plan: Plan, trim: float, neck: float) -> float:
	var tilt := Basis(Vector3.RIGHT, -trim)
	if plan.mast >= 0:
		var mast := plan.bones[plan.mast]
		return (tilt * (mast.head.lerp(mast.tail, 0.5) - plan.center)).y
	var skull := plan.bones[plan.head]
	var root := plan.bones[plan.trunk[-1]].tail
	var nape := tilt * (root - plan.center)
	nape += Basis(Vector3.RIGHT, -neck - 0.3 * trim) * (skull.head - root)
	var snout := nape + Basis(Vector3.RIGHT, -HEAD_SHARE * trim) * (plan.muzzle - skull.head)
	return minf(nape.y - SKULL_OUT * skull.radius_head, snout.y - SKULL_OUT * skull.radius_tail)
