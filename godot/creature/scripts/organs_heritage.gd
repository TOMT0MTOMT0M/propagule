extends "organs.gd"
## Qui porte quoi : les organes hérités de la cellule, la chasseuse et les trois héritages. Les
## outils qui les posent (brins, membranes, poches) sont dans `organs.gd`.

## Lueur d'un bulbe : une réserve de graisse n'éclaire pas, à peine une braise sous la peau.
const BULB_GLOW := 0.04
## Antennes et leurre se mesurent sur cette part d'un crâne sculpté : ce que faisait toute la tête
## des premiers corps, 52 mm pour 150 (spec 047). Une tête sans crâne compte toujours en entier.
## Un essai de `creature_mesh::families` lit ce nombre.
const ORGAN_SPAN := 0.345

# --- Héritage de la cellule ---


## Ce que la cellule a gardé de ses organites se lit sur le corps (spec 010). `genes` : la force de
## chaque famille, 1 pour la cellule de départ : battant (voile d'échine, antennes), cornue
## (branchies externes, poche de gorge), grenier (bulbes de réserve), braise (leurre lumineux).
## Un corps ailé garde le dos nu : les voiles repliées s'y couchent.
## Couleurs : `_tones` seulement (spec 023, règle 13). Au pied, la peau voisine ; la lignée se lit
## à la forme.
func grow_heritage(genes: Dictionary, data: Dictionary, plan: RefCounted) -> void:
	var u: float = plan.hip_height
	var skull: RefCounted = plan.bones[plan.head]
	var head: float = skull.length()
	var back: float = plan.bones[plan.trunk[0]].head.z
	var chest: float = plan.bones[plan.trunk[-1]].tail.z
	var winged: bool = not plan.wings.is_empty()
	_shade_only = true
	var span: float = head * (ORGAN_SPAN if data.get("sculpted", false) else 1.0)
	_antennae(data, span, genes["beater"])
	if genes["beater"] > 1.05:
		var tall: float = u * clampf(0.26 + 0.24 * (genes["beater"] - 1.0), 0.26, 0.55)
		_crest(plan, u, tall, winged)
	_gills(plan, u, genes["retort"])
	_bulbs(plan, u, back, chest, genes["garner"], winged)
	_lure(plan, u, span, genes["ember"])
	finish()


## La chasseuse porte la sienne : une échine déchirée et des antennes à braises, rouge-orangé.
func _grow_hunter(
	data: Dictionary,
	plan: RefCounted,
	u: float,
	head: float,
	back: float,
	_chest: float,
	skull: RefCounted
) -> void:
	var rear: float = plan.bones[plan.tail[0]].tail.z if not plan.tail.is_empty() else back
	_mane(rear, skull.head.z - head * 0.3, u)
	_antennae(data, head, 1.5, Color(1.0, 0.34, 0.10))


## Crins de l'échine : implantés en rangs irréguliers, de longueurs inégales, couchés vers
## l'arrière, et souples.
func _mane(rear: float, front: float, u: float) -> void:
	material(
		"mane",
		{
			"root_color": Color(0.035, 0.018, 0.016),
			"tip_color": Color(0.34, 0.10, 0.045),
			"sway": 0.07,
			"droop": 0.22,
			"give": 1.7
		}
	)
	_manes.append(_mesh["mane"]["material"])
	var line := ridge_line(rear, front, 40, u * 0.06)
	for k in line.size():
		var t := float(k) / maxi(line.size() - 1, 1)
		var envelope := pow(sin(PI * clampf(t * 0.82 + 0.09, 0.0, 1.0)), 0.8)
		# Des touffes : la longueur varie par paquets, puis de crin à crin.
		var tuft := 0.7 + 0.3 * sin(t * 23.0) * sin(t * 7.3 + 1.0)
		for j in 11:
			var seat := (
				point(line[k])
				+ Vector3(
					_random.randfn() * u * 0.035, 0.0, _random.randf_range(-0.5, 0.5) * u * 0.07
				)
			)
			var at := nearest(seat)
			var side := clampf((point(at).x - point(line[k]).x) / (u * 0.06), -1.0, 1.0)
			var long := u * 0.40 * envelope * tuft * pow(_random.randf_range(0.25, 1.0), 0.6)
			if _random.randf() < 0.07:
				long *= 1.45
			var way := Vector3(
				side * 0.35 + _random.randfn() * 0.16,
				_random.randf_range(0.65, 1.0),
				_random.randf_range(-0.95, -0.35)
			)
			var bend := Vector3(
				_random.randfn() * 0.12,
				_random.randf_range(-0.42, -0.12),
				_random.randf_range(-0.6, -0.25)
			)
			bristle("mane", at, way, bend, long, u * _random.randf_range(0.007, 0.012))


