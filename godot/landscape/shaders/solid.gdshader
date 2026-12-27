shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Roche, béton, acier et écorce : matière projetée sur trois axes en repère d'objet,
// puis coulures, mousse et terre selon l'orientation et la hauteur au-dessus du sol.

#include "ground.gdshaderinc"
#include "tiling.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int layer = 2;
uniform float tiles = 0.55;
uniform float moss = 0.6;
uniform float stains = 0.0;
uniform int imprint = 0; // 1 et 3 : barres disparues (dalle, mur), 2 : profilé disparu
uniform float facets = 0.0; // cassures à arêtes vives
uniform float bury = 0.35;
uniform float relief = 0.8;
uniform vec3 tint = vec3(1.0);
uniform vec3 glow = vec3(0.0); // lueur des cassures (lieu irradié)

varying vec3 local_pos;
varying vec3 raw;
varying vec3 local_n;
varying vec3 world;
varying vec3 world_n;
varying float seed;

#include "cloud_light.gdshaderinc"

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.317, 0.771)));
	local_pos = VERTEX * s + seed * 7.0;
	local_n = NORMAL;
	raw = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL / s, 0.0)).xyz);
}

vec4 tri(sampler2DArray tex, float index, vec3 p, vec3 w) {
	return texture(tex, vec3(p.zy, index)) * w.x + texture(tex, vec3(p.xz, index)) * w.y + texture(tex, vec3(p.xy, index)) * w.z;
}

// Fixe et quelconque : les grandes variations ne suivent pas la grille de la matière.
const mat2 ASKEW = mat2(vec2(0.829, 0.559), vec2(-0.559, 0.829));

// Au-delà des hexagones : deux prises au hasard (`pair`), ou une seule (écorce, mousse, profil bas).
Skin beyond(float index, vec2 uv, vec2 dx, vec2 dy, float spin, bool pair) {
	if (pair) {
		return far_pair(layers, layer_detail, index, uv, dx, dy, spin, 0.45);
	}
	return skin_at(layers, layer_detail, index, uv, dx, dy, mat2(1.0));
}

// Une face vue à plat : pavage par hexagones près (`hex` à 1), `beyond` au-delà.
Skin face_skin(float index, vec2 uv, vec2 dx, vec2 dy, float hex, float spin, bool pair) {
	if (hex <= 0.0) {
		return beyond(index, uv, dx, dy, spin, pair);
	}
	Skin near_skin = hex_skin(layers, layer_detail, index, uv, dx, dy, spin);
	if (hex >= 1.0) {
		return near_skin;
	}
	Skin far_skin = beyond(index, uv, dx, dy, spin, pair);
	return skin_mix(far_skin, near_skin, far_skin, vec3(1.0 - hex, hex, 0.0));
}

// Trois axes départagés par la hauteur : une face mange l'autre pierre à pierre, sans voile.
// La pente de la normale revient en repère d'objet, axe par axe. Un axe presque nul n'est pas lu.
Skin tri_skin(float index, vec3 p, vec3 px, vec3 py, vec3 w, float hex, bool pair, out vec3 bump) {
	Skin none = Skin(vec3(0.0), 0.0, vec2(0.0), 0.0, 0.0);
	Skin sx = none;
	Skin sy = none;
	Skin sz = none;
	w *= step(vec3(0.03), w);
	if (w.x > 0.0) {
		sx = face_skin(index, p.zy, px.zy, py.zy, hex, 0.12, pair);
	}
	if (w.y > 0.0) {
		sy = face_skin(index, p.xz, px.xz, py.xz, hex, 1.0, pair);
	}
	if (w.z > 0.0) {
		sz = face_skin(index, p.xy, px.xy, py.xy, hex, 0.12, pair);
	}
	vec3 k = height_mix(vec3(sx.h, sy.h, sz.h), w) * step(vec3(0.00001), w);
	k /= k.x + k.y + k.z;
	bump = vec3(0.0, sx.tilt.y, sx.tilt.x) * k.x + vec3(sy.tilt.x, 0.0, sy.tilt.y) * k.y + vec3(sz.tilt.x, sz.tilt.y, 0.0) * k.z;
	return skin_mix(sx, sy, sz, k);
}

