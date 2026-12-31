extends SceneTree
## Force la panne « premier passage sur plusieurs fils » de GDScript 4.8 (docs/technique/gdscript-et-fils.md) sur un
## script du jeu : à chaque tour, une copie neuve du script et de ceux qu'il précharge (écrite dans user://), appelée pour la première fois par plusieurs fils ensemble.
##   godot --headless --path godot --script T:/propagule/scripts/sonde/premier-fils.gd -- --cas=arbres [--tours=200] [--fils=8] [--seul]
## Par scripts/leger-lance.py, qui dit « LANCE: crashed » s'il casse. `--seul` : témoin, un premier appel seul.
## Un cas de plus : une branche dans `_calls`, qui rend les appels à lancer ensemble (la copie neuve en premier argument).
## Rend `PREMIER: PASS`. Un script encore fautif ne rend rien : le jeu se ferme.

const FILES := {"arbres": "res://landscape/trees/tree_forms.gd"}

var _go := false
var _born := int(Time.get_unix_time_from_system())


func _init() -> void:
	var options := {"cas": "arbres", "tours": "200", "fils": "8"}
	var alone := false
	for a in OS.get_cmdline_user_args():
		if a == "--seul":
			alone = true
		elif a.begins_with("--") and "=" in a:
			options[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	var path: String = FILES[options.cas]
	for turn in int(options.tours):
		var fresh: GDScript = load(_copy(path, "user://premier/%d" % turn))
		if fresh == null or not fresh.can_instantiate():
			print("PREMIER: FAIL (script illisible)")
			quit(1)
			return
		var calls := _calls(options.cas, fresh, turn, int(options.fils))
		if alone:
			for one in calls:
				one.call()
		_go = false
		var threads: Array[Thread] = []
		for one in calls:
			var thread := Thread.new()
			thread.start(_together.bind(one))
			threads.append(thread)
		OS.delay_usec(300)
		_go = true
		for thread in threads:
			thread.wait_to_finish()
		if turn % 20 == 0:
			print("PREMIER: tour ", turn)
	print("PREMIER: PASS (%s, %s tours, %s fils)" % [options.cas, options.tours, options.fils])
	quit()


## Copie `path` et tout ce qu'il précharge en `.gd` sous `room`, et rend l'adresse de la copie.
func _copy(path: String, room: String) -> String:
	var to := room + "/" + path.trim_prefix("res://")
	if FileAccess.file_exists(to) and FileAccess.get_modified_time(to) >= _born:
		return to
	var text := FileAccess.get_file_as_string(path)
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	FileAccess.open(to, FileAccess.WRITE).store_string(text) # d'abord, contre les boucles
	var find := RegEx.create_from_string('preload\\("([^"]+\\.gd)"\\)')
	for hit in find.search_all(text):
		var used := hit.get_string(1)
		var whole := used if used.begins_with("res://") else path.get_base_dir().path_join(used).simplify_path()
		text = text.replace(hit.get_string(), 'preload("%s")' % _copy(whole, room))
	FileAccess.open(to, FileAccess.WRITE).store_string(text)
	return to


func _calls(_which: String, fresh: GDScript, turn: int, count: int) -> Array[Callable]:
	var out: Array[Callable] = []
	var species: GDScript = load("res://landscape/trees/species.gd")
	var all: Dictionary = species.get_script_constant_map().SPECIES
	var recipe: Dictionary = all[all.keys()[turn % all.size()]]
	for i in count:
		var port: String = recipe.ports[i % recipe.ports.size()]
		out.append(func() -> void: fresh.call("grow", recipe, port, 1 + i, 0))
	return out


func _together(one: Callable) -> void:
	while not _go:
		pass
	one.call()