## `ember` : la braise du bout, propre aux chasseurs ; sans elle, l'antenne ne luit pas.
func _antennae(data: Dictionary, head: float, force: float, ember := Color.TRANSPARENT) -> void:
	var eyes: Array = data["eyes"]
	if eyes.is_empty():
		return
	material(
		"antenna",
		{
			"root_color": _tones["base"],
			"tip_color": _tones["light"],
			"sway": 0.12,
			"droop": 0.36,
			"glow": 2.0 if ember.a > 0.0 else 0.0,
			"glow_color": ember
		}
	)
	var long := head * clampf(1.1 + 1.5 * (force - 1.0), 0.8, 2.8)
	for eye_data: Dictionary in eyes:
		var side := signf(eye_data["center"].x)
		var r: float = eye_data["radius"]
		# Plantée derrière et au-dessus de l'œil, couchée vers la nuque : rien devant le regard.
		var i := nearest(eye_data["center"] + Vector3(-side * r * 0.3, r * 2.4, -r * 2.2))
		var way := Vector3(side * 0.75, 0.9, -0.3)
		var bend := Vector3(side * 0.35, -0.30, -0.45)
		whisker("antenna", i, way, bend, long * 0.6, head * 0.015)
		# Deux barbillons sous la joue, pendants et souples.
		for k in 2:
			var j := nearest(eye_data["center"] + Vector3(0, -r * 2.8, -r * (0.6 + k * 1.4)))
			whisker(
				"antenna",
				j,
				Vector3(side * 0.6, -0.6, -0.4),
				Vector3(0, -0.25, -0.45),
				long * 0.12,
				head * 0.008
			)


