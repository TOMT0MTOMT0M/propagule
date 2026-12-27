// Fond de l'Étiage : limon ridé, plaques de vase, gravier, coquille, brins et film d'algues,
// sous une eau basse où la lumière danse. Au loin le fond se fond dans la couleur de l'eau, la
// même que celle du ciel (`trame_stage.gd`) : aucune ligne à l'horizon.
// Hachages : « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
// Bruit à dérivées d'après Inigo Quilez (MIT, © 2017) : https://www.shadertoy.com/view/4dXBRH
shader_type spatial;
render_mode cull_back, fog_disabled;

uniform vec3 silt : source_color = vec3(0.27, 0.29, 0.23);
uniform vec3 wet : source_color = vec3(0.11, 0.17, 0.16);
uniform vec3 light_tint : source_color = vec3(0.55, 0.85, 0.74);
uniform float ripple = 1.0; // 0 : animations réduites
uniform float scale = 1.0;
uniform float fog_begin = 6.0;
uniform float fog_end = 20.0;

varying vec3 world;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// x : valeur ; yz : sa pente.
vec3 noised(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i), b = hash(i + vec2(1.0, 0.0)), c = hash(i + vec2(0.0, 1.0)), d = hash(i + vec2(1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
			6.0 * f * (1.0 - f) * vec2(b - a + k * u.y, c - a + k * u.x));
}

float noise(vec2 p) {
	return noised(p).x;
}

// Ce qui reste d'un détail de fréquence `f` quand un pixel couvre `px`.
float keep(float f, float px) {
	return 1.0 - smoothstep(0.30, 0.75, f * px);
}

// Réseau de lumière : mailles qui se déforment, plus vives à leurs nœuds.
float net(vec2 p) {
	// Quatre cases suffisent : les germes ne s'éloignent pas assez du milieu de la leur.
	vec2 i = floor(p - 0.5);
	float first = 9.0, second = 9.0;
	for (int y = 0; y <= 1; y++) {
		for (int x = 0; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 h = hash2(c);
			vec2 d = c + 0.18 + 0.64 * h - p;
			float l = dot(d, d);
			if (l < first) {
				second = first;
				first = l;
			} else if (l < second) {
				second = l;
			}
		}
	}
	first = sqrt(first);
	float line = 1.0 - smoothstep(0.0, 0.26, sqrt(second) - first);
	return line * line * (0.35 + 1.25 * smoothstep(0.38, 0.76, first));
}

// Grain posé dans sa case (jamais à cheval : une seule case à lire). xy : place par rapport à
// son centre, en cases ; zw : hasards.
vec4 grain_at(vec2 q) {
	vec2 c = floor(q);
	vec2 h = hash2(c);
	vec2 k = hash2(c + 17.3);
	return vec4(q - c - 0.34 - 0.32 * h, k);
}

