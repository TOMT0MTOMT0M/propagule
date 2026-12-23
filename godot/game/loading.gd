extends Node
## Chargements du jeu : lectures demandées en avance, et construction derrière le rideau
## « Membrane » (`BakeLoader` + `ui/loading_veil.gd`).

const LoadingVeil := preload("res://ui/loading_veil.gd")
## Dessiné bien après un chargement, donc chauffé derrière le rideau qui le précède.
const LATER := {&"water": preload("res://game/ebb.gdshader")}
## Un rideau montré reste au moins ce temps : sinon il clignote et le conseil ne se lit pas.
const VEIL_SECONDS := 0.8
## Images dessinées sous le rideau avant de le rendre : la première compile ce que `build` vient
## d'ajouter (l'affichage de la rive), et cela se voyait comme un à-coup.
const SETTLE_FRAMES := 2

## Fondu au noir du jeu : retiré dès que le rideau couvre.
var _black: ColorRect
## Le rideau en cours, pour l'avancée de ce que `build` construit.
var _veil: LoadingVeil
## Lectures demandées en avance, pas encore reprises.
var _ahead := {}
## Ressources tenues le temps de construire ce qui en a besoin.
var _held: Array[Resource] = []
## Chauffe des toiles à shader, gardée pour la session : une matière libérée perd son pipeline.
var _warmup: ShaderWarmup


func _init(black: ColorRect) -> void:
	_black = black


func _exit_tree() -> void:
	# Aucune lecture ne reste en l'air à la fermeture.
	for path: String in _ahead:
		ResourceLoader.load_threaded_get(path)
	_ahead.clear()


## Demande une lecture en fil, bien avant d'en avoir besoin.
func prefetch(path: String) -> void:
	if _ahead.has(path) or ResourceLoader.has_cached(path):
		return
	if ResourceLoader.load_threaded_request(path) == OK:
		_ahead[path] = true


## Derrière le rideau : lit `paths`, puis appelle `build`, qui peut attendre. Rend le rideau,
## encore baissé : à l'appelant de le lever.
func behind(paths: Array, id: StringName, words: String, build: Callable) -> LoadingVeil:
	var veil := LoadingVeil.new()
	_veil = veil
	add_child(veil)
	veil.set_label(words)
	var since := Time.get_ticks_msec()
	await veil.drop()
	_black.color.a = 0.0
	var loader := BakeLoader.new()
	add_child(loader)
	veil.bind(loader)
	for path: String in paths:
		loader.add_step(StringName(path), words, 3.0, _fetch.bind(path))
	loader.add_step(StringName("hold." + id), words, 0.2, _linger.bind(since))
	if LATER.has(id):
		loader.add_step(StringName("warm." + id), words, 0.1, _warm_canvas.bind(LATER[id]))
	loader.add_step(StringName("build." + id), words, 2.0, build)
	await loader.run()
	loader.queue_free()
	_held.clear()
	for _frame in SETTLE_FRAMES:
		await get_tree().process_frame
	return veil


## Compile sous le rideau un shader de toile qui servira plus tard, une fois par session.
func _warm_canvas(_step: BakeStep, shader: Shader) -> void:
	if _warmup != null or DisplayServer.get_name() == "headless":
		return
	_warmup = ShaderWarmup.new()
	add_child(_warmup)
	var paint := ShaderMaterial.new()
	paint.shader = shader
	_warmup.add_canvas(paint)
	await _warmup.run()


## Avancée d'une construction qui a son propre chargeur (la rive). La barre ne recule pas.
func report(ratio: float, words: String) -> void:
	if not is_instance_valid(_veil):
		return
	_veil.set_label(words)
	_veil.set_ratio(maxf(ratio, _veil._goal))


## Étape du chargeur : attend la lecture, demandée ici si elle ne l'était pas déjà.
func _fetch(step: BakeStep, path: String) -> void:
	prefetch(path)
	if not _ahead.has(path):
		return
	step.set_total(100)
	var shown := 0
	var parts: Array = []
	while (
		ResourceLoader.load_threaded_get_status(path, parts)
		== ResourceLoader.THREAD_LOAD_IN_PROGRESS
	):
		var percent := int(float(parts[0]) * 100.0)
		step.advance(percent - shown)
		shown = maxi(shown, percent)
		await get_tree().process_frame
	_ahead.erase(path)
	var found := ResourceLoader.load_threaded_get(path)
	if found == null:
		step.fail("load failed: " + path)
		return
	_held.append(found)


func _linger(since: int) -> void:
	var left := VEIL_SECONDS - (Time.get_ticks_msec() - since) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left).timeout