## La crête : une seule voile de peau née de l'échine, tendue entre des rayons ronds, nulle à ses
## deux bouts (anatomie-aquatique, « collées comme des cartons » ; robes-et-raccords, règle 5). Elle
## suit les os du dos, pas les cotes z : sur un cou dressé, une tranche de z sautait de la nuque au
## poitrail, et la voile tombait en feuille droite. Elle s'arrête
## au bas du cou ; un corps ailé, dont les voiles repliées couvrent le dos, n'en a qu'une basse sur
## le garrot et la nuque.
func _crest(plan: RefCounted, u: float, tall: float, winged: bool) -> void:
	const CUTS := 3
	material(
		"sail",
		{
			"root_color": _tones["base"],
			"tip_color": _tones["dark"],
			"opacity": 1.0,
			"ribs": 0.6,
			"ragged": 1.0,
			"sway": 0.10,
			"droop": 0.12
		},
		true
	)
	var trunk := PackedInt32Array(plan.trunk)
	var neck := PackedInt32Array(plan.neck)
	var chain := trunk + neck
	chain.append(plan.head)
	var body := chain_length(plan, trunk)
	var nape := chain_length(plan, neck)
	var from := body * (0.9 if winged else 0.05)
	var to := body + nape * (0.6 if winged else 0.3)
	from = clampf(from, 0.0, maxf(to - u * 0.4, 0.0))
	if winged:
		tall *= 0.6
	var rays := clampi(roundi((to - from) / (u * 0.075)) + 1, 6, 22)
	var heights := PackedFloat32Array()
	for k in rays:
		var t := float(k) / (rays - 1)
		var high := tall * pow(sin(PI * t), 0.7) * _random.randf_range(0.72, 1.1)
		heights.append(high * (0.78 if k % 3 == 1 else 1.0))
	heights[0] = 0.0
	heights[-1] = 0.0
	var line: Array[Dictionary] = []
	var ways := PackedVector3Array()
	var columns := (rays - 1) * CUTS + 1
	for k in columns:
		var t := float(k) / (columns - 1)
		var step := (to - from) / (columns - 1)
		var here := along_bones(plan, chain, lerpf(from, to, t))
		# Le sens du dos se lit sur ses deux voisins aussi : il tourne sans casser à l'articulation.
		var before := along_bones(plan, chain, lerpf(from, to, t) - step * 2.0)
		var after := along_bones(plan, chain, lerpf(from, to, t) + step * 2.0)
		var dorsal: Vector3 = here["dorsal"] * 2.0 + before["dorsal"] + after["dorsal"]
		var ahead: Vector3 = here["ahead"] * 2.0 + before["ahead"] + after["ahead"]
		dorsal = dorsal.normalized()
		var r: float = here["radius"]
		var seat := settle(here["center"] + dorsal * r * 1.25, chain, r * 2.0)
		seat["place"] = Vector3(0.0, seat["place"].y, seat["place"].z)
		line.append(seat)
		var wave := 0.07 * sin(k * 0.9)
		ways.append((dorsal * 0.9 - ahead.normalized() * 0.6 + Vector3(wave, 0, 0)).normalized())
	crest("sail", line, ways, heights, CUTS, u * 0.028)


## Branchies externes de part et d'autre du cou : trois panaches par côté, tige ronde et filaments,
## sortis d'une fente que borde un pli de peau (anatomie-aquatique, larve d'amphibien). Couleur de
## chair, sans lueur ; une poche à la gorge si la cornue a grossi.
func _gills(plan: RefCounted, u: float, force: float) -> void:
	# La tige du bas sort de la gorge, celle du haut du cou : chacune a la teinte de sa peau.
	for stalk in 3:
		material(
			"gill%d" % stalk,
			{
				"root_color": (_tones["throat"] as Color).lerp(_tones["base"], stalk * 0.5),
				"tip_color": _tones["flesh"],
				"sway": 0.12,
				"droop": 0.16,
				"moist": 0.7
			}
		)
	# Mêmes balancements que les tiges : un filament ne quitte pas la sienne.
	material(
		"fringe",
		{
			"root_color": (_tones["flesh"] as Color).darkened(0.45),
			"tip_color": _tones["flesh"],
			"sway": 0.12,
			"droop": 0.16,
			"moist": 0.8
		}
	)
	var neck: RefCounted = (
		plan.bones[plan.neck[0]] if not plan.neck.is_empty() else plan.bones[plan.trunk[-1]]
	)
	var root: Vector3 = neck.head.lerp(neck.tail, 0.75)
	var r: float = neck.radius_tail
	var held := PackedInt32Array(plan.trunk) + PackedInt32Array(plan.neck)
	held.append(plan.head)
	var long := maxf(u * clampf(0.20 + 0.34 * (force - 1.0), 0.14, 0.55), neck.radius_tail * 1.7)
	for side: float in [-1.0, 1.0]:
		for stalk in 3:
			var seat := settle(
				root + Vector3(side * r * 1.3, r * (stalk * 0.6 - 0.45), -stalk * r * 0.3),
				held,
				r * 2.5
			)
			# Vers le côté et l'arrière, puis la tige se recourbe le long du cou.
			var way := Vector3(side, stalk * 0.38 - 0.42, -0.75)
			var bend := Vector3(-side * 0.22, 0.10, -0.32)
			plume("gill%d" % stalk, "fringe", seat, way, bend, long, minf(u * 0.05, r * 0.3), 12)
		# La fente, dessous et devant les tiges ; puis la lèvre de peau qui la couvre par l'avant.
		for lip in 2:
			var guesses := PackedVector3Array()
			for k in 11:
				var t := k / 10.0
				var v := lerpf(-0.75, 2.75, t)
				var fore := r * (0.04 + 0.22 * lip + 0.12 * sin(PI * t))
				guesses.append(
					root + Vector3(side * r * 1.3, r * (v * 0.6 - 0.45), fore - v * r * 0.3)
				)
			if lip == 0:
				welt("fringe", guesses, held, r * 2.5, r * 0.10, -0.55)
			else:
				welt("gill1", guesses, held, r * 2.5, r * 0.13, -0.15)
	if force < 1.15:
		return
	var middle: Vector3 = neck.head.lerp(neck.tail, 0.5)
	sac(
		nearest(middle + Vector3.DOWN * r * 1.4),
		Vector3(r * 0.60, r * 0.58, r * 1.0) * clampf(force * 0.8, 0.9, 1.4),
		r * 0.40,
		{"skin_color": _tones["throat"], "vein_color": (_tones["flesh"] as Color).darkened(0.6)},
		0.9,
		0.09
	)


