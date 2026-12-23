extends MultiMeshInstance2D
## Silhouettes de l'échelle suivante : floues, lentes, loin sous le plan de jeu.
## Même principe d'octaves que les particules, donc il y en a toujours une plus grande.

const RecipeAtlas := preload("res://scripts/recipe_atlas.gd")
const GIANTS := 9
## Les géants sont trop loin pour garder leur couleur : une ombre bleutée, comme en vrai.
const GIANT_PIGMENT := Color(0.95, 0.72, 0.58)
const GIANT_OCTAVES := 1.5

var _atlas: RecipeAtlas
var _recipes: Array[PackedByteArray] = []
var _seeds := PackedVector4Array()


## Après la matière des cellules, que cette couche partage.
func prepare(atlas: RecipeAtlas) -> void:
	_atlas = atlas
	material.set_shader_parameter("distant", true)
	material.set_shader_parameter("gain", 0.75)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	for i in GIANTS:
		var octave := (float(i) + rng.randf() * 0.6) / GIANTS
		_seeds.append(Vector4(rng.randf(), rng.randf(), octave, rng.randf() * TAU))
	multimesh.instance_count = GIANTS
	for i in GIANTS:
		multimesh.set_instance_color(i, Color(GIANT_PIGMENT, 12.0))


## `view` : hauteur de la vue en µm, place de la caméra, horloge.
func follow(cells: Array, source: Object, screen: Vector2, view: Array) -> void:
	if _recipes.is_empty():
		_pick(cells)
	if _recipes.is_empty():
		return
	var view_um: float = view[0]
	var camera: Vector2 = view[1]
	var clock: float = view[2]
	for i in GIANTS:
		var seeds := _seeds[i]
		var level := seeds.z - log(view_um / 100.0) / log(2.0) / GIANT_OCTAVES
		var rank := floorf(level)
		var s := level - rank
		var zoom := pow(2.0, s * GIANT_OCTAVES)
		var span := screen * 1.9 * zoom
		var drift := Vector2(sin(seeds.w), cos(seeds.w)) * clock * 0.8 - camera * 0.35
		var lattice := Vector2(seeds.x + rank * 0.37, seeds.y + rank * 0.61)
		lattice += drift * screen.y / view_um / span
		# Retiré à chaque tour de grille. Le décalage en hauteur suit le tour en largeur seul,
		# pour ne changer que hors du cadre.
		var lap_x := floorf(lattice.x)
		lattice.y += fposmod(hash(Vector3(i, rank, lap_x)) * 0.000137, 1.0)
		var roll := hash(Vector4(i, rank, lap_x, floorf(lattice.y)))
		lattice = lattice.posmod(1.0) - Vector2(0.5, 0.5)
		var luck := fposmod(roll * 0.000137, 1.0)
		var heading := fposmod(roll * 0.000911, 1.0) * TAU + 0.03 * clock
		var fade := smoothstep(0.0, 0.3, s) * (1.0 - smoothstep(0.7, 1.0, s))
		if roll % 4 == 0:
			fade = 0.0
		var size := screen.y * 0.42 * zoom * (0.65 + 0.35 * luck)
		var at := screen * 0.5 + lattice * span
		multimesh.set_instance_transform_2d(i, Transform2D(heading, Vector2.ONE * size, 0.0, at))
		var row := _atlas.row(_recipes[(roll >> 3) % _recipes.size()], source)
		var data := Color(row, fade * 0.5, fmod(clock * 0.8 + i, TAU), 0.055 + 0.02 * (i % 3))
		multimesh.set_instance_custom_data(i, data)


func _pick(cells: Array) -> void:
	var by_size := cells.duplicate()
	by_size.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return a["radius"] > b["radius"]
	)
	for cell: Dictionary in by_size:
		if not _recipes.has(cell["recipe"]) and _recipes.size() < 4:
			_recipes.append(cell["recipe"])
