extends SceneTree
## `Creature.is_grown`, demandé de plusieurs endroits : une fois vrai, il le reste. Sans affichage :
##   godot --headless --path godot --script res://locomotion/skin_grown_proof.gd
## Rend « SKIN GROWN: PASS » ou « FAIL » ; `headless-check.sh` le lance. Trois lignes « ERROR: » sont
## attendues, celles du corps raté : sa peau vide, sa pose refusée, sa mauvaise recette.

## Dix minutes : seule, une peau prend quelques secondes ; en priorité basse à côté des essais Rust d'une
## ronde, plus d'une minute (01/01/2027). Ce qui est jugé est qu'elle arrive, pas en combien de temps.
const PATIENCE := 600_000

var _faults := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# Chargés ici : à la lecture de ce script, le pont n'est pas encore là.
	var creature: GDScript = load("res://locomotion/creature.gd")
	var looks: GDScript = load("res://creature/scripts/skin_presets.gd")
	var recipe: PackedByteArray = ClassDB.class_call_static(&"CreatureBody", &"sample", 4)
	var body: Node3D = creature.new()
	body.grow(recipe, looks.walker(4))
	_check("a skin in the making is not grown", not body.is_grown())
	_check("a skin comes", await _comes(body))
	_check("a second asker hears the same", body.is_grown() and body.is_grown())
	_check("the skin is there", not body._taken.is_empty())
	root.add_child(body)
	body.setup(Vector2.ZERO, 0.0)
	_check("once set, still grown", body.is_grown())
	_check("and dressed", not body.has_failed and body._skin != null)
	body.queue_free()

	var failed: Node3D = _failing(creature).new()
	failed.grow(recipe, looks.walker(4))
	_check("an empty skin does not hold the loading", await _comes(failed))
	_check("a second asker is not held either", failed.is_grown() and failed.is_grown())
	_check("but it is told apart", failed.has_failed)
	root.add_child(failed)
	failed.setup(Vector2.ZERO, 0.0)
	_check("set all the same, it stays bare", failed._skin == null)
	# Une recette jamais demandée ici : sa peau n'est pas déjà en réserve.
	var other: PackedByteArray = ClassDB.class_call_static(&"CreatureBody", &"sample", 5)
	_check("grown again", failed.grow(other, looks.walker(5)))
	_check("the answer starts over", not failed.has_failed and not failed.is_grown())
	_check("a damaged recipe is refused", not failed.grow(PackedByteArray(), looks.walker(5)))
	_check("and nobody waits for it", failed.is_grown() and failed.has_failed)
	failed.queue_free()
	await process_frame
	print("SKIN GROWN: %s" % ("PASS" if _faults == 0 else "FAIL (%d)" % _faults))
	quit()


func _comes(body: Node3D) -> bool:
	var from := Time.get_ticks_msec()
	while not body.is_grown():
		if Time.get_ticks_msec() - from > PATIENCE:
			return false
		await process_frame
	print("  skin answered after %d ms" % (Time.get_ticks_msec() - from))
	return true


## Un corps dont la peau revient toujours vide.
func _failing(creature: GDScript) -> GDScript:
	var made := GDScript.new()
	made.source_code = (
		'extends "%s"\n\n\nfunc _skin_made() -> Dictionary:\n\tsuper()\n\treturn {}\n'
		% creature.resource_path
	)
	made.reload()
	return made


func _check(what: String, good: bool) -> void:
	if not good:
		_faults += 1
	print("  %s  %s" % ["ok " if good else "FAUX", what])