## Bulbes de réserve : le long du dos, ou bas sur les flancs quand des voiles couvrent le dos.
## Toujours portés par le tronc, couchés sur sa peau et enfoncés de presque la moitié.
func _bulbs(
	plan: RefCounted, u: float, back: float, chest: float, force: float, winged: bool
) -> void:
	var count := clampi(roundi(3.0 * force), 2, 9)
	var size := u * clampf(0.038 + 0.016 * force, 0.04, 0.08)
	var trunk := PackedInt32Array(plan.trunk)
	var line := ridge_line(back, chest - u * 0.12, count, u * 0.08)
	var body := chain_length(plan, trunk)
	for k in count if winged else line.size():
		var side := 1.0 if k % 2 == 0 else -1.0
		var i := 0
		if winged:
			var here := along_bones(plan, trunk, body * lerpf(0.12, 0.85, k / maxf(count - 1, 1)))
			var r: float = here["radius"]
			i = nearest_on(here["center"] + Vector3(side * 0.95, -0.45, 0.0) * r, trunk, r * 2.0)
		else:
			i = nearest_on(point(line[k]) + Vector3(side * u * 0.24, 0, 0), trunk, u * 0.5)
		var own := size * _random.randf_range(0.7, 1.3)
		sac(
			i,
			Vector3(own, own * 0.8, own * 1.45),
			own * 0.36,
			{
				"skin_color": _tones["base"],
				"vein_color": _tones["dark"],
				"glow": BULB_GLOW * (0.7 + 0.3 * force),
				"glow_color": _tones["glow"],
				"opacity": 0.8
			},
			0.2,
			0.08,
			true
		)


