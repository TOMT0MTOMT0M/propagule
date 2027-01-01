## La nuit dormie du monde ouvert (spec 018, règle 81) : une image affichée joue plusieurs images de
## règles, corps, vie et bêtes ensemble, tant que tous dorment. Ce qui se lit, s'entend ou respire
## garde le temps du joueur : seules les règles et les corps des bêtes vont plus vite.
extends RefCounted

const OpenLife := preload("res://world/open_life.gd")

## Images de règles par image affichée, au plus. Une vitesse, pas une règle.
const PACE := 8

## Temps donné au rattrapage dans une image (µs) : passé ce temps, on affiche, et la nuit dure
## un peu plus au lieu de saccader. Un pas de rattrapage au moins. Variable pour la preuve.
static var budget := 20_000


## Après l'image ordinaire, de `step` secondes : les suivantes. Le premier qui se lève arrête tout.
static func hurry(world: Node3D, step: float) -> void:
	var life: OpenLife = world._life
	var from := Time.get_ticks_usec()
	for i in PACE - 1:
		if i > 0 and Time.get_ticks_usec() - from >= budget:
			return
		if life._sim == null or _is_spared(life) or not life._sim.call("leaps"):
			return
		life.drive(step)
		if world._pilot == null or world._pilot.solid:
			world._herds.part(step, life.now, world._trunks)
		world._herds.step_aside(step)
		var breath: float = world.player._breath
		# Un corps qui dort à cheval sur un bois couché le garde sous lui à chaque pas.
		if world._trunks != null:
			world._trunks.follow(world.player, step)
		world.player.advance(step)
		if world._trunks != null:
			world._trunks.rest()
		world.player._breath = breath
		life._told_until += step
		life.follow(step)
		world._herds.hushed = true
		world._herds.follow(step)
		world._herds.hushed = false


## La première mort vient d'être rattrapée : tant que la phrase attend ou s'affiche, on la lit.
static func _is_spared(life: OpenLife) -> bool:
	var next: String = life._told if life._queue.is_empty() else life._queue[-1]
	return next.ends_with(OpenLife.SPARED) or life._told.ends_with(OpenLife.SPARED)