// L'acier a disparu : il reste sa forme en creux et la rouille bue par le béton autour.
float steel_gone(vec3 q) {
	if (imprint == 2) {
		q.y -= 0.16;
		vec2 web = abs(q.zy) - vec2(0.03, 0.20);
		vec2 lip = abs(vec2(q.z, abs(q.y) - 0.20)) - vec2(0.13, 0.03);
		return min(length(max(web, 0.0)), length(max(lip, 0.0)));
	}
	vec2 bar = imprint == 1 ? vec2(abs(fract(q.x / 0.42) - 0.5) * 0.42, q.y) : vec2(abs(fract(q.x / 0.46) - 0.5) * 0.46, q.z);
	float other = imprint == 1 ? length(vec2(abs(fract(q.z / 0.42) - 0.5) * 0.42, q.y - 0.02)) : length(vec2(abs(fract(q.y / 0.50) - 0.5) * 0.50, q.z - 0.02));
	return min(length(bar), other) - 0.014;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 w = pow(abs(normalize(local_n)), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = local_pos * tiles;
	float dist = length(VERTEX);
	// L'écorce a un fil : la paver le casserait.
	float hex = hex_tiling && layer != 7 ? 1.0 - smoothstep(30.0, 42.0, dist) : 0.0;
	vec3 body_bump;
	Skin body = tri_skin(float(layer), p, dFdx(p), dFdy(p), w, hex, hex_tiling && layer != 7, body_bump);
	// La grande variation : tournée hors de la grille de la matière et tordue par un bruit. L'écorce
	// garde son fil.
	vec3 q = p * 0.23 + 0.4;
	float wide;
	if (layer == 7) {
		wide = tri(layers, float(layer), q, w).a;
	} else {
		q += (vec3(tone_noise(p.yz * 0.17), tone_noise(p.zx * 0.17 + 7.0), tone_noise(p.xy * 0.17 + 13.0)) - 0.5) * 0.7;
		wide = texture(layers, vec3(ASKEW * q.zy, float(layer))).a * w.x
				+ texture(layers, vec3(ASKEW * q.xz + 0.37, float(layer))).a * w.y
				+ texture(layers, vec3(ASKEW * q.xy + 0.71, float(layer))).a * w.z;
	}
	vec3 color = body.color * mix(0.72, 1.3, wide);
	// Grandes plaques de teinte, en repère du monde : deux blocs voisins ne sont pas jumeaux.
	float blot = tone_noise(world.xz * 0.55 + world.y * vec2(0.41, -0.37) + 3.0);
	color *= mix(vec3(0.78, 0.82, 0.88), vec3(1.20, 1.10, 0.94), smoothstep(0.25, 0.75, blot));
	float rough = body.rough;
	float cavity = COLOR.r;
	vec3 n = normalize(world_n);

	// Coulures : bandes verticales sombres sous les arêtes, traînées de rouille.
	float vertical = 1.0 - abs(n.y);
	if (stains > 0.0) {
		float streak = texture(layers, vec3(world.x * 0.55 + world.z * 0.55, world.y * 0.045, 2.0)).a;
		color *= 1.0 - stains * vertical * smoothstep(0.42, 0.75, streak) * 0.65;
	}
	if (imprint > 0) {
		float d = max(steel_gone(raw), 0.0);
		// Auréole irrégulière, plus longue vers le bas : l'eau a entraîné la rouille.
		float soak = texture(layers, vec3(raw.xy * 0.8 + raw.z * 0.6, 6.0)).a;
		float drip = imprint == 1 ? 0.0 : max(steel_gone(raw + vec3(0.0, 0.10 + 0.22 * soak, 0.0)), 0.0);
		float rust = smoothstep(0.085, 0.0, d + (soak - 0.5) * 0.07);
		rust = max(rust, 0.55 * smoothstep(0.09, 0.0, drip + (soak - 0.5) * 0.09) * vertical);
		vec3 iron = mix(vec3(0.085, 0.034, 0.018), vec3(0.34, 0.135, 0.045), clamp(soak * 1.2 + smoothstep(0.0, 0.05, d) * 0.4 - 0.2, 0.0, 1.0));
		color = mix(color, iron * (0.7 + 0.6 * body.h), rust * 0.88);
		rough = mix(rough, 0.95, rust);
	}
	color *= mix(0.45, 1.0, cavity);
	if (layer == 2 || layer == 5) {
		color *= site_stone;
	}
	color *= tint;

	vec4 ma = texture(map_a, map_uv(world.xz));
	float above = world.y - ma.x;
	// Mousse : sur les replats, dans les creux et au pied ; projetée sur trois axes, sans étirement.
	vec3 wm = pow(abs(n), vec3(4.0));
	wm /= wm.x + wm.y + wm.z;
	vec3 moss_at = world * 0.9;
	vec3 moss_bump;
	vec3 moss_dx = dFdx(moss_at);
	vec3 moss_dy = dFdy(moss_at);
	Skin moss_skin = Skin(vec3(0.0), 0.0, vec2(0.0), 0.0, 0.0);
	moss_bump = vec3(0.0);
	float patchy = texture(layers, vec3(ASKEW * (world.xz * 0.11 + world.y * 0.07) + seed, 0.0)).a;
	float foot = smoothstep(0.45, 0.0, above);
	float grow = smoothstep(-0.1, 0.75, n.y) * 0.8 + (1.0 - cavity) * 0.7 + foot * 0.45 + (patchy - 0.5) * 1.6;
	float hold = max(smoothstep(0.2, 0.7, n.y), max(foot, (1.0 - cavity) * 0.6));
	// Là où la mousse ne peut pas prendre, même avec la plus haute de ses fibres (hauteur 1), son
	// poids est nul : ni ses trois vues, ni ses touffes ne sont lues. Même résultat au bit près.
	bool mossy = moss > 0.001 && hold > 0.0 && grow * moss * 1.25 + (1.0 - body.h) * 0.35 > 0.62;
	vec3 moss_color = vec3(0.0);
	float m = 0.0;
	if (mossy) {
		moss_skin = tri_skin(1.0, moss_at, moss_dx, moss_dy, wm, hex_tiling ? 1.0 - smoothstep(10.0, 16.0, dist) : 0.0, false, moss_bump);
		// Comme au sol : grains à peine adoucis, touffes inégales.
		float clump = tone_noise(world.xz * 7.0 + world.y * 5.0) * 0.6 + tone_noise(world.xy * 19.0 + world.z * 13.0) * 0.4;
		moss_color = mix(moss_skin.color, textureLod(layers, vec3(world.xz, 1.0), 9.0).rgb, 0.2) * (0.55 + 0.9 * clump);
		moss_bump *= 0.7;
		m = smoothstep(0.62, 0.80, grow * moss * 1.25 + (moss_skin.h - body.h) * 0.35) * hold;
	}
	color = mix(color, night_limb(moss_color * site_moss * mix(0.8, 1.25, patchy), 0.8, 6.0), m);
	rough = mix(rough, moss_skin.rough, m);

	// Terre remontée au contact du sol : l'objet sort de terre au lieu d'y être posé.
	// Trois axes au pied seulement : plaquée à plat, la terre filait en traînées sur les flancs.
	vec4 soil = vec4(0.0, 0.0, 0.0, 0.5);
	if (above < bury * 1.8) {
		soil = tri(layers, float(litter_layer), world * litter_scale, wm);
	}
	float earth = smoothstep(bury, 0.0, above + (soil.a - 0.5) * bury * 1.4);
	color = mix(color, soil.rgb * site_soil * litter_tint, earth);
	// Lieux salés : une croûte blanche monte au pied des pierres, à hauteur inégale.
	if (site_crust > 0.0 && layer == 2 && above < 0.45) {
		float rim = above - 0.22 * site_crust * (tone_noise(world.xz * 3.1) * 0.7 + tone_noise(world.xz * 11.0 + world.y * 9.0) * 0.6);
		float crust = smoothstep(0.08, -0.03, rim + (body.h - 0.5) * 0.08);
		color = mix(color, vec3(0.42, 0.40, 0.35) * (0.7 + 0.6 * tone_noise(world.xz * 23.0 + world.y * 17.0)), crust);
		rough = mix(rough, 0.62, crust);
	}
	float wet = 1.0 - smoothstep(0.03, 0.22, world.y - river_level(world.z) + (body.h - 0.5) * 0.1);
	color *= mix(1.0, 0.42, wet);
	rough = mix(rough, 0.28, wet * 0.85);

	if (facets > 0.0) {
		vec3 plane = normalize(cross(dFdy(world), dFdx(world)));
		plane *= sign(dot(plane, n) + 1e-4);
		n = normalize(mix(n, plane, facets * smoothstep(9.0, 3.0, length(VERTEX))));
	}
	// La mousse est plaquée en repère du monde, la matière du corps en repère d'objet.
	vec3 body_world = (MODEL_MATRIX * vec4(body_bump, 0.0)).xyz / length(MODEL_MATRIX[0].xyz);
	n = normalize(n + mix(body_world, moss_bump, m) * relief);
	color *= mix(1.0, 0.55, wx_wetness * (1.0 - 0.3 * wet));
	rough = mix(rough, 0.48, wx_wetness * 0.6);
	float white = max(snow_cover(world, n.y), frost_at(world, n.y - 0.05));
	color = mix(color, SNOW_TINT, white);
	rough = mix(rough, 0.7, white);
	ALBEDO = color;
	if (glow != vec3(0.0)) {
		// Veines rares qui battent lentement, dans les creux seulement.
		vec4 vein = tri(layers, 2.0, local_pos * 1.7 + 3.0, w);
		float line = smoothstep(0.035, 0.0, abs(vein.a - 0.47)) * smoothstep(0.42, 0.7, tri(layers, 0.0, local_pos * 0.6, w).a);
		float beat = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TIME * 0.45 + seed * 6.0), 2.0);
		EMISSION = glow * line * beat;
	}
	ROUGHNESS = rough;
	SPECULAR = 0.4 * (1.0 - 0.6 * wx_wetness);
	sun_specular = SPECULAR;
	AO = cavity * mix(1.0, body.ao, 0.7) * mix(1.0, 0.45, earth);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

#include "surface_light.gdshaderinc"