## Le leurre : une perle au bout d'une tige dressée devant le front, loin des voiles, avec ses
## filaments et sa lueur sur le sol.
func _lure(plan: RefCounted, u: float, span: float, force: float) -> void:
	var skull: RefCounted = plan.bones[plan.head]
	var head: float = skull.length()
	material(
		"stalk",
		{
			"root_color": _tones["base"],
			"tip_color": _tones["light"],
			"sway": 0.0,
			"glow": 0.8,
			"glow_color": _tones["glow"]
		}
	)
	# La tige ne traîne pas : la perle doit rester à son bout.
	_appendages.pop_back()
	material(
		"lure",
		{
			"root_color": _tones["base"],
			"tip_color": _tones["light"],
			"sway": 0.30,
			"droop": 0.55,
			"glow": 2.0,
			"glow_color": _tones["glow"]
		}
	)
	var brow: Vector3 = skull.head.lerp(skull.tail, 0.42)
	var held := PackedInt32Array([plan.head])
	var seat := settle(brow + Vector3.UP * head, held, head * 2.0)
	var i: int = seat["at"]
	var way := Vector3(0.0, 1.0, 1.05).normalized()
	var long := minf(span * clampf(1.0 + 0.5 * (force - 1.0), 0.95, 1.4), u * 0.55)
	var width := span * 0.11
	# Un pied de chair large comme deux fois la tige, qui s'y effile, puis une hampe qui se courbe.
	var bend := Vector3(0.0, -0.14, 0.08)
	var root: Vector3 = seat["place"] - seat["normal"] * width * 0.5
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var soft := PackedFloat32Array()
	for s: float in [0.0, 0.05, 0.1, 0.16, 0.24, 0.36, 0.5, 0.65, 0.8, 0.92, 1.0]:
		path.append(root + (way * s + bend * s * s) * long)
		var foot := exp(-s * 9.0)
		radii.append(width * (0.17 + 0.12 * (1.0 - s) + 0.9 * foot + 0.12 * exp((s - 1.0) * 14.0)))
		soft.append(s)
	tube("stalk", PackedInt32Array([i]), path, radii, soft, way, long, 0.0, 9)
	var tip := path[-1]
	var size := span * clampf(0.11 * force, 0.10, 0.20)
	var pearl := SphereMesh.new()
	pearl.radius = 1.0
	pearl.height = 2.0
	pearl.radial_segments = 20
	pearl.rings = 12
	var skin := ShaderMaterial.new()
	skin.shader = SAC
	skin.set_shader_parameter("skin_color", _tones["light"])
	skin.set_shader_parameter("vein_color", _tones["dark"])
	skin.set_shader_parameter("glow", 2.6 + force)
	skin.set_shader_parameter("glow_color", _tones["glow"])
	_lights.append([skin, 2.6 + force, _shade_only])
	var node := MeshInstance3D.new()
	node.mesh = pearl
	node.material_override = skin
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bone := bone_of(i)
	pin(node, bone, Transform3D(Basis(), tip))
	node.scale = Vector3(size, size, size)
	for k in 7:
		var around := TAU * k / 7.0
		var out := Vector3(cos(around) * 0.5, -0.8, sin(around) * 0.5)
		_hang("lure", i, tip, out, span * _random.randf_range(0.2, 0.42), span * 0.022)
	var lamp := OmniLight3D.new()
	lamp.light_color = _tones["glow"]
	lamp.light_energy = 0.22 * force
	lamp.omni_range = u * 3.0
	lamp.light_volumetric_fog_energy = 0.2
	pin(lamp, bone, Transform3D(Basis(), tip))
	_lights.append([lamp, lamp.light_energy, _shade_only])
	_light_up()


## Un filament pendu à un point en l'air, porté par les os du sommet `at`.
func _hang(name: String, at: int, root: Vector3, way: Vector3, length: float, width: float) -> void:
	var phase := _random.randf() * TAU
	way = way.normalized()
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var soft := PackedFloat32Array()
	for k in STEPS + 1:
		var s := float(k) / STEPS
		path.append(root + way * length * s)
		radii.append(width * 0.5 * (1.0 - 0.8 * s))
		soft.append(s)
	tube(name, PackedInt32Array([at]), path, radii, soft, way, length, phase, 4)


# --- Trois héritages ---


## `kind` : "lichen", "veil" ou "pale". `plan` : `body_plan.gd` du même corps.
func grow(kind: String, data: Dictionary, plan: RefCounted) -> void:
	var u: float = plan.hip_height
	var skull: RefCounted = plan.bones[plan.head]
	var head: float = skull.length()
	var back: float = plan.bones[plan.trunk[0]].head.z
	var chest: float = plan.bones[plan.trunk[-1]].tail.z
	var rear: float = plan.bones[plan.tail[-1]].tail.z if not plan.tail.is_empty() else back - u
	var at: Vector4 = data["mouth"]
	var mouth := [at.x, at.y, at.z]
	match kind:
		"lichen":
			_grow_lichen(plan, u, head, back, chest, mouth)
		"veil":
			_grow_veil(data, u, head, back, rear, skull)
			_grow_tail_fan(plan, u)
		"pale":
			_grow_pale(plan, u, back, chest, mouth, head)
		"hunter":
			_grow_hunter(data, plan, u, head, back, chest, skull)
	finish()


