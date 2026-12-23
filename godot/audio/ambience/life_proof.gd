extends SceneTree
## Vie sonore de fond : exporte chaque variante, puis enregistre trois scènes de 30 s sur le maître
## (jour calme, crépuscule au bord de l'eau, jour avec un chasseur à mi-parcours). Aucun fond : seul
## l'ordonnanceur `_update_life` tourne. Sans affichage :
##   godot --headless --path godot -s res://audio/ambience/life_proof.gd -- --out=<dossier>

const Buses := preload("res://audio/sound_buses.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

## nom : [nuit 0..1, distance à l'eau (m), seconde du danger (-1 : aucun), graine]
const SCENES := {
	"scene_jour": [0.0, 60.0, -1.0, 4],
	"scene_crepuscule_eau": [0.5, 6.0, -1.0, 11],
	"scene_jour_danger": [0.0, 60.0, 15.0, 4],
}
const SECONDS := 30.0

var _recorder := AudioEffectRecord.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://life"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			folder = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(folder)
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	var world: Node = World.instantiate()
	root.add_child(world)
	# Avant la première image : aucune boucle de fond ne démarre.
	world.set_process(false)
	while not world.is_bank_ready():
		await process_frame
	for family: String in world.LIFE_WEIGHTS:
		for i in world.SHOTS[family]:
			var name := "%s_%d" % [family, i]
			Voices.render(name).save_to_wav(folder.path_join(name + ".wav"))
	for title: String in SCENES:
		await _scene(world, SCENES[title], folder, title)
	world.queue_free()
	await process_frame
	quit()


func _scene(world: Node, plan: Array, folder: String, title: String) -> void:
	seed(plan[3])
	world._trace = true
	world.set_night(plan[0])
	world.set_water_distance(plan[1])
	world.set_tension(0.0)
	world._tension = 0.0
	world._next_life = 2.0
	world._life_count = 0
	_recorder.set_recording_active(true)
	var began := Time.get_ticks_msec()
	var last := began
	var tense := false
	var before := 0
	while Time.get_ticks_msec() - began < SECONDS * 1000.0:
		await process_frame
		var now := Time.get_ticks_msec()
		if plan[2] >= 0.0 and not tense and now - began >= plan[2] * 1000.0:
			tense = true
			before = world._life_count
			world.set_tension(1.0)
		world._update_life((now - last) / 1000.0)
		last = now
	_recorder.set_recording_active(false)
	var saved := _recorder.get_recording().save_to_wav(folder.path_join(title + ".wav"))
	var after := " (avant danger %d)" % before if tense else ""
	print("VIE: %s, %d sons%s -> %s" % [title, world._life_count, after, error_string(saved)])
