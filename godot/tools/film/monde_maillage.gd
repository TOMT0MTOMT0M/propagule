extends "res://tools/film/monde.gd"
## Le paysage du monde ouvert, en mouvement, dont le sol passe du rendu final à son maillage.
## Caméra, options et lignes `FILM:` : celles de `monde.gd`. En plus :
##   --maillage=lignes|fil   lignes (défaut) : arêtes des vrais triangles, colorées par finesse,
##                           découvertes par une onde qui part de sous la caméra ; fil : fil de fer
##                           du moteur, coupe franche
##   --passage=1.8,2.0       début et durée de l'onde (s)
##   --trait=1.3             largeur des arêtes (pixels)
##   --lueur=0.1             lumière propre des arêtes, pour les versants à l'ombre
##   --plantes=cache|garde   herbe et arbres disparaissent au passage de l'onde (défaut), ou restent
## À lancer comme le dit `docs/technique/cameras-et-bancs.md` : par le jeton de fenêtre et avec un
## `APPDATA` à part, jamais celui de Tom.
##
##   godot --path godot --windowed --resolution 960x540 --fixed-fps 60 \
##     --script res://tools/film/monde_maillage.gd -- --fresh --seed=1 --no-music --no-herds \
##     --at=36600,9972 --hour=0.55 --secondes=4 --passage=1.0,1.5 \
##     --cles="0:-14,-50,3.2,345,-6,55;4:-16,-57.6,3.5,345,-6,55"
##
## Le maillage du sol est une grille régulière coupée en diagonale (`open_ground.gd`, `_grid`) :
## l'arête se calcule donc dans le pixel, à partir de la place dans la dalle, du pas de SA grille et
## de la même diagonale. Ce ne sont pas des lignes posées par-dessus : elles tombent sur les bords
## des triangles dessinés. Si la grille du jeu change de pas, `GROUND_FRAGMENT` est à changer avec.
## Seules les copies en mémoire des shaders sont modifiées, une fois le monde chargé.

## Où finit l'onde (m) : au-delà des trois morceaux moyens.
const LAST := 2600.0
const FIRST := 6.0

const UNIFORMS := """
uniform vec2 film_at = vec2(0.0);
uniform float film_front = 0.0;
"""
const GROUND_UNIFORMS := """
uniform float film_width = 1.3;
uniform float film_glow = 0.1;
varying vec2 film_q;
"""
const GROUND_VERTEX := """
	film_q = open_tile.xy + VERTEX.xz;
"""
## Le pas de chaque finesse et la diagonale (de (i+1, j) à (i, j+1)) sont ceux de `_grid`.
const GROUND_FRAGMENT := """
	vec3 film_face = cross(dFdx(VERTEX), dFdy(VERTEX));
	float film_pitch = open_tile.z < 0.5 ? 0.375 : (open_tile.z < 1.5 ? 1.5 : 6.0);
	vec3 film_c = vec3(film_q, film_q.x + film_q.y) / film_pitch;
	vec3 film_step = max(sqrt(dFdx(film_c) * dFdx(film_c) + dFdy(film_c) * dFdy(film_c)), vec3(1e-6));
	float film_far = distance(world.xz, film_at);
	float film_k = film_front > 0.0 ? 1.0 - smoothstep(film_front * 0.97, film_front, film_far) : 0.0;
	if (film_k > 0.0) {
		vec3 film_px = abs(fract(film_c - 0.5) - 0.5) / film_step;
		vec3 film_edge = 1.0 - smoothstep(vec3(film_width * 0.5 - 0.5), vec3(film_width * 0.5 + 0.5), film_px);
		// Mailles plus petites que quelques pixels : la part moyenne des arêtes, pas du moiré.
		film_edge = mix(film_edge, min(film_width * film_step, vec3(0.3)), smoothstep(vec3(0.22), vec3(0.5), film_step));
		float film_line = 1.0 - (1.0 - film_edge.x) * (1.0 - film_edge.y) * (1.0 - film_edge.z);
		vec3 film_tint = open_tile.z < 0.5 ? vec3(1.0, 0.72, 0.30) : (open_tile.z < 1.5 ? vec3(0.22, 0.88, 0.78) : vec3(0.42, 0.52, 1.0));
		float film_crest = smoothstep(film_front * 0.90, film_front * 0.97, film_far);
		// La face plate du triangle, tournée vers l'œil.
		film_face = dot(film_face, film_face) > 0.0 ? normalize(film_face) : NORMAL;
		film_face *= dot(film_face, VERTEX) > 0.0 ? -1.0 : 1.0;
		vec3 film_color = mix(film_tint * 0.07 + 0.012, film_tint * 0.92, film_line);
		ALBEDO = mix(ALBEDO, mix(film_color, vec3(0.95), film_crest * 0.8), film_k);
		EMISSION = mix(EMISSION, film_tint * film_line * film_glow, film_k);
		NORMAL = normalize(mix(NORMAL, film_face, film_k));
		ROUGHNESS = mix(ROUGHNESS, 1.0, film_k);
		SPECULAR *= 1.0 - film_k;
		sun_specular = SPECULAR;
		AO = mix(AO, 1.0, film_k);
	}
"""
## Toute la touffe, tout l'arbre se réduit à un point une fois son pied dépassé : ombre comprise.
const PLANT_VERTEX := """
	if (distance(MODEL_MATRIX[3].xz, film_at) < film_front) {
		VERTEX = vec3(0.0);
	}
"""