## Porteur de lichen : un jardin de frondes sur le dos, des barbillons, une poche à la gorge.
func _grow_lichen(
	plan: RefCounted, u: float, head: float, back: float, chest: float, mouth: Array
) -> void:
	material(
		"frond",
		{
			"root_color": Color(0.07, 0.09, 0.03),
			"tip_color": Color(0.34, 0.40, 0.16),
			"sway": 0.16,
			"droop": 0.55
		}
	)
	material(
		"bloom",
		{
			"root_color": Color(0.10, 0.08, 0.04),
			"tip_color": Color(0.55, 0.16, 0.10),
			"sway": 0.30,
			"glow": 1.3,
			"glow_color": Color(1.0, 0.55, 0.25)
		}
	)
	material(
		"barbel",
		{
			"root_color": Color(0.30, 0.24, 0.19),
			"tip_color": Color(0.55, 0.38, 0.30),
			"sway": 0.18,
			"droop": 0.45
		}
	)
	for i in ridge_line(back - u * 0.2, chest, 30, u * 0.06):
		for k in 3:
			var way := normal(i) + Vector3(_random.randf_range(-0.9, 0.9), 0.0, -0.7)
			var long := u * _random.randf_range(0.07, 0.24)
			if _random.randf() < 0.35:
				long *= 0.4
			strand(
				"frond",
				i,
				way,
				Vector3(1, 0, _random.randf_range(-0.6, 0.6)),
				long,
				u * 0.040,
				true
			)
		if _random.randf() < 0.22:
			strand(
				"bloom",
				i,
				normal(i) + Vector3(_random.randf_range(-0.3, 0.3), 0.4, -0.2),
				Vector3.RIGHT,
				u * _random.randf_range(0.22, 0.38),
				u * 0.010
			)
	for k in 110:
		var at := Vector3(
			_random.randf_range(-0.3, 0.3) * u, u * 3.0, _random.randf_range(back - u * 0.2, chest)
		)
		var i := nearest(at)
		strand(
			"frond",
			i,
			normal(i) + Vector3(0, 0, -0.5),
			normal(i).cross(Vector3.FORWARD),
			u * _random.randf_range(0.03, 0.08),
			u * 0.022,
			true
		)
	# Des mousses pendent de la gorge, du ventre et sous la queue : la silhouette s'effiloche.
	material(
		"moss",
		{
			"root_color": Color(0.10, 0.12, 0.06),
			"tip_color": Color(0.33, 0.37, 0.22),
			"sway": 0.10,
			"droop": 0.85
		}
	)
	var rear: float = plan.bones[plan.tail[-1]].tail.z if not plan.tail.is_empty() else back - u
	for k in 70:
		var z := _random.randf_range(lerpf(back, rear, 0.75), chest)
		var from_tail := z < back
		var side := _random.randf_range(-1.0, 1.0)
		var i := nearest(
			Vector3(side * u * (0.10 if from_tail else 0.34), u * (0.6 if from_tail else 0.45), z)
		)
		var clump := _random.randf_range(0.10, 0.30) * u
		for j in 3:
			strand(
				"moss",
				i,
				Vector3(side * 0.25, -0.8, -0.45),
				Vector3(0, 0, 1),
				clump * _random.randf_range(0.5, 1.0),
				u * 0.011
			)
	for side in [-1.0, 1.0]:
		for k in 5:
			var z: float = mouth[0] - mouth[2] * (0.15 + 0.17 * k)
			var i := nearest(Vector3(side * head * 0.14, mouth[1] - head * 0.16, z))
			strand(
				"barbel",
				i,
				Vector3(side * 0.35, -1.0, 0.25),
				Vector3.RIGHT,
				head * _random.randf_range(0.28, 0.62),
				head * 0.022
			)
	var throat: RefCounted = (
		plan.bones[plan.neck[-1]] if not plan.neck.is_empty() else plan.bones[plan.head]
	)
	var middle: Vector3 = throat.head.lerp(throat.tail, 0.55)
	var r: float = throat.radius_tail
	sac(
		nearest(middle + Vector3.DOWN * r * 1.4),
		Vector3(r * 0.56, r * 0.55, r * 1.05),
		r * 0.46,
		{
			"skin_color": Color(0.20, 0.13, 0.10),
			"vein_color": Color(0.10, 0.03, 0.03),
			"opacity": 1.0
		},
		0.9,
		0.09
	)


