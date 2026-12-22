shader_type spatial;
// Glace altérée : blanche à gris clair et mate en surface ; bleue seulement là où la lumière a
// traversé des mètres de glace (voir docs/references/science-du-monde.md §4.2).

// R : larges taches ; V : lignes de fente (0 sur la fente) ; B : grain et gravillons.
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tiles = 0.35;
// Hauteur du sol au pied d'une grande masse, pour l'encoche et la saleté. Très bas : ni l'une ni l'autre.
uniform float foot = -10000.0;

// Absorption de la glace pure, par mètre (rouge, vert, bleu).
const vec3 ABSORB = vec3(0.28, 0.052, 0.005);
// Albédos linéaires.
const vec3 WHITE_ICE = vec3(0.50, 0.53, 0.55);
const vec3 GREY_ICE = vec3(0.25, 0.27, 0.28);
const vec3 DIRT = vec3(0.13, 0.11, 0.085);

varying vec3 world_at;
varying vec3 world_normal;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 w = n * n;
	w *= w;
	w /= w.x + w.y + w.z;
	vec3 p = world_at * tiles;
	vec3 g = texture(grain, p.zy).rgb * w.x + texture(grain, p.xz).rgb * w.y + texture(grain, p.xy).rgb * w.z;

	// La couleur de sommet dit la forme : creux d'un bloc (0,6 à 1), tranche d'une coque (0,7),
	// envers d'une coque (0,4).
	float shade = COLOR.r;
	float inside = 1.0 - step(0.5, shade);
	float hollow = smoothstep(0.80, 0.60, shade) * smoothstep(0.65, 0.35, g.r);
	float under = smoothstep(0.1, -0.6, n.y);
	float high = world_at.y - foot + (g.r - 0.5) * 0.35;
	float notch = smoothstep(0.06, 0.18, high) * smoothstep(0.62, 0.30, high) * step(n.y, 0.7);
	// Fentes rares, fines, interrompues par le grain.
	float crack = (1.0 - smoothstep(0.0, 0.06, g.g + (g.b - 0.5) * 0.08)) * smoothstep(0.55, 0.72, g.r);

	// Trajet de la lumière dans la glace, en mètres.
	float path = max(max(inside * 6.5, hollow * 3.0), max(under * 4.5, notch * (1.0 + 2.8 * smoothstep(0.62, 0.36, g.r))));
	path = max(path, crack * 4.0);

	vec3 face = mix(WHITE_ICE, GREY_ICE, smoothstep(0.62, 0.30, g.r));
	face *= 0.86 + 0.28 * g.b;
	float low = smoothstep(0.55, 0.05, high);
	float flat_hollow = smoothstep(0.55, 0.9, n.y) * smoothstep(0.50, 0.30, g.r);
	float dirty = max(low * 0.45, flat_hollow * 0.55) * smoothstep(0.25, 0.80, g.b);
	// Gravillons épars.
	dirty = max(dirty, smoothstep(0.80, 0.90, g.b) * smoothstep(0.55, 0.35, g.r));
	face = mix(face, DIRT, dirty * (1.0 - inside));

	vec3 through = exp(-ABSORB * path);
	float deep = clamp(path / 5.0, 0.0, 1.0);
	ALBEDO = face * through * mix(1.0, 0.8, deep);
	ROUGHNESS = mix(0.55 + 0.25 * smoothstep(0.7, 0.3, g.r), 0.35, deep);
	SPECULAR = 0.35;
	BACKLIGHT = through * mix(0.10, 0.28, inside);
	EMISSION = through * inside * 0.012;

	vec2 bx = texture(bumps, p.zy).xy * 2.0 - 1.0;
	vec2 by = texture(bumps, p.xz).xy * 2.0 - 1.0;
	vec2 bz = texture(bumps, p.xy).xy * 2.0 - 1.0;
	vec3 bent = vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z;
	NORMAL = normalize((VIEW_MATRIX * vec4(n + bent * 0.55, 0.0)).xyz);
}
