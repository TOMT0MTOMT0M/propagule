// Cellules du milieu sans soleil. Une cellule = un rectangle, tout est analytique.
// Le même maillage sert deux fois : image nette, puis `light_pass` (émission seule, basse
// résolution) qui nourrit la lumière diffusée. Aucune lampe.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "abyss_common.gdshaderinc"

uniform sampler2D near_tex : filter_linear, repeat_disable;
uniform sampler2D wide_tex : filter_linear, repeat_disable;
uniform vec2 camera_um;
uniform vec2 view_um;
uniform float clock;
uniform bool light_pass = false;

varying vec2 v_p;
varying vec2 v_world;
varying flat vec4 v_state; // espèce + hasard, battement, effort, éclair
varying flat vec2 v_axis; // avant de la cellule, dans le monde

const int BEARER = 0; // porte un Fanal
const int GRAZER = 1; // petite nageuse, sans lumière propre
const int HUNTER = 2; // grande, pigment sombre, rang de lueurs faibles
const int STARTLER = 3; // points de Sursaut sous la membrane

float outline(float a, int kind, float seed) {
	vec2 axes = kind == BEARER ? vec2(1.18, 0.84) : kind == GRAZER ? vec2(1.36, 0.60)
			: kind == HUNTER ? vec2(1.16, 0.92) : vec2(1.02, 0.94);
	float r = axes.x * axes.y / length(vec2(axes.y * cos(a), axes.x * sin(a)));
	float h = seed * TAU;
	if (kind == BEARER) {
		r *= 1.0 + 0.045 * cos(3.0 * a + 0.7) + 0.025 * cos(2.0 * a + h);
	} else if (kind == GRAZER) {
		r *= 1.0 + 0.05 * cos(3.0 * a + 0.4) + 0.05 * cos(a);
	} else if (kind == HUNTER) {
		r *= 1.0 + 0.035 * cos(5.0 * a + h) + 0.03 * cos(3.0 * a + h * 2.0);
		r *= 1.0 - 0.24 * exp(-pow((a - 0.12) / 0.30, 2.0)); // sillon de capture
	} else {
		r *= 1.0 + 0.085 * cos(3.0 * a) + 0.02 * cos(7.0 * a + h);
	}
	return r * (1.0 + 0.010 * sin(3.0 * a + clock * 1.1 + h) + 0.007 * sin(5.0 * a - clock * 1.6 + h));
}

float disc(vec2 p, float radius, float soft) {
	return 1.0 - smoothstep(radius - soft, radius + soft, length(p));
}

// Fouets : filaments ondulants à l'arrière. Rend la couverture.
float whips(vec2 p, int kind, float beat, float effort, float soft) {
	if (kind == HUNTER || p.x > -0.55) {
		return 0.0;
	}
	int count = kind == BEARER ? 3 : kind == GRAZER ? 1 : 2;
	float from = kind == GRAZER ? 1.18 : kind == BEARER ? 1.0 : 0.88;
	float reach = kind == GRAZER ? 1.25 : 1.05;
	float x = (-p.x - from) / reach;
	if (x < -0.12 || x > 1.0) {
		return 0.0;
	}
	float cover = 0.0;
	for (int k = 0; k < count; k++) {
		float lane = float(k) - 0.5 * float(count - 1);
		float swing = mix(0.10, 0.22, effort) * max(x + 0.05, 0.0);
		float wave = 7.0 * x - beat + lane * 1.3;
		float mid = lane * (0.17 + 0.20 * x) + swing * sin(wave);
		float tilt = swing * 7.0 * cos(wave) / reach + lane * 0.2;
		float width = mix(0.030, 0.008, max(x, 0.0));
		float d = abs(p.y - mid) / sqrt(1.0 + tilt * tilt);
		float line = 1.0 - smoothstep(width - soft * 0.5, width + soft, d);
		cover = max(cover, line * min(1.0, width / soft + 0.3) * (1.0 - smoothstep(0.75, 1.0, x)));
	}
	return cover;
}

// Cils : frange courte et battante autour de la grande chasseuse.
float cilia(float sd, float a, float beat, float soft) {
	if (sd < 0.0 || sd > 0.16) {
		return 0.0;
	}
	float lean = a * 78.0 + sd * 22.0 * sin(a * 6.0 - beat);
	float line = smoothstep(0.55, 0.95, abs(sin(lean)));
	return line * (1.0 - smoothstep(0.02, 0.16, sd)) * (1.0 - smoothstep(0.01, 0.04, soft));
}

