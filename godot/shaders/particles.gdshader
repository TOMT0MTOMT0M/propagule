// Particules en suspension, entièrement sur la carte graphique : position, dérive, profondeur.
// Chacune vit dans une « octave » d'échelle : quand la vue recule, elle rapetisse puis s'efface
// pendant qu'une plus grande apparaît. Le champ reste donc plein à tous les paliers.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;
uniform vec2 screen = vec2(1920.0, 1080.0);
uniform vec2 camera_um = vec2(0.0);
uniform float um_per_px = 0.1;
uniform float octaves = 1.6;
uniform bool current_on = true;
// Couche des débris : flocons organiques, fibres textiles et éclats de plastique usés.
uniform bool debris = false;

varying flat vec3 v_look; // flou 0..1, opacité, teinte
varying vec2 v_at;
varying flat float v_px;
varying flat vec4 v_debris; // genre, hasard, netteté du bord, angle

void vertex() {
	vec4 seed = INSTANCE_CUSTOM; // hasard x, y, octave ; profondeur -1 (loin) à 1 (devant)
	float view_um = um_per_px * screen.y;
	float level = seed.z - log2(view_um / 100.0) / octaves;
	float turn = floor(level);
	float s = level - turn;
	float zoom = exp2(s * octaves);
	float depth = seed.w;
	float parallax = depth < 0.0 ? 1.0 + depth * 0.65 : 1.0 + depth * 0.8;
	vec2 cell_um = screen * 1.15 * um_per_px / zoom;
	vec2 wander = vec2(sin(clock * 0.21 + seed.x * 40.0), cos(clock * 0.17 + seed.y * 40.0)) * 1.6;
	vec2 lattice = fract(seed.xy + turn * vec2(0.37, 0.71)
			+ (wander + vec2(0.7, 0.35) * clock - camera_um * parallax) / cell_um) - 0.5;
	vec2 center = screen * 0.5 + lattice * screen * 1.15 * zoom;
	if (current_on) {
		// Méandres du courant : les particules voisines dérivent ensemble.
		vec2 at_um = ((center - screen * 0.5) * um_per_px + camera_um * parallax) / 100.0;
		center += screen.y * 0.035 * vec2(
				sin(at_um.y * 3.1 + clock * 0.33) + 0.5 * sin(at_um.x * 4.3 - clock * 0.21),
				cos(at_um.x * 2.7 - clock * 0.27) + 0.5 * cos(at_um.y * 5.1 + clock * 0.24));
	}
	float blur = abs(depth);
	float grain = 0.6 + 1.1 * fract(seed.x * 57.0 + seed.y * 31.0);
	float size = (1.5 * grain * zoom + 30.0 * blur * blur * (0.4 + 0.5 * zoom)) * screen.y / 1080.0;
	v_px = size;
	v_at = VERTEX * 1.3;
	VERTEX = center + VERTEX * 1.3 * size;
	float fade = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.8, 1.0, s));
	v_look = vec3(blur, fade / (1.0 + 11.0 * blur), fract(seed.x * 91.0));
	v_debris = vec4(0.0);
	if (debris) {
		float pick = fract(seed.x * 73.0 + seed.y * 19.0);
		float luck = fract(seed.y * 61.0 + seed.x * 7.0);
		float kind = pick < 0.52 ? 0.0 : (pick < 0.72 ? 1.0 : 2.0);
		float base = kind < 0.5 ? 9.0 : (kind < 1.5 ? 62.0 : 8.5);
		size = base * (0.6 + 0.8 * luck) * zoom * screen.y / 1080.0;
		float a = luck * 40.0 + clock * (luck - 0.5) * 0.12;
		v_at = v_at * vec2(1.0, kind > 0.5 && kind < 1.5 ? 0.40 : 1.0);
		v_px = size;
		VERTEX = center + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v_at * size;
		v_look = vec3(blur, fade * mix(0.85, 0.22, smoothstep(0.0, 0.7, blur)), v_look.z);
		v_debris = vec4(kind, luck, (1.0 + 13.0 * blur * blur) / size, a);
	}
}

vec4 organic_flake(vec2 at, float luck, float soft) {
	float a = atan(at.y, at.x);
	float edge = 0.78 + 0.16 * sin(3.0 * a + luck * 30.0) + 0.09 * sin(7.0 * a - luck * 50.0)
			+ 0.05 * sin(13.0 * a + luck * 80.0);
	float body = 1.0 - smoothstep(edge - soft - 0.08, edge + soft, length(at));
	vec2 q = at * 5.0 + luck * 20.0;
	float lumps = 0.5 + 0.5 * sin(q.x + 1.7 * sin(q.y * 1.3)) * sin(q.y * 1.4 + 1.3 * sin(q.x * 0.9));
	float cover = body * (0.22 + 0.42 * lumps);
	return vec4(mix(vec3(0.24, 0.19, 0.11), vec3(0.17, 0.20, 0.13), luck) * cover, cover);
}

