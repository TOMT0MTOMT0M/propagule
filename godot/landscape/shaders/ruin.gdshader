shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Béton vieilli (et brique, mortier des gravats) : grain du scan ramené au gris, coffrage, granulat
// à nu sur les cassures, coulures d'algues, lichens en rosettes, rouille bue, mousse en coussins,
// pied humide. Parti de `solid.gdshader`. Le bruit des motifs se lit dans le petit volume `dice`.

#include "ground.gdshaderinc"
#include "tiling.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler3D dice : filter_linear, repeat_enable;
uniform int layer = 5;
uniform float tiles = 0.62;
uniform float moss = 0.6;
uniform float stains = 0.0;
uniform int imprint = 0; // 1 et 3 : barres disparues (dalle, mur), 2 : profilé disparu
uniform float facets = 0.0; // cassures à arêtes vives
uniform float bury = 0.35;
uniform float relief = 0.8;
uniform int variant = 0; // 0 béton, 1 brique érodée, 2 mortier clair
uniform vec3 tint = vec3(1.0);
uniform vec3 glow = vec3(0.0); // lueur des cassures (lieu irradié)

varying vec3 local_pos;
varying vec3 raw;
varying vec3 local_n;
varying vec3 world;
varying vec3 world_n;
varying float seed;

#include "cloud_light.gdshaderinc"

vec3 hash33(ivec3 c) {
	uvec3 v = uvec3(c) * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return vec3(v >> 8u) / 16777216.0;
}

// Bruit de valeur lu dans un volume de tirages de 32 cases (`remains.gd`) : une lecture au lieu de huit
// tirages, et trois canaux indépendants d'un coup.
vec3 noise33(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(dice, (i + f + 0.5) / 32.0, 0.0).xyz;
}

float noise3(vec3 p) {
	return noise33(p).x;
}

// Graines en volume (huit cases voisines) : ni couture entre axes, ni étirement sur une face oblique.
// x : distance à la plus proche (en cases), y : à la seconde, z et w : deux tirages de la graine.
vec4 seeds(vec3 p) {
	ivec3 base = ivec3(floor(p - 0.5));
	vec4 out_ = vec4(9.0, 9.0, 0.0, 0.0);
	for (int k = 0; k < 8; k++) {
		ivec3 c = base + ivec3(k & 1, (k >> 1) & 1, k >> 2);
		vec3 h = hash33(c);
		float d = distance(p, vec3(c) + 0.15 + 0.7 * h);
		if (d < out_.x) {
			out_ = vec4(d, out_.x, fract(h.x * 13.7 + h.y * 5.1), fract(h.z * 17.3 + h.x * 3.3));
		} else {
			out_.y = min(out_.y, d);
		}
	}
	return out_;
}

// Ce que la mousse veut couvrir en un point du monde. Le même calcul gonfle la géométrie et la teinte.
float moss_grow(vec3 at, float up, float above, float cavity) {
	float wide_ = noise3(at * 0.9 + 4.0);
	float clump = noise3(at * 5.5);
	float fine = noise3(at * 19.0);
	float grow = smoothstep(0.15, 0.85, up) * 0.82 + smoothstep(0.35, 0.0, above) * 0.5 + (1.0 - cavity) * 0.7;
	grow += (wide_ - 0.55) * 1.15 + (clump - 0.5) * 0.75 + (fine - 0.5) * 0.3;
	return grow * moss * 1.35;
}

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.317, 0.771)));
	local_pos = VERTEX * s + seed * 7.0;
	local_n = NORMAL;
	raw = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL / s, 0.0)).xyz);
	// Les coussins ont une épaisseur : le bord de la mousse se découpe sur la silhouette.
	if (moss > 0.001 && s.x > 0.3 && world_n.y > 0.1) {
		float above = world.y - textureLod(map_a, map_uv(world.xz), 0.0).x;
		float thick = smoothstep(0.66, 1.05, moss_grow(world, world_n.y, above, COLOR.r)) * smoothstep(0.1, 0.5, world_n.y);
		float lift = thick * (0.012 + 0.030 * noise3(world * 11.0));
		VERTEX += NORMAL * lift / s;
		world += world_n * lift;
	}
}