var _skins: Array[ShaderMaterial] = []
var _state := 0
var _wave := Vector2(1.8, 2.0)
var _wire := false
var _centre := Vector2.INF


func _rules() -> Dictionary:
	var out := {
		"maillage": ["choix", "lignes", "fil"],
		"passage": ["suite", 2, 0, 600],
		"trait": ["nombre", 0.1, 20],
		"lueur": ["nombre", 0, 20],
		"plantes": ["choix", "cache", "garde"],
	}
	return out.merged(super())


func _stand(t: float, delta: float, hour: float) -> void:
	super(t, delta, hour)
	if delta <= 0.0:
		return
	# Le monde est posé : la première image de l'attente change les shaders, la troisième redit aux
	# dalles leurs réglages propres.
	_state += 1
	if _state == 1:
		_wave.x = float(str(_options.get("passage", "1.8,2.0")).get_slice(",", 0))
		_wave.y = float(str(_options.get("passage", "1.8,2.0")).get_slice(",", 1))
		_wire = str(_options.get("maillage", "lignes")) == "fil"
		if not _wire:
			_patch_all()
	elif _state == 3:
		for tile in _tiles():
			for title in ["open_tile", "open_ring"]:
				tile.node.set_instance_shader_parameter(
					title, tile.node.get_instance_shader_parameter(title)
				)
	if t < _wave.x:
		return
	if not _centre.is_finite():
		var eye: Vector3 = _world.land.walker.camera.global_position
		_centre = Vector2(eye.x, eye.z)
		_count()
		if _wire:
			root.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
			if str(_options.get("plantes", "cache")) != "garde":
				_world.land._cover.visible = false
				_world.land.woods.visible = false
	var part := clampf((t - _wave.x) / maxf(_wave.y, 0.01), 0.0, 1.0)
	for skin in _skins:
		skin.set_shader_parameter("film_at", _centre)
		skin.set_shader_parameter("film_front", FIRST * pow(LAST / FIRST, part))


func _patch_all() -> void:
	var ground: ShaderMaterial = _world.land.ground.near_material
	var done := {ground.shader: true}
	_patch(ground.shader, UNIFORMS + GROUND_UNIFORMS, GROUND_VERTEX, GROUND_FRAGMENT)
	ground.set_shader_parameter("film_width", float(_options.get("trait", "1.3")))
	ground.set_shader_parameter("film_glow", float(_options.get("lueur", "0.1")))
	_skins.append(ground)
	if str(_options.get("plantes", "cache")) == "garde":
		return
	for host: Node in [_world.land._cover, _world.land.woods]:
		if host == null:
			continue
		for node: MultiMeshInstance3D in host.find_children(
			"*", "MultiMeshInstance3D", true, false
		):
			for skin in _worn(node):
				if skin in _skins:
					continue
				_skins.append(skin)
				if not done.has(skin.shader):
					done[skin.shader] = true
					_patch(skin.shader, UNIFORMS, PLANT_VERTEX, "")
	print("FILM: maillage posé, %d matières, %d shaders" % [_skins.size(), done.size()])


## Les matières que porte un groupe de plantes.
func _worn(node: MultiMeshInstance3D) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	var found: Array[Material] = [node.material_override]
	if node.multimesh != null and node.multimesh.mesh != null:
		for i in node.multimesh.mesh.get_surface_count():
			found.append(node.multimesh.mesh.surface_get_material(i))
	for skin in found:
		while skin != null:
			if skin is ShaderMaterial and skin.shader != null:
				out.append(skin)
			skin = skin.next_pass
	return out


func _patch(shader: Shader, uniforms: String, vertex: String, fragment: String) -> void:
	var wrap: GDScript = load("res://landscape/trees/forest_skins.gd")
	var code := shader.code
	var head := RegEx.create_from_string("(?m)^render_mode[^;]*;").search(code)
	if head == null or not code.contains("void vertex()") or not code.contains("void fragment()"):
		_take.fail("shader d'une forme inattendue : " + shader.resource_path)
		return
	code = wrap._wrap(code, "void vertex()", "", vertex)
	if fragment != "":
		code = wrap._wrap(code, "void fragment()", "", fragment)
	shader.code = code.insert(head.get_end(), "\n" + uniforms)


func _tiles() -> Array:
	return _world.land.ground._wide_tiles + _world.land.ground._near_tiles


## Triangles du sol dessinables à cet instant, par finesse, jupes comprises : le chiffre vrai du
## plan.
func _count() -> void:
	var tiles := [0, 0, 0]
	var faces := [0, 0, 0]
	for tile in _tiles():
		if tile.node.visible and tile.level >= 0:
			tiles[tile.level] += 1
			faces[tile.level] += tile.node.mesh.surface_get_array_index_len(0) / 3
	print(
		(
			"FILM: MAILLES 0,375 m / 1,5 m / 6 m : dalles %s, triangles %s, total %d"
			% [tiles, faces, faces[0] + faces[1] + faces[2]]
		)
	)