## Veilleur : une voile de peau sur l'échine et deux longues antennes.
func _grow_veil(
	data: Dictionary, u: float, head: float, back: float, rear: float, skull: RefCounted
) -> void:
	material(
		"sail",
		{
			"root_color": Color(0.09, 0.025, 0.05),
			"tip_color": Color(0.62, 0.20, 0.09),
			"opacity": 0.72,
			"ribs": 1.0,
			"ragged": 1.0,
			"sway": 0.12,
			"droop": 0.12,
			"glow": 0.18,
			"glow_color": Color(0.9, 0.35, 0.12)
		},
		true
	)
	material(
		"antenna",
		{
			"root_color": Color(0.10, 0.08, 0.11),
			"tip_color": Color(0.45, 0.36, 0.42),
			"sway": 0.12,
			"droop": 0.42,
			"glow": 1.6,
			"glow_color": Color(0.25, 0.95, 0.75)
		}
	)
	# Deux voiles déchirées, ouvertes en V, en lambeaux de hauteurs inégales : ni l'une ni
	# l'autre ne fait une crête régulière.
	var line := ridge_line(back + (rear - back) * 0.30, skull.head.z - head * 0.3, 30, u * 0.045)
	for side in [-1.0, 1.0]:
		var run := PackedInt32Array()
		var heights := PackedFloat32Array()
		var shift := 0.0 if side < 0.0 else 1.9
		for k in line.size():
			var t := float(k) / maxi(line.size() - 1, 1)
			var lobe := absf(sin(t * 8.5 + shift))
			var envelope := pow(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.6) * (1.0 - 0.4 * t)
			var high := (
				u * 0.78 * envelope * (0.15 + 0.85 * lobe * lobe) * (1.0 if k % 3 != 1 else 0.62)
			)
			if lobe > 0.22:
				run.append(line[k])
				heights.append(high * _random.randf_range(0.8, 1.15))
			if (lobe <= 0.22 or k == line.size() - 1) and run.size() > 1:
				sail("sail", run, heights, Vector3(side * 0.75, 1, -0.8))
			if lobe <= 0.22:
				run = PackedInt32Array()
				heights = PackedFloat32Array()
	var eyes: Array = data["eyes"]
	if eyes.is_empty():
		return
	for eye_data: Dictionary in eyes:
		var side := signf(eye_data["center"].x)
		var r: float = eye_data["radius"]
		var i := nearest(eye_data["center"] + Vector3(-side * r * 0.3, r * 1.9, -r * 0.6))
		whisker(
			"antenna",
			i,
			Vector3(side * 0.6, 0.8, -0.35),
			Vector3(side * 0.15, -0.2, -0.5),
			head * 2.6,
			head * 0.024
		)
		for k in 3:
			var j := nearest(eye_data["center"] + Vector3(0, -r * 1.6, -r * (1.0 + k)))
			whisker(
				"antenna",
				j,
				Vector3(side * 0.8, -0.5, -0.4),
				Vector3(0, -0.3, -0.4),
				head * 0.34,
				head * 0.010
			)