// Une face vue à plat : pavage par hexagones près (`hex` à 1), lecture simple au-delà.
Skin face_skin(float index, vec2 uv, vec2 dx, vec2 dy, float hex, float spin) {
	if (hex <= 0.0) {
		return skin_at(layers, layer_detail, index, uv, dx, dy, mat2(1.0));
	}
	Skin near_skin = hex_skin(layers, layer_detail, index, uv, dx, dy, spin);
	if (hex >= 1.0) {
		return near_skin;
	}
	Skin far_skin = skin_at(layers, layer_detail, index, uv, dx, dy, mat2(1.0));
	return skin_mix(far_skin, near_skin, far_skin, vec3(1.0 - hex, hex, 0.0));
}

// Les seules vues que la face regarde sont lues. La pente de la normale revient en repère d'objet.
Skin tri_skin(float index, vec3 p, vec3 px, vec3 py, vec3 w, float hex, out vec3 bump) {
	Skin sx = Skin(vec3(0.0), 0.0, vec2(0.0), 0.0, 0.0);
	Skin sy = sx;
	Skin sz = sx;
	if (w.x > 0.0) {
		sx = face_skin(index, p.zy, px.zy, py.zy, hex, 0.12);
	}
	if (w.y > 0.0) {
		sy = face_skin(index, p.xz, px.xz, py.xz, hex, 1.0);
	}
	if (w.z > 0.0) {
		sz = face_skin(index, p.xy, px.xy, py.xy, hex, 0.12);
	}
	vec3 k = height_mix(vec3(sx.h, sy.h, sz.h), w) * step(vec3(0.00001), w);
	k /= k.x + k.y + k.z;
	bump = vec3(0.0, sx.tilt.y, sx.tilt.x) * k.x + vec3(sy.tilt.x, 0.0, sy.tilt.y) * k.y + vec3(sz.tilt.x, sz.tilt.y, 0.0) * k.z;
	return skin_mix(sx, sy, sz, k);
}

vec3 axes(vec3 n) {
	vec3 w = n * n;
	w *= w * w;
	w /= w.x + w.y + w.z;
	w *= step(vec3(0.08), w);
	return w / (w.x + w.y + w.z);
}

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