vec3 water(vec3 dir) {
	float up = dir.y;
	vec3 col = mix(vec3(0.004, 0.020, 0.028), vec3(0.016, 0.080, 0.095), smoothstep(-0.22, -0.01, up));
	col = mix(col, vec3(0.060, 0.230, 0.240), smoothstep(-0.02, 0.45, up));
	float a = atan(dir.x, dir.z);
	float shaft = noise(vec2(a * 9.0 + up * 3.0, 1.0)) * noise(vec2(a * 23.0 - up * 5.0, 3.0));
	return col + vec3(0.010, 0.045, 0.040) * smoothstep(0.25, 0.8, shaft) * smoothstep(-0.10, 0.03, up);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz / scale;
	vec2 dx = dFdx(p), dy = dFdy(p);
	float lo = min(length(dx), length(dy));
	float px = mix(lo, max(length(dx), length(dy)), 0.45);
	vec3 ray = world - CAMERA_POSITION_WORLD;
	float far = length(ray);
	float fog = smoothstep(fog_begin, fog_end, far);
	fog = 1.0 - (1.0 - fog) * (1.0 - fog);

	float t = TIME * ripple;
	vec3 warp = noised(p * 0.85);
	vec3 bend = noised(p * 2.7 + 11.0);
	// Vase ou limon.
	// Deux échelles : de grandes plaques et de petites, jamais un semis de taches égales.
	float mud = smoothstep(0.50, 0.64, noise(p * 0.55 + 7.0) * 0.42 + noise(p * 0.17 + 3.0) * 0.40 + bend.x * 0.18);
	// Rides du courant : crêtes vives, creux ronds, pas inégal, fourches.
	vec2 way = vec2(0.82, 0.57);
	float phase = dot(p, way) * 4.3 + warp.x * 4.2 + bend.x * 1.3;
	vec2 dphase = way * 4.3 + warp.yz * 0.85 * 4.2 + bend.yz * 2.7 * 1.3;
	// Crête étroite mais arrondie : une arête vive se lit comme un ruban découpé.
	float wave = 0.5 + 0.5 * cos(TAU * phase);
	float crest = wave * wave;
	float strength = (1.0 - mud) * smoothstep(0.12, 0.75, warp.x * 0.7 + bend.x * 0.3) * keep(4.3, px);
	float height = 0.030 * strength;
	vec2 slope = -TAU * wave * sin(TAU * phase) * height * dphase;
	vec3 col = mix(silt, wet, mud);
	col *= 1.0 + (crest - 0.37) * 0.75 * strength;
	float rough = mix(0.85, 0.70, mud);

	// Grandes nuances, bosses de vase, grain.
	col *= 0.72 + 0.56 * mix(warp.x, bend.x, 0.45);
	vec3 lump = vec3(0.5, 0.0, 0.0);
	if (keep(7.0, px) > 0.0) {
		lump = noised(p * 7.0);
	}
	slope += lump.yz * 7.0 * mix(0.008, 0.020, mud) * keep(7.0, px);
	col *= 1.0 + (lump.x - 0.5) * 0.45 * keep(7.0, px);
	vec3 fine = vec3(0.5, 0.0, 0.0);
	if (keep(31.0, px) > 0.0) {
		fine = noised(p * 31.0);
	}
	slope += fine.yz * 31.0 * 0.0035 * (1.0 - 0.7 * mud) * keep(31.0, px);
	col *= 1.0 + (fine.x - 0.5) * 0.70 * keep(31.0, px);

	// Gravier, rassemblé dans les creux des rides.
	float heap = smoothstep(0.45, 0.75, bend.x);
	float trough = 1.0 - crest;
	for (int k = 0; k < 2; k++) {
		float f = k == 0 ? 9.0 : 23.0;
		float seen = keep(f * 1.6, px);
		if (seen <= 0.0) {
			continue;
		}
		vec4 g = grain_at(p * f + bend.x * 1.3 + float(k) * 5.7);
		if (g.z < 0.06 + 0.42 * heap * trough) {
			float radius = 0.13 + 0.20 * g.w * g.w;
			vec2 q = g.xy / radius * vec2(1.0, 1.0 + 0.5 * fract(g.w * 7.0));
			float d = dot(q, q) + (fine.x - 0.5) * 0.7;
			float on = (1.0 - smoothstep(0.75, 1.0 + 2.0 * px * f / radius, d)) * seen;
			col *= 1.0 - 0.35 * seen * (1.0 - smoothstep(1.0, 2.2, d)) * step(0.0, g.x);
			vec3 stone = mix(vec3(0.022, 0.030, 0.030), vec3(0.135, 0.110, 0.068), fract(g.z * 13.0));
			col = mix(col, stone * (0.8 + 0.4 * fine.x), on);
			slope = mix(slope, -q * 0.75, on);
			rough = mix(rough, 0.55, on);
		}
	}
	// Débris de coquille : des croissants cassés.
	float seen_shell = keep(9.0, px);
	if (seen_shell > 0.0) {
		vec4 g = grain_at(p * 4.6 + warp.x * 1.7 + 2.0);
		if (g.z < 0.08 + 0.14 * heap) {
			float a = g.w * 6.283;
			vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * g.xy;
			float soft = px * 4.6;
			float shell = (1.0 - smoothstep(0.17 - soft, 0.17 + soft, length(q))) * smoothstep(0.15 - soft, 0.15 + soft, length(q - vec2(0.09, 0.02))) * smoothstep(0.25, 0.55, fine.x + q.y * 2.0);
			float rib = 0.75 + 0.25 * sin(length(q - vec2(0.09, 0.02)) * 130.0) * keep(96.0, px);
			col = mix(col, vec3(0.19, 0.17, 0.115) * rib, shell * seen_shell);
			slope = mix(slope, -q * 3.0, shell * seen_shell);
			rough = mix(rough, 0.35, shell * seen_shell);
		}
	}
	// Brins : tiges mortes couchées par le courant.
	float seen_twig = keep(30.0, px);
	if (seen_twig > 0.0) {
		vec4 g = grain_at(p * 2.9 + vec2(bend.x, warp.x) * 0.9);
		float a = 0.9 + (g.w - 0.5) * 2.2;
		vec2 q = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * g.xy;
		q.y += sin(q.x * 9.0 + g.z * 20.0) * 0.022;
		float len = 0.12 + 0.20 * g.z;
		float d = length(vec2(max(abs(q.x) - len, 0.0), q.y));
		float thick = 0.014 * (1.0 - 0.6 * clamp(abs(q.x) / (len + 0.01), 0.0, 1.0));
		float on = (1.0 - smoothstep(thick, thick + px * 2.4, d)) * seen_twig * step(g.z, 0.85);
		col = mix(col, mix(vec3(0.035, 0.028, 0.012), vec3(0.07, 0.11, 0.025), g.w), on);
		rough = mix(rough, 0.6, on);
	}
	// Feutrage d'algues : touffes à bord effiloché, filaments fins couchés par le courant.
	vec2 along = vec2(dot(p, way), dot(p, vec2(-way.y, way.x)));
	float film = smoothstep(0.52, 0.76, noise(p * 0.9 + 23.0) * 0.60 + bend.x * 0.22 + lump.x * 0.18);
	float strands = mix(0.5, noise(vec2(along.x * 6.0, along.y * 27.0) + bend.x * 1.6), keep(27.0, px));
	float tuft = mix(0.5, noise(p * 14.0 + bend.x), keep(14.0, px));
	float algae = film * (0.30 + 0.70 * smoothstep(0.28, 0.72, 0.5 * strands + 0.5 * tuft));
	col = mix(col, mix(vec3(0.026, 0.056, 0.022), vec3(0.082, 0.108, 0.036), 0.5 * fine.x + 0.5 * tuft), algae * 0.82);
	rough = mix(rough, 0.70, film);

	// Autour du corps, le fond se tait : c'est lui qu'on regarde.
	float near_body = 1.0 - smoothstep(0.5, 2.8, length(p));
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))), near_body * 0.30);
	col *= 0.66 - 0.20 * near_body;

	// Caustiques à deux tailles, éteintes par la distance.
	float reach = 1.0 - smoothstep(0.0, 0.75, fog);
	float light = 0.0;
	if (reach > 0.0) {
		vec2 swirl = vec2(noise(p * 1.7 + t * 0.11), noise(p * 1.7 - t * 0.09 + 9.0)) - 0.5;
		float broad = keep(5.0, px), tight = keep(11.0, px);
		if (broad > 0.0) {
			light = net(p * 1.9 + swirl * 2.2 + vec2(t * 0.07, t * 0.03)) * broad * 0.75;
		}
		if (tight > 0.0) {
			light += net(p * 4.3 + swirl * 3.6 + 4.0 - vec2(t * 0.05, t * 0.11)) * tight * 0.35;
		}
		light *= reach * (0.35 + 0.95 * noise(p * 0.8 - t * 0.07)) * (1.0 - 0.60 * near_body);
	}

	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// La lumière passe par la matière : l'ombre du corps la coupe.
	ALBEDO = col * (1.0 + light * 1.25) * (1.0 - fog);
	ROUGHNESS = rough;
	SPECULAR = 0.08 * (1.0 - fog);
	EMISSION = light_tint * light * 0.008 * (1.0 - fog);
	if (fog > 0.0) {
		EMISSION += water(normalize(ray)) * fog;
	}
}
