extends SceneTree
## Preuve sans fenêtre : l'encre du HUD ne clignote pas quand le fond oscille autour du seuil.
##
##   godot --headless --path godot --script res://ui/ink_memory_proof.gd
##
## Suites de fonds lues cinq fois par seconde ; bascules comptées avec et sans mémoire. Vérifie
## aussi que chaque verre et chaque encre du HUD reçoit le choix, et que les seuils écrits dans les
## deux shaders sont ceux du script. Rend `INK-MEMORY: PASS`. Ne prouve ni les shaders ni la
## relecture sur la carte graphique : `ui/ink_proof.tscn` le fait, avec une fenêtre.

const Hud := preload("res://shore/shore_hud.gd")
const InkMemory := preload("res://ui/ink_memory.gd")
const Membrane := preload("res://ui/membrane.gd")
## Deux minutes de lectures.
const READS := 600

var _failed := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var random := RandomNumberGenerator.new()
	random.seed = 7
	# Nom, milieu, amplitude, période (s), bruit, bascules permises.
	var swings := [
		["vagues au seuil", 0.50, 0.05, 2.4, 0.005, 0],
		["bruit au seuil", 0.50, 0.0, 1.0, 0.05, 0],
		["seuil bas", 0.44, 0.04, 3.1, 0.01, 1],
		["seuil haut", 0.56, 0.04, 3.1, 0.01, 1],
		["sous la surface", 0.33, 0.04, 2.0, 0.01, 0],
	]
	for swing: Array in swings:
		for start: float in [0.2, 0.8]:
			var seen: Array[float] = [start, start]
			for i in READS:
				var wave: float = swing[2] * sin(TAU * i * InkMemory.EVERY / swing[3])
				seen.append(swing[1] + wave + swing[4] * random.randf_range(-1.0, 1.0))
			# Partie de l'autre côté, elle a droit à une bascule pour rejoindre le bon.
			var allowed: int = maxi(swing[5], 1 if swing[1] < InkMemory.LOW else 0)
			_count("%s, depuis %.1f" % [swing[0], start], seen, allowed)
	_check_flash()
	_check_crossing()
	_check_shaders()
	await _check_hud()
	print("INK-MEMORY: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(1 if _failed > 0 else 0)


func _count(title: String, lumas: Array[float], allowed: int) -> void:
	var memory := InkMemory.new()
	var turns := [0]
	memory.turned.connect(func(_night: float) -> void: turns[0] += 1)
	var bare := 0
	var was := lumas[0] <= InkMemory.MIDDLE
	for luma in lumas:
		memory.see(luma)
		var now := luma <= InkMemory.MIDDLE
		bare += int(now != was)
		was = now
	memory.free()
	# Le premier choix n'est pas une bascule.
	var made: int = turns[0] - 1
	_check(made <= allowed, "%s : %d bascule(s), %d sans mémoire" % [title, made, bare])


## Un éclat d'une seule lecture ne compte pas ; un vrai changement bascule en deux lectures.
func _check_flash() -> void:
	var memory := InkMemory.new()
	for luma: float in [0.3, 0.3, 0.9, 0.3]:
		memory.see(luma)
	_check(memory.night == 1.0, "un éclat isolé ne bascule pas")
	memory.see(0.9)
	memory.see(0.9)
	_check(memory.night == 0.0, "un fond clair bascule en deux lectures")
	memory.free()


## Sortir de l'eau, puis y rentrer : une bascule à chaque passage, pas plus.
func _check_crossing() -> void:
	var seen: Array[float] = []
	for luma: float in [0.33, 0.32, 0.34, 0.33, 0.47, 0.54, 0.55, 0.58, 0.59, 0.54, 0.52, 0.5]:
		seen.append(luma)
	for luma: float in [0.33, 0.34, 0.33, 0.35]:
		seen.append(luma)
	_count("sortie de l'eau et retour", seen, 2)


func _check_shaders() -> void:
	for shader: Shader in [Membrane.GLASS, Membrane.INK_SHADER]:
		var title := shader.resource_path.get_file()
		_check(
			shader.code.contains("const float TURN = %.2f;" % InkMemory.MIDDLE), title + " : TURN"
		)
		_check(shader.code.contains("uniform float held = -1.0;"), title + " : held")


func _check_hud() -> void:
	var hud := Hud.new()
	root.add_child(hud)
	hud.size = Vector2(1920.0, 1080.0)
	await process_frame
	await process_frame
	_check(hud._memory.night == -1.0, "sans carte graphique, le shader décide seul")
	var spot: Vector2 = hud._memory._spot
	var gauge: Control = hud._gauges[&"breath"]
	var glass := Rect2(Vector2(Hud.MARGIN, 0.0), Vector2(hud._column.size.x, 1.0))
	_check(
		gauge != null and spot.x - InkMemory.SIDE * 0.5 > glass.end.x + 54.0, "relu hors du verre"
	)
	for wanted: float in [1.0, 0.0]:
		for i in InkMemory.SURE:
			hud._memory.see(0.2 if wanted > 0.0 else 0.8)
		var bodies: Array = [hud._body, hud._glass, hud._alerts._body, hud._prompt._body]
		var held := bodies.all(
			func(body: Node2D) -> bool:
				return (
					body.material.get_shader_parameter("held") == wanted
					and body._ink.get_shader_parameter("held") == wanted
				)
		)
		_check(held, "tout le HUD reçoit l'encre %s" % ("claire" if wanted > 0.0 else "sombre"))
	hud.free()


func _check(good: bool, title: String) -> void:
	_failed += int(not good)
	print("INK-MEMORY %s: %s" % ["ok" if good else "RATE", title])