## Au bout de la queue, un faisceau de filaments à perles lumineuses : un leurre.
func _grow_tail_fan(plan: RefCounted, u: float) -> void:
	if plan.tail.is_empty():
		return
	material(
		"lure",
		{
			"root_color": Color(0.10, 0.05, 0.08),
			"tip_color": Color(0.55, 0.30, 0.28),
			"sway": 0.30,
			"droop": 0.30,
			"glow": 2.2,
			"glow_color": Color(0.20, 0.90, 0.75)
		}
	)
	var last: RefCounted = plan.bones[plan.tail[-1]]
	var i := nearest(last.tail)
	sac(
		i,
		Vector3(u * 0.045, u * 0.045, u * 0.085),
		0.0,
		{
			"skin_color": Color(0.20, 0.30, 0.28),
			"vein_color": Color(0.05, 0.08, 0.10),
			"glow": 2.6,
			"glow_color": Color(0.20, 0.90, 0.75)
		},
		0.3,
		0.12
	)
	for k in 14:
		var around := TAU * k / 14.0
		var way := Vector3(cos(around) * 0.55, sin(around) * 0.55 + 0.1, -1.0)
		strand(
			"lure", i, way, way.cross(Vector3.UP), u * _random.randf_range(0.22, 0.48), u * 0.009
		)


## Pâle des mares : branchies à vif, bulbes luisants sur le dos.
func _grow_pale(
	plan: RefCounted, u: float, back: float, chest: float, mouth: Array, head: float
) -> void:
	material(
		"gill",
		{
			"root_color": Color(0.24, 0.03, 0.07),
			"tip_color": Color(0.80, 0.20, 0.26),
			"sway": 0.22,
			"droop": 0.18,
			"glow": 0.55,
			"glow_color": Color(1.0, 0.30, 0.35)
		}
	)
	material(
		"feeler",
		{
			"root_color": Color(0.35, 0.27, 0.30),
			"tip_color": Color(0.70, 0.55, 0.55),
			"sway": 0.20,
			"droop": 0.35,
			"glow": 1.2,
			"glow_color": Color(0.2, 0.9, 0.8)
		}
	)
	var neck: RefCounted = (
		plan.bones[plan.neck[0]] if not plan.neck.is_empty() else plan.bones[plan.trunk[-1]]
	)
	var root: Vector3 = neck.head.lerp(neck.tail, 0.75)
	var r: float = neck.radius_tail
	var held := PackedInt32Array(plan.trunk) + PackedInt32Array(plan.neck)
	held.append(plan.head)
	for side in [-1.0, 1.0]:
		for stalk in 3:
			var seat := settle(
				root + Vector3(side * r * 1.3, r * (stalk * 0.65 - 0.35), -stalk * r * 0.35),
				held,
				r * 2.5
			)
			var way := Vector3(side, stalk * 0.55 - 0.15, -0.85)
			var bend := Vector3(-side * 0.25, 0.08, -0.25)
			var long := u * (0.70 - 0.10 * absf(stalk - 1))
			plume("gill", "gill", seat, way, bend, long, minf(u * 0.05, r * 0.3), 16)
		for k in 3:
			var z: float = mouth[0] - mouth[2] * (0.1 + 0.2 * k)
			var i := nearest(Vector3(side * head * 0.2, mouth[1] - head * 0.1, z))
			strand(
				"feeler",
				i,
				Vector3(side * 0.8, -0.7, 0.5),
				Vector3.UP,
				head * (0.55 - 0.1 * k),
				head * 0.014
			)
	var line := ridge_line(back, chest - u * 0.1, 7, u * 0.08)
	for k in line.size():
		var size := (
			u
			* (0.070 + 0.075 * sin(PI * (k + 0.6) / (line.size() + 0.2)))
			* _random.randf_range(0.8, 1.15)
		)
		var i := line[k]
		if k % 2 == 1:
			i = nearest(point(i) + Vector3(u * 0.14 * (1.0 if k % 4 == 1 else -1.0), 0, 0))
		sac(
			i,
			Vector3(size, size * 0.85, size * 1.25),
			size * 0.22,
			{
				"skin_color": Color(0.30, 0.24, 0.25),
				"vein_color": Color(0.22, 0.04, 0.09),
				"glow": 0.8,
				"glow_color": Color(0.75, 0.85, 0.30),
				"opacity": 0.86
			},
			0.25,
			0.09
		)