vec3 luma_gain(vec3 c) {
	return vec3(dot(c, vec3(0.2126, 0.7152, 0.0722)));
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(VERTEX);
	// Normales vraies des triangles : une normale lissée près d'une arête choisirait une vue rasante,
	// et la matière y filait en longues stries.
	vec3 lx = dFdx(local_pos);
	vec3 ly = dFdy(local_pos);
	vec3 gl = cross(ly, lx);
	gl = dot(gl, gl) > 1e-20 ? normalize(gl) : normalize(local_n);
	vec3 wx = dFdx(world);
	vec3 wy = dFdy(world);
	vec3 gw = cross(wy, wx);
	vec3 n = normalize(world_n);
	gw = dot(gw, gw) > 1e-20 ? normalize(gw) * sign(dot(gw, n) + 1e-6) : n;
	vec3 w = axes(gl);
	vec3 wm = axes(gw);
	vec3 p = local_pos * tiles;
	float pixel = max(length(lx), length(ly)); // mètres par pixel
	float hex = hex_tiling ? 1.0 - smoothstep(30.0, 42.0, dist) : 0.0;
	vec3 body_bump;
	Skin body = tri_skin(float(layer), p, lx * tiles, ly * tiles, w, hex, body_bump);
	float cavity = COLOR.r;
	vec4 ma = texture(map_a, map_uv(world.xz));
	float above = world.y - ma.x;
	float vertical = smoothstep(0.75, 0.35, abs(gw.y));
	float concrete = variant == 0 ? smoothstep(0.75, 0.95, min(tint.r, min(tint.g, tint.b))) * step(max(tint.r, max(tint.g, tint.b)), 1.3) : 0.0;

	// Face de coffrage : plane et d'équerre dans la pièce. Le reste est cassure.
	float square = max(abs(gl.x), max(abs(gl.y), abs(gl.z)));
	float flat_ = smoothstep(0.955, 0.99, square) * smoothstep(0.90, 0.97, abs(dot(gl, normalize(local_n))));
	float bend = length(fwidth(local_n)) / max(pixel, 1e-4);
	float broken = max(1.0 - smoothstep(0.83, 0.91, square), smoothstep(16.0, 34.0, bend));

	// Trois échelles : la pièce et ses grandes plages, les taches d'une main, le grain du scan.
	float huge = noise3(local_pos * 0.75 + seed * 31.0);
	float hand = noise3(local_pos * 4.3) * 0.65 + noise3(local_pos * 13.0) * 0.35;
	vec3 base = mix(vec3(0.255, 0.262, 0.265), vec3(0.335, 0.322, 0.295), smoothstep(0.25, 0.75, huge));
	base *= mix(0.82, 1.14, fract(seed * 7.7));
	if (variant == 1) {
		base = mix(vec3(0.205, 0.082, 0.047), vec3(0.265, 0.140, 0.088), huge);
	} else if (variant == 2) {
		base = mix(vec3(0.44, 0.42, 0.37), vec3(0.54, 0.50, 0.42), huge);
	}
	float grain = clamp(luma_gain(body.color).r / 0.19, 0.25, 2.1);
	vec3 color = base * mix(1.0, grain, 0.5) * mix(0.82, 1.16, smoothstep(0.2, 0.8, hand));
	// Plages de laitance claire et auréoles d'humidité.
	color = mix(color, color * 1.45, smoothstep(0.62, 0.80, noise3(local_pos * 2.1 + 17.0)));
	color *= 1.0 - 0.30 * smoothstep(0.56, 0.78, noise3(local_pos * 1.6 + 41.0));
	float rough = clamp(body.rough, 0.7, 0.96);
	float height = 0.0; // relief ajouté, en mètres
	float near_ = 1.0 - smoothstep(0.004, 0.012, pixel);

	// Coffrage : planches, joints creux, trous des tiges.
	float form = flat_ * concrete;
	if (form > 0.0) {
		vec3 a = abs(gl);
		vec2 uv = a.y >= max(a.x, a.z) ? local_pos.xz : (a.x > a.z ? local_pos.zy : local_pos.xy);
		// Chaque face a ses planches : décalées, de largeurs inégales, au joint ouvert par endroits.
		float face = floor(a.x * 1.9) * 3.0 + floor(a.y * 1.9) * 7.0 + (gl.x + gl.y + gl.z > 0.0 ? 0.0 : 11.0);
		float shift = hash33(ivec3(int(face), int(seed * 97.0), 5)).y;
		float board = uv.y / 0.27 + shift + 0.38 * sin(uv.y * 5.3 + shift * 6.3) + 0.05 * noise3(local_pos * 2.0);
		float groove = abs(fract(board) - 0.5) * 0.27;
		float open_ = smoothstep(0.40, 0.62, noise3(local_pos * vec3(1.7) + 81.0));
		float line = 1.0 - smoothstep(0.004, 0.009 + pixel * 1.5, 0.135 - groove);
		float tone = hash33(ivec3(int(floor(board)), int(seed * 97.0), 3)).x;
		color *= mix(1.0, mix(0.86, 1.12, tone), form);
		// Veines du bois restées dans la peau du béton.
		color *= 1.0 + form * 0.14 * (noise3(vec3(uv.x * 2.5, uv.y * 55.0, seed * 9.0)) - 0.5) * near_;
		color *= 1.0 - form * line * open_ * 0.38 * (0.4 + noise3(local_pos * 6.0));
		vec2 tie_at = uv / vec2(0.88, 0.71) + shift;
		vec3 tie_luck = hash33(ivec3(ivec2(floor(tie_at)), int(face) + 40));
		vec2 tie = (fract(tie_at) - 0.5 + (tie_luck.xy - 0.5) * 0.22) * vec2(0.88, 0.71);
		tie += step(tie_luck.z, 0.55) * 9.0; // un trou sur deux a été rebouché
		float hole = 1.0 - smoothstep(0.017, 0.022 + pixel, length(tie));
		float ring = (1.0 - smoothstep(0.028, 0.036 + pixel, length(tie))) - hole;
		color *= 1.0 - form * (hole * 0.75 - ring * 0.18);
		height -= form * (line * open_ * 0.004 + hole * 0.012) * near_;
	}

	// Cassures et arêtes : la peau est partie, les cailloux du béton sont à nu.
	float bare = broken * step(float(variant), 0.5) * concrete;
	bare *= smoothstep(0.30, 0.52, noise3(local_pos * 3.1 + 7.0) + 0.2 * broken);
	if (bare > 0.01 && pixel < 0.016) {
		vec4 g = seeds(local_pos * 31.0 + (noise33(local_pos * 70.0) - 0.5) * 1.3);
		float stone = smoothstep(0.08, 0.0, g.x - 0.20 - 0.36 * g.w) * step(0.12, g.w);
		vec3 rock_ = g.z < 0.45 ? vec3(0.46, 0.44, 0.40) : (g.z < 0.72 ? vec3(0.27, 0.21, 0.15) : (g.z < 0.9 ? vec3(0.10, 0.10, 0.11) : vec3(0.62, 0.60, 0.54)));
		float show = bare * near_;
		color = mix(color, rock_ * mix(0.75, 1.2, hand), stone * show * 0.9);
		color *= 1.0 - show * 0.35 * smoothstep(0.48, 0.62, g.x) * (1.0 - stone);
		height += show * stone * 0.007 * smoothstep(0.5, 0.1, g.x);
		rough = mix(rough, 0.72, stone * show);
	}

	// Coulures : filets d'algues noires qui descendent des arêtes, sur les faces debout.
	if (stains > 0.0 && vertical > 0.0) {
		vec2 side = abs(gw.xz);
		side *= side;
		side /= side.x + side.y + 1e-4;
		float fall = tone_noise(vec2(world.z * 8.0, world.y * 0.8 + seed * 9.0)) * side.x + tone_noise(vec2(world.x * 8.0, world.y * 0.8 + seed * 9.0)) * side.y;
		float thin = tone_noise(vec2(world.z * 29.0, world.y * 1.9)) * side.x + tone_noise(vec2(world.x * 29.0, world.y * 1.9)) * side.y;
		float streak = smoothstep(0.50, 0.78, fall * 0.68 + thin * 0.32) * smoothstep(0.28, 0.62, noise3(local_pos * 1.3 + 23.0));
		color = mix(color, vec3(0.030, 0.033, 0.024), min(stains * 1.1, 0.85) * vertical * streak);
	}

	if (imprint > 0) {
		float soak = noise3(raw * 4.0 + seed * 3.0) * 0.6 + noise3(raw * 17.0) * 0.4;
		vec3 warp = noise33(raw * 7.0) - 0.5;
		float d = max(steel_gone(raw + warp * 0.11), 0.0);
		float drip = imprint == 1 ? 0.0 : max(steel_gone(raw + warp * 0.05 + vec3(0.0, 0.08 + 0.42 * soak, 0.0)), 0.0);
		// 1 au cœur, 0 au bord.
		float deep = smoothstep(0.10, 0.0, d + (soak - 0.5) * 0.11);
		float run = smoothstep(0.08, 0.0, drip + (soak - 0.5) * 0.10) * vertical * smoothstep(0.35, 0.6, noise3(vec3(raw.x * 22.0, raw.y * 2.0, raw.z * 22.0)));
		vec3 iron = mix(vec3(0.34, 0.215, 0.085), vec3(0.175, 0.060, 0.025), smoothstep(0.25, 0.65, deep));
		iron = mix(iron, vec3(0.038, 0.019, 0.013), smoothstep(0.68, 0.95, deep + (hand - 0.5) * 0.35));
		float cover = max(smoothstep(0.02, 0.6, deep) * (0.55 + 0.45 * smoothstep(0.3, 0.6, soak)), run * 0.6);
		color = mix(color, iron * mix(0.7, 1.3, hand) * mix(0.8, 1.15, body.h), cover * 0.92);
		rough = mix(rough, 0.94, cover);
	}

	// Lichens : rosettes au bord lobé, jaune sourd ou gris-vert pâle, là où le ciel donne.
	float lichen = concrete * smoothstep(-0.3, 0.3, gw.y + 0.15) * (1.0 - smoothstep(0.012, 0.03, pixel));
	if (lichen > 0.0 && smoothstep(0.34, 0.6, noise3(local_pos * 1.15 + 61.0)) > 0.01) {
		float colony = smoothstep(0.34, 0.6, noise3(local_pos * 1.15 + 61.0));
		vec4 r = seeds(local_pos * 11.0);
		float lobe = (noise3(local_pos * 55.0) - 0.5) * 0.34 + (noise3(local_pos * 130.0) - 0.5) * 0.18;
		float size = (0.14 + 0.40 * r.w * r.w) * step(0.38, r.w);
		float body_ = smoothstep(0.02, -0.02 - pixel * 6.0, r.x + lobe - size) * colony * lichen;
		float heart = smoothstep(size * 0.7, 0.0, r.x + lobe);
		vec3 paint = r.z < 0.42 ? mix(vec3(0.36, 0.26, 0.070), vec3(0.22, 0.12, 0.028), heart) : mix(vec3(0.50, 0.53, 0.40), vec3(0.28, 0.33, 0.22), heart);
		float crumbs = noise3(local_pos * 170.0);
		paint *= mix(0.7, 1.3, crumbs) * mix(0.85, 1.15, hand);
		color = mix(color, paint, body_ * 0.93);
		rough = mix(rough, 0.95, body_);
		height += body_ * (0.0015 + 0.002 * crumbs) * near_;
		// Semis de croûtes claires, plus petites.
		float fleck = smoothstep(0.60, 0.72, noise3(local_pos * 31.0)) * smoothstep(0.52, 0.72, noise3(local_pos * 6.0 + 5.0)) * lichen * colony;
		color = mix(color, vec3(0.47, 0.49, 0.42), fleck * 0.7);
	}

	color *= mix(0.45, 1.0, cavity);
	color *= mix(vec3(1.0), site_stone, 0.8) * tint;

	// Pied sombre et humide, qui verdit.
	float damp = smoothstep(0.42, 0.02, above + (hand - 0.5) * 0.3);
	color *= mix(vec3(1.0), vec3(0.46, 0.50, 0.40), damp);

	// Mousse : coussins inégaux, bord déchiré, épaisseur.
	float m = 0.0;
	vec3 moss_bump = vec3(0.0);
	float moss_rough = 0.96;
	float grow = moss > 0.001 ? moss_grow(world, gw.y, above, cavity) : 0.0;
	float ragged = (noise3(world * 47.0) - 0.5) * 0.14 + (body.h - 0.5) * -0.12;
	// Frange : un liseré sombre et mince déborde sous les coussins.
	color *= 1.0 - 0.45 * smoothstep(0.52, 0.68, grow + ragged) * step(0.001, moss);
	m = smoothstep(0.66, 0.72, grow + ragged);
	if (m > 0.0) {
		vec3 moss_at = world * 1.5;
		Skin moss_skin = tri_skin(1.0, moss_at, wx * 1.5, wy * 1.5, wm, hex_tiling ? 1.0 - smoothstep(10.0, 16.0, dist) : 0.0, moss_bump);
		float cushion = noise3(world * 17.0);
		float tuft = noise3(world * 52.0);
		float thick = smoothstep(0.68, 1.05, grow);
		vec3 green = mix(moss_skin.color, luma_gain(moss_skin.color) * vec3(0.72, 1.26, 0.32), 0.6);
		// Vert franc et clair au sommet des coussins, olive et brun sur les bords et en plages sèches.
		green *= mix(0.45, 1.55, smoothstep(0.2, 0.8, cushion * 0.65 + tuft * 0.35)) * mix(0.75, 1.15, thick);
		green = mix(green, green * vec3(1.45, 1.10, 0.60), smoothstep(0.64, 0.80, noise3(world * 2.7 + 13.0)));
		green *= mix(0.55, 1.15, smoothstep(0.25, 0.75, noise3(world * 6.0 + 29.0)));
		color = mix(color, green * site_moss, m);
		height = mix(height, (cushion * 0.015 + tuft * 0.005) * (0.4 + thick), m);
		moss_rough = moss_skin.rough;
		moss_bump *= 0.9;
	}
	rough = mix(rough, moss_rough, m);

	// Terre remontée au contact du sol.
	vec4 soil = vec4(0.0, 0.0, 0.0, 0.5);
	if (above < bury * 1.8) {
		vec3 q = world * 0.62;
		if (wm.x > 0.0) {
			soil += (texture(layers, vec3(q.zy, 0.0)) - vec4(0.0, 0.0, 0.0, 0.5)) * wm.x;
		}
		if (wm.y > 0.0) {
			soil += (texture(layers, vec3(q.xz, 0.0)) - vec4(0.0, 0.0, 0.0, 0.5)) * wm.y;
		}
		if (wm.z > 0.0) {
			soil += (texture(layers, vec3(q.xy, 0.0)) - vec4(0.0, 0.0, 0.0, 0.5)) * wm.z;
		}
	}
	float earth = smoothstep(bury, 0.0, above + (soil.a - 0.5) * bury * 1.4);
	color = mix(color, soil.rgb * site_soil, earth);
	float wet = 1.0 - smoothstep(0.03, 0.22, world.y - river_level(world.z) + (body.h - 0.5) * 0.1);
	color *= mix(1.0, 0.42, wet);
	rough = mix(rough, 0.28, wet * 0.85);

	if (facets > 0.0) {
		n = normalize(mix(n, gw, facets * smoothstep(9.0, 3.0, dist)));
	}
	vec3 body_world = (MODEL_MATRIX * vec4(body_bump, 0.0)).xyz / length(MODEL_MATRIX[0].xyz);
	n = normalize(n + mix(body_world * 0.8, moss_bump, m) * relief);
	// Relief calculé : pente tirée des dérivées à l'écran.
	vec3 r1 = cross(wy, n);
	vec3 r2 = cross(n, wx);
	float det = dot(wx, r1);
	if (abs(det) > 1e-12) {
		vec3 slope = (r1 * dFdx(height) + r2 * dFdy(height)) / det;
		n = normalize(n - slope / max(1.0, length(slope) / 1.5));
	}
	color *= mix(1.0, 0.55, wx_wetness * (1.0 - 0.3 * wet));
	rough = mix(rough, 0.48, wx_wetness * 0.6);
	float white = max(snow_cover(world, n.y), frost_at(world, n.y - 0.05));
	color = mix(color, SNOW_TINT, white);
	rough = mix(rough, 0.7, white);
	ALBEDO = color;
	if (glow != vec3(0.0)) {
		// Veines rares qui battent lentement, dans les creux seulement.
		float line = smoothstep(0.035, 0.0, abs(noise3(local_pos * 5.0 + 3.0) - 0.47)) * smoothstep(0.42, 0.7, noise3(local_pos * 1.9));
		float beat = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TIME * 0.45 + seed * 6.0), 2.0);
		EMISSION = glow * line * beat;
	}
	ROUGHNESS = rough;
	SPECULAR = 0.4 * (1.0 - 0.6 * wx_wetness);
	sun_specular = SPECULAR;
	AO = cavity * mix(1.0, body.ao, 0.6) * mix(1.0, 0.45, earth) * mix(1.0, 0.7, damp * (1.0 - m));
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

#include "surface_light.gdshaderinc"
