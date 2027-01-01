extends RefCounted
## Le morceau arraché qui part avec la gueule (spec 054, règle 20) : une lanière épaisse, cuir d'un côté, chair de l'autre.
## Le maillage seul ; `locomotion/mouthful.gd` le tient, la matière vient de `wounds.gd` (`flap`).
##
## Il pend de l'origine vers -Y, le cuir vers +Z. UV : autour (cuir de 0 à 0,5), puis de la gueule (0) au bout libre (1).

const AROUND := 16
const ALONG := 26


## `span` : largeur et longueur, en mètres. `number` : deux morceaux de la même bête ne se ressemblent pas.
static func strip(span: Vector2, number: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = 0.11
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for j in ALONG + 1:
		var v := j / float(ALONG)
		# Pincé entre les dents, large au tiers, puis en charpie.
		var girth := minf(smoothstep(-0.25, 0.30, v), sqrt(maxf(1.0 - pow(v, 3.0), 0.0)))
		girth *= 1.0 + 0.40 * noise.get_noise_2d(j * 1.3, 50.0)
		var half := span.x * 0.5 * girth
		var thick := span.x * 0.17 * girth * (1.0 + 0.6 * noise.get_noise_2d(j * 1.2, 90.0))
		# Il ne pend pas droit, et se vrille.
		var middle := Vector3(
			span.x * 0.45 * v * noise.get_noise_2d(j * 0.9, 130.0), -span.y * v, span.x * 0.5 * v * noise.get_noise_2d(j * 0.9, 170.0)
		)
		var turn := 0.9 * v + 0.5 * noise.get_noise_2d(j * 0.5, 210.0)
		for i in AROUND + 1:
			var u := i / float(AROUND)
			var angle := TAU * u
			var lump := 1.0 + 0.28 * noise.get_noise_2d(cos(angle) * 5.0 + 300.0, sin(angle) * 5.0 + j * 1.1)
			# Le cuir est plat ; la chair, dessous, est bombée et bosselée.
			var deep := sin(angle) * thick * (0.45 if u < 0.5 else 1.35 * lump)
			tool.set_uv(Vector2(u, v))
			tool.add_vertex(middle + Vector3(cos(angle) * half * lump, 0.0, deep).rotated(Vector3.UP, turn))
	for j in ALONG:
		for i in AROUND:
			var a := j * (AROUND + 1) + i
			var b := a + AROUND + 1
			for n: int in [a, a + 1, b, a + 1, b + 1, b]:
				tool.add_index(n)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()