// Fibre textile : un fil translucide, donc deux bords sombres et une âme claire.
vec4 fibre(vec2 at, float luck, float soft, float px, vec3 dye, float time) {
	float p1 = luck * 30.0 + time * 0.11;
	float mid = 0.16 * sin(2.3 * at.x + p1) + 0.07 * sin(5.2 * at.x - p1 * 1.7);
	float slope = 0.37 * cos(2.3 * at.x + p1) + 0.36 * cos(5.2 * at.x - p1 * 1.7);
	float d = abs(at.y - mid) / sqrt(1.0 + slope * slope);
	float width = 1.3 / px * (1.0 + luck);
	float ends = 1.0 - smoothstep(0.97 - soft, 1.0 + soft, abs(at.x));
	float body = (1.0 - smoothstep(width - soft * 0.5, width + soft, d)) * ends;
	body *= min(1.0, width / soft + 0.15);
	float core = 1.0 - smoothstep(0.0, width * 0.8 + soft * 0.4, d);
	return vec4(dye * (0.36 + 0.30 * core) * body, body * 0.55) * 0.75;
}

// Éclat de plastique : polygone plat à arêtes vives, à peine teinté.
vec4 shard(vec2 at, float luck, float soft, vec3 dye, float turned) {
	float d = -1.0;
	vec2 facing = vec2(0.0);
	for (int k = 0; k < 5; k++) {
		float a = (float(k) + 0.55 * sin(luck * 90.0 + float(k) * 2.4)) * TAU / 5.0;
		vec2 n = vec2(cos(a), sin(a));
		float side = dot(at, n) - (0.62 + 0.24 * sin(luck * 70.0 + float(k) * 3.1));
		if (side > d) {
			d = side;
			facing = n;
		}
	}
	float body = 1.0 - smoothstep(-soft, soft, d);
	float edge = body * exp(-pow((d + 0.09) / (0.07 + soft), 2.0));
	float c = cos(turned);
	float s = sin(turned);
	float lit = dot(facing, vec2(-0.72 * c - 0.69 * s, 0.72 * s - 0.69 * c));
	float cover = body * 0.26 + edge * (0.35 - 0.20 * lit);
	return vec4(dye * cover * 0.75 + vec3(0.9) * edge * max(lit, 0.0) * 0.55, cover);
}

void fragment() {
	if (debris) {
		float luck = v_debris.y;
		float soft = v_debris.z;
		// Teintures passées par les siècles : bleu, rose, blanc laiteux.
		float hue = fract(luck * 11.0);
		vec3 dye = hue < 0.45 ? vec3(0.33, 0.45, 0.55)
				: (hue < 0.70 ? vec3(0.62, 0.32, 0.36) : vec3(0.66, 0.70, 0.70));
		vec4 made;
		if (v_debris.x < 0.5) {
			made = organic_flake(v_at, luck, soft);
		} else if (v_debris.x < 1.5) {
			made = fibre(v_at, luck, soft, v_px, dye, clock);
		} else {
			made = shard(v_at, luck, soft, dye, v_debris.w);
		}
		COLOR = made * v_look.y;
	} else {
		float d = length(v_at);
		float edge = max(1.4 / v_px, 0.10 + 0.25 * v_look.x);
		float disc = 1.0 - smoothstep(1.0 - edge, 1.0 + edge * 0.4, d);
		// Hors foyer, un grain devient un disque pâle cerclé ; au foyer, un point sombre à coeur clair.
		float ring = exp(-pow((d - 0.80) / 0.16, 2.0));
		float dark = disc * mix(0.75, 0.42, v_look.x) + ring * 0.25;
		float bright = disc * mix(exp(-d * d * 7.0) * 0.8, 0.30, smoothstep(0.0, 0.5, v_look.x));
		vec3 warm = mix(vec3(0.10, 0.17, 0.17), vec3(0.24, 0.19, 0.10), v_look.z);
		float a = clamp(dark, 0.0, 1.0);
		COLOR = vec4(warm * a + vec3(0.95, 0.97, 0.86) * bright, a) * v_look.y;
	}
}
