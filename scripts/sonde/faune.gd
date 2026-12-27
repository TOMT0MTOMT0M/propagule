extends SceneTree
## Liste sans fenêtre les espèces d'une graine du monde ouvert, et les groupes autour de lieux :
##   bash scripts/sonde/sonde.sh faune.gd -- [--seed=1] [--site=meltwater_pool]
##     [--lieux="41553,25431;39217,24395"] [--sortie=T:/un/dossier]
## `--sortie` écrit une recette par espèce et `species.json`, au format que lit
## `godot/tools/film/corps_transparence.gd` (`--dossier=`). Les numéros sont ceux de
## `faune_allures.gd` et du monde ouvert, avec les mêmes graine et lieu de naissance.
## Rend `FAUNE: PASS` ou `FAUNE: FAIL <raison>`.

## Corps de départ d'une vie sans lignée : `CreatureBody.sample(3 + FAMILY)`, `world/open_world.gd`.
## La faune est tirée face à lui, comme la graine et le lieu : si le jeu en change, changer ici.
const STARTER := 4
## Masse de ce corps (g), écrite dans `species.json`.
const STARTER_MASS := 230285
const SITES := [
	"low_streets",
	"meltwater_pool",
	"red_pit",
	"chimneys",
	"brine",
	"sunken_marsh",
	"white_lagoon",
	"iridescent_slick",
	"two_water_lake",
	"silent_ring"
]
const DIETS := ["broute", "petite proie", "chasse", "charogne", "de tout"]
const TEMPERS := ["craintive", "territoriale", "chasseuse", "sociable"]

var _options := {"seed": "1", "site": "meltwater_pool", "lieux": "", "sortie": ""}
var _ground: Object
var _sim: Object
var _known := {}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var why := _read()
	if not why.is_empty():
		_fail(why)
		return
	var world := int(_options["seed"])
	_ground = ClassDB.instantiate("WorldGround")
	_ground.configure(world)
	var since := Time.get_ticks_msec()
	while not _ground.is_ready():
		await create_timer(0.2).timeout
		if Time.get_ticks_msec() - since > 90000:
			_fail("la carte n'est pas prête")
			return
	var player: PackedByteArray = ClassDB.class_call_static("CreatureBody", "sample", STARTER)
	# Au quatrième jour : les espèces fortes ne sont plus tenues loin de la naissance.
	var country: Object = ClassDB.instantiate("CountrySim")
	country.open(world, PackedByteArray(), 4, false)
	_sim = ClassDB.instantiate("HerdSim")
	if not _sim.open(_ground, country, _options["site"], player, false, PackedByteArray()):
		_fail("pas de faune dans ce monde")
		return
	var kept := _list()
	if kept.is_empty():
		_fail("aucune espèce")
		return
	if not str(_options["sortie"]).is_empty() and not _write(world, kept):
		_fail("rien ne s'écrit dans " + str(_options["sortie"]))
		return
	for place: String in str(_options["lieux"]).split(";", false):
		_groups(place)
	print("FAUNE: PASS %d espèces" % kept.size())
	quit()


## Range les options ; rend ce qui cloche, ou rien.
func _read() -> String:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		if not argument.begins_with("--") or parts.size() < 2 or not _options.has(parts[0]):
			return "option fausse : " + argument
		_options[parts[0]] = parts[1]
	if not str(_options["seed"]).is_valid_int():
		return "--seed attend un entier"
	if not _options["site"] in SITES:
		return "--site au choix : " + ", ".join(PackedStringArray(SITES))
	for place: String in str(_options["lieux"]).split(";", false):
		var at := place.split(",")
		if at.size() != 2 or not at[0].is_valid_float() or not at[1].is_valid_float():
			return "--lieux attend des « est,sud » séparés par des points-virgules : " + place
	return ""


func _fail(why: String) -> void:
	print("FAUNE: FAIL ", why)
	quit(1)


## Dit chaque espèce et rend sa fiche, `recipe` en octets.
func _list() -> Array:
	var out := []
	for n in int(_sim.species_count()):
		var e: Dictionary = _sim.body(n)
		if e.is_empty():
			continue
		_known[n] = e
		_sim.embody(n)
		var body := (
			"%s | %s | %d pattes, %d voiles | %.0f kg | %s"
			% [e.habitat, e.stature, e.legs, e.veils, e.mass_g / 1000.0, e.cover]
		)
		var nature := "%s | %s | écart %d" % [DIETS[e.diet], TEMPERS[e.temperament], e.gap]
		var hide := "fond %s motif %s %s" % [e.hide.base, e.hide.accent, e.hide.motif]
		print("ESPECE %d | %s | %s | %s brillance %d" % [n, body, nature, hide, e.hide.gloss_pm])
		var row := e.duplicate(true)
		row["number"] = n
		out.append(row)
	return out


func _write(world: int, kept: Array) -> bool:
	var folder := str(_options["sortie"])
	DirAccess.make_dir_recursive_absolute(folder)
	for row: Dictionary in kept:
		var path := "%02d.recipe" % row["number"]
		var file := FileAccess.open(folder.path_join(path), FileAccess.WRITE)
		if file == null or not file.store_buffer(row["recipe"]):
			return false
		row["recipe"] = path
	var told := {"world_seed": world, "player": {"mass_g": STARTER_MASS}, "species": kept}
	var sheet := FileAccess.open(folder.path_join("species.json"), FileAccess.WRITE)
	return sheet != null and sheet.store_string(JSON.stringify(told))


## Les groupes que la simulation fait venir autour de ce lieu.
func _groups(place: String) -> void:
	var p := place.split_floats(",")
	var at := Vector2i(int(p[0] * 1000.0), int(p[1] * 1000.0))
	_sim.arrive()
	var seen := {}
	for k in 90:
		for order: Dictionary in _sim.step(0.02, at, 0.0, true, false):
			if not seen.has(order.group):
				seen[order.group] = {"species": order.species, "at": {}}
			if not seen[order.group]["at"].has(order.id):
				seen[order.group]["at"][order.id] = order.at
	var biomes: Variant = _ground.heard(at.x, at.y).get("biomes")
	print("LIEU %s, altitude %.1f m, milieux %s" % [place, _height(Vector2(p[0], p[1])), biomes])
	for group: int in seen:
		var beasts: Dictionary = seen[group]["at"]
		var sum := Vector2.ZERO
		for b: Vector2i in beasts.values():
			sum += Vector2(b) / 1000.0
		var mid := sum / beasts.size()
		var e: Dictionary = _known[seen[group]["species"]]
		var lean := 0.0
		for d: Vector2 in [Vector2(20, 0), Vector2(-20, 0), Vector2(0, 20), Vector2(0, -20)]:
			lean = maxf(lean, absf(_height(mid + d) - _height(mid)) / 0.2)
		var kind := "%s, %s, %.0f kg" % [e.stature, TEMPERS[e.temperament], e.mass_g / 1000.0]
		print(
			(
				"  GROUPE %d ×%d espèce %d (%s) à %.0f,%.0f, pente %.0f %% sur 20 m"
				% [group, beasts.size(), seen[group]["species"], kind, mid.x, mid.y, lean]
			)
		)


func _height(at: Vector2) -> float:
	return _ground.height_mm(int(at.x * 1000.0), int(at.y * 1000.0)) / 1000.0