vec3 emission(vec2 p, int kind, float seed, float radius, float sd, float soft, float flash, float beat) {
	vec3 sum = vec3(0.0);
	if (kind == BEARER) {
		// Fanal : poche en croissant, pleine de bactéries lumineuses.
		vec2 q = p - vec2(-0.20, 0.10);
		float a = clamp(atan(q.y, -q.x), -1.25, 1.0);
		float girth = 0.125 + 0.025 * sin(a * 4.0 + 1.0);
		float d = length(q - 0.40 * vec2(-cos(a), sin(a))) - girth;
		float pouch = 1.0 - smoothstep(-0.10 - soft, 0.02 + soft, d);
		vec2 swirl = 0.05 * vec2(sin(clock * 0.5 + p.y * 9.0), cos(clock * 0.4 + p.x * 9.0));
		float crowd = light_pass ? 0.9 : 0.10 + 2.6 * smoothstep(0.25, 0.90, noise((p + swirl) * 27.0) * 0.6 + noise((p - swirl) * 47.0) * 0.4) * (0.35 + noise((p - swirl) * 9.0 + 9.0));
		sum += LIGHT_BACTERIA * pouch * crowd * ((light_pass ? 1.25 : 0.72) + 0.12 * sin(clock * 0.9));
	}
	if (kind == HUNTER) {
		// Rang de lueurs faibles, parcouru par une onde lente.
		for (int k = 0; k < 10; k++) {
			float side = k < 5 ? 1.0 : -1.0;
			float a = side * (0.85 + 0.40 * float(k % 5));
			vec2 at = vec2(cos(a), sin(a)) * outline(a, kind, seed) * 0.80;
			float wave = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(clock * 1.5 - float(k % 5) * 0.8), 3.0);
			vec2 luck = hash22(vec2(float(k) + 7.0, floor(seed * 60.0)));
			at += 0.05 * (luck - 0.5);
			float spot = exp(-dot(p - at, p - at) / (0.0006 + 0.0009 * luck.x + soft * soft));
			sum += LIGHT_FLASH * spot * wave * (0.25 + 0.75 * luck.y);
		}
	}
	// Repas lumineux : une proie avalée luit encore à travers le corps.
	if (kind == HUNTER || (kind == GRAZER && seed > 0.55)) {
		vec2 at = kind == HUNTER ? vec2(-0.30, 0.26) : vec2(-0.25, 0.02);
		float size = kind == HUNTER ? 0.13 : 0.20;
		float meal = disc(p - at, size * 0.6, size * 0.45 + soft);
		sum += LIGHT_BACTERIA * meal * (light_pass ? 0.35 : 0.8 * noise(p * 17.0 + clock * 0.2));
	}
	if (kind == STARTLER) {
		// Points de Sursaut : une assise de grains sous la membrane, allumés par une onde.
		vec2 grid = p * 8.5;
		vec2 cell = floor(grid);
		vec2 luck = hash22(cell + floor(seed * 90.0) + 200.0);
		float d = length(grid - cell - 0.28 - 0.44 * luck);
		float band = smoothstep(-0.52, -0.30, sd) * (1.0 - smoothstep(-0.10, -0.05, sd));
		float spot = (1.0 - smoothstep(0.05, 0.24 + soft * 8.5, d)) * band * step(0.22, luck.x);
		float rest = 0.035;
		sum += LIGHT_FLASH * spot * (rest + flash * (light_pass ? 16.0 : 1.2 + 2.6 * luck.y));
		sum += LIGHT_FLASH * (1.0 - smoothstep(-0.25, 0.05, sd)) * flash * (light_pass ? 0.8 : 0.10);
	}
	return sum;
}

void vertex() {
	v_p = VERTEX;
	v_state = INSTANCE_CUSTOM;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_axis = normalize(MODEL_MATRIX[0].xy);
}

