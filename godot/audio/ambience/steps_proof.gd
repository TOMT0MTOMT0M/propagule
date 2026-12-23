extends SceneTree
## Garde-fous des sons de mouvement : enregistre le maître pendant des cas durs (patte qui
## tressaute, sprint, petit corps), pour chiffrer crête et part des aigus. Sans affichage :
##   godot --headless --path godot -s res://audio/ambience/steps_proof.gd -- --out=<dossier>
## `--keyed` : les appels donnent la patte et la vitesse d'impact ; `--spots` : le point de pose.

const Buses := preload("res://audio/sound_buses.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")

## nom : [surface, masse en kg, pas par seconde, pattes, vitesse d'impact en m/s]
const TAKES := {
	"tressaute": ["herbe", 18.0, 20.0, 1, 0.08],
	"tressaute_pierre": ["pierre", 18.0, 12.0, 1, 0.08],
	"marche": ["herbe", 18.0, 4.0, 4, 1.2],
	"sprint": ["pierre", 18.0, 14.0, 4, 3.0],
	"petit_corps": ["sable", 0.3, 9.0, 4, 1.0],
	"meute": ["boue", 40.0, 30.0, 12, 2.0],
	"sol_herbe": ["herbe", 18.0, 2.5, 4, 1.2],
	"sol_galets": ["galets", 18.0, 2.5, 4, 1.2],
	"sol_boue": ["boue", 18.0, 2.5, 4, 1.2],
	"sol_neige": ["neige", 18.0, 2.5, 4, 1.2],
	"sol_roche": ["roche", 18.0, 2.5, 4, 1.2],
	"sol_eau": ["eau", 18.0, 2.5, 4, 1.2],
}
const SECONDS := 4.0

var _recorder := AudioEffectRecord.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var folder: String = options.get("out", "user://steps")
	var keyed := options.has("keyed")
	var spots := options.has("spots")
	DirAccess.make_dir_recursive_absolute(folder)
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	var world: Node = World.instantiate()
	root.add_child(world)
	while not world.is_bank_ready():
		await process_frame
	# Aucun fond : seuls les pas s'entendent.
	world.set_process(false)
	await create_timer(1.0).timeout
	for take: String in TAKES:
		var plan: Array = TAKES[take]
		_recorder.set_recording_active(true)
		var began := Time.get_ticks_msec()
		var sent := 0
		while Time.get_ticks_msec() - began < SECONDS * 1000.0:
			await process_frame
			var due := int((Time.get_ticks_msec() - began) / 1000.0 * plan[2])
			while sent < due:
				if spots:
					# Le tressautement repose la patte à deux centimètres près ; un vrai pas avance.
					var jitter: bool = take.begins_with("tressaute")
					var at := Vector3(randf() * 0.02 if jitter else sent * 0.3, 0.0, 0.0)
					world.footstep(plan[0], plan[1], -1.0, -1, at)
				elif keyed:
					world.footstep(plan[0], plan[1], plan[4], 100 + sent % int(plan[3]))
				else:
					world.footstep(plan[0], plan[1])
				sent += 1
		await create_timer(1.0).timeout
		_recorder.set_recording_active(false)
		var path := folder.path_join(take + ".wav")
		var saved := _recorder.get_recording().save_to_wav(path)
		print("STEPS: %s, %d pas demandés -> %s" % [take, sent, error_string(saved)])
	world.queue_free()
	await process_frame
	quit()