void fragment() {
	int kind = int(floor(v_state.x));
	float seed = fract(v_state.x);
	vec2 p = v_p;
	float soft = length(dFdx(p)) * 1.1;
	float a = atan(p.y, p.x);
	float r = length(p);
	float edge = outline(a, kind, seed);
	float tilt = (outline(a + 0.02, kind, seed) - edge) / 0.02;
	float slope = 1.0 / sqrt(1.0 + tilt * tilt / max(r * r, 0.2));
	float sd = (r - edge) * slope;
	vec3 own = emission(p, kind, seed, r, sd, soft, v_state.w, v_state.y);
	float inside = 1.0 - smoothstep(-soft, soft, sd);
	if (light_pass) {
		COLOR = vec4(own * inside, 0.0);
	} else {
		float tails = whips(p, kind, v_state.y, v_state.z, soft);
		float fringe = kind == HUNTER ? cilia(sd, a, v_state.y, soft) : 0.0;
		if (inside + tails + fringe <= 0.0) {
			discard;
		}
		vec2 uv = (v_world - camera_um) / view_um + 0.5;
		vec3 close = textureLod(near_tex, uv, 0.0).rgb;
		vec3 light = close * 0.75 + textureLod(wide_tex, uv, 0.0).rgb * 1.6;
		// Sa propre lueur diffusée ne doit pas voiler le détail de la cellule : on la tasse.
		light /= 1.0 + 0.9 * max(light.b - 0.25, 0.0);
		vec2 far = vec2(2.5 / 240.0, 2.5 / 135.0);
		vec2 rise = vec2(
			textureLod(near_tex, uv + vec2(far.x, 0.0), 0.0).b - textureLod(near_tex, uv - vec2(far.x, 0.0), 0.0).b,
			textureLod(near_tex, uv + vec2(0.0, far.y), 0.0).b - textureLod(near_tex, uv - vec2(0.0, far.y), 0.0).b
		);
		vec2 toward = rise / (length(rise) + 0.03 * light.b + 1e-5);
		vec2 out_dir = mat2(v_axis, vec2(-v_axis.y, v_axis.x)) * (p / max(r, 1e-3));
		float facing = dot(out_dir, toward);

		// Ce que le corps diffuse : membrane, grains, noyau. Noir si rien n'éclaire autour.
		float w = max(0.022, soft * 1.2);
		float membrane = exp(-pow((sd + w) / w, 2.0));
		float under = exp(-pow((sd + w * 4.5) / (w * 2.4), 2.0));
		float rim = membrane * (0.85 + 0.75 * facing) + under * 0.30 * (0.7 - 0.6 * facing);
		vec2 flow = 0.04 * vec2(sin(p.y * 4.0 + clock * 0.3), cos(p.x * 4.0 - clock * 0.25));
		float grain = noise((p + flow) * 13.0 + seed * 50.0) * 0.6 + noise((p - flow) * 34.0) * 0.4;
		float body = 0.05 + 0.75 * smoothstep(0.50, 0.80, grain);
		body *= smoothstep(0.0, 0.18, -sd);
		vec2 core_at = p - (kind == GRAZER ? vec2(0.35, 0.0) : vec2(0.38, -0.16));
		float core_size = kind == HUNTER ? 0.22 : 0.27;
		float core = disc(core_at, core_size, soft + 0.012);
		float core_rim = exp(-pow((length(core_at) - core_size) / (0.016 + soft), 2.0));
		float clumps = smoothstep(0.45, 0.72, noise(core_at * 15.0 + seed * 9.0));
		body = mix(body, 0.10 + 0.28 * clumps, core) + core_rim * 0.40;

		// Pigments : plastes brun-rouge, taches pourpres, vert. Ils fluorescent dans le bleu.
		// Deux semis de tailles différentes, tournés l'un par rapport à l'autre : pas de trame.
		float plast = 0.0;
		for (int k = 0; k < 2; k++) {
			float t = 0.7 + float(k) * 1.1 + seed * 5.0;
			vec2 grid = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * (p + flow);
			grid *= (kind == HUNTER ? 7.5 : 5.0) * (k == 0 ? 1.0 : 1.7);
			vec2 luck = hash22(floor(grid) + 31.0 + floor(seed * 40.0) + float(k) * 57.0);
			vec2 more = hash22(floor(grid) + 131.0 + float(k) * 57.0);
			float size = 0.10 + 0.20 * more.x * more.x;
			vec2 q = fract(grid) - size - (1.0 - 2.0 * size) * luck;
			float lean = more.y * TAU;
			q = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * q;
			float d = length(q * vec2(1.0, 1.0 + 0.7 * more.y));
			plast = max(plast, (1.0 - smoothstep(size * 0.45, size, d)) * step(more.y, 0.62) * (0.4 + 0.6 * luck.y));
		}
		plast *= smoothstep(0.05, 0.16, -sd) * (1.0 - core);
		vec3 tint = kind == BEARER ? vec3(0.46, 0.10, 0.04) : kind == GRAZER ? vec3(0.05, 0.42, 0.10)
				: kind == HUNTER ? vec3(0.44, 0.02, 0.13) : vec3(0.42, 0.07, 0.02);
		float excite = light.b * 0.8 + light.g * 0.4;

		vec3 color = inside * light * (rim * 0.95 + body * 0.42);
		color += inside * plast * (excite * tint * 0.85 + light * tint * 0.5);
		if (kind == BEARER) {
			// Coupe pigmentée derrière le Fanal : elle renvoie la lumière vers l'extérieur.
			float cup = exp(-pow((length(p - vec2(-0.20, 0.10)) - 0.235) / 0.03, 2.0)) * (1.0 - smoothstep(-0.25, -0.02, p.x));
			color *= 1.0 - 0.7 * cup;
			color += cup * excite * vec3(0.20, 0.035, 0.010) * 0.8;
		}
		color += (tails * 0.75 + fringe * 0.45) * light * (1.0 - inside);
		color += own * inside;
		float cover = inside * (0.62 + 0.25 * plast) + (1.0 - inside) * (tails * 0.4 + fringe * 0.1);
		COLOR = vec4(color, cover);
	}
}
