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
// Vestiges : deux ou trois débris humains, bien plus grands (fil synthétique, éclat de verre).
uniform bool vestige = false;
// Reliques en décor, un peu sous le plan : bulles d'oxygène, diatomées, grains de pollen.
uniform bool relics = false;
// Bancs de bâtonnets : COLOR porte la place de chacun dans son banc.
uniform bool rods = false;
uniform float player_px = 140.0; // rayon du joueur à l'écran, au centre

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
	// Agitation brownienne : les grains de l'eau ne tiennent pas en place.
	center += screen.y / 1080.0 * 2.2 * vec2(
			sin(clock * (4.0 + 3.0 * seed.x) + seed.y * 80.0),
			cos(clock * (3.4 + 3.0 * seed.y) + seed.x * 70.0));
	// La mise au point respire : les plans hors foyer s'adoucissent puis se reprennent.
	float blur = clamp(abs(depth) * (1.0 + 0.18 * sin(clock * 0.37)), 0.0, 1.0);
	float grain = 0.6 + 1.1 * fract(seed.x * 57.0 + seed.y * 31.0);
	float size = (1.5 * grain * zoom + 30.0 * blur * blur * (0.4 + 0.5 * zoom)) * screen.y / 1080.0;
	v_px = size;
	v_at = VERTEX * 1.3;
	VERTEX = center + VERTEX * 1.3 * size;
	float fade = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.8, 1.0, s));
	v_look = vec3(blur, fade / (1.0 + 11.0 * blur), fract(seed.x * 91.0));
	v_debris = vec4(0.0);
	if (rods) {
		vec4 member = COLOR;
		float unit = screen.y / 1080.0 * zoom;
		float turning = clock * (0.10 + 0.20 * seed.x) * (seed.y > 0.5 ? 1.0 : -1.0);
		vec2 place = member.xy - 0.5;
		place = mat2(vec2(cos(turning), sin(turning)), vec2(-sin(turning), cos(turning))) * place;
		vec2 at = center + place * vec2(210.0, 120.0) * unit;
		at += 4.0 * unit * vec2(sin(clock * 5.0 + member.z * 40.0), cos(clock * 4.3 + member.z * 60.0));
		// Au passage du joueur, le banc s'écarte et tourbillonne.
		vec2 gap = at - screen * 0.5;
		float near = 1.0 - smoothstep(player_px, player_px * 3.0, length(gap));
		float swirl = near * 1.1;
		gap = mat2(vec2(cos(swirl), sin(swirl)), vec2(-sin(swirl), cos(swirl))) * gap;
		at = screen * 0.5 + gap + normalize(gap + 1e-3) * near * player_px * 0.55;
		float a = turning + 1.57 + (member.z - 0.5) * 1.4 + 0.25 * sin(clock * 2.0 + member.z * 30.0);
		a = mix(a, atan(gap.y, gap.x) + 1.57, near);
		size = (5.5 + 3.5 * member.w) * unit;
		v_at *= vec2(1.0, 0.42);
		v_px = size;
		VERTEX = at + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v_at * size;
		v_look = vec3(blur, 0.42 * fade / (1.0 + 2.5 * blur), member.z);
	} else if (relics) {
		float kind = float(INSTANCE_ID % 3);
		float luck = fract(seed.y * 43.0 + seed.x * 11.0);
		float base = kind < 0.5 ? 17.0 : (kind < 1.5 ? 46.0 : 21.0);
		size = base * (0.55 + 0.75 * luck) * zoom * screen.y / 1080.0;
		float a = luck * 40.0 + clock * (luck - 0.5) * 0.10;
		v_px = size;
		VERTEX = center + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v_at * size;
		v_look = vec3(blur, fade * mix(0.9, 0.35, smoothstep(0.0, 0.6, blur)), v_look.z);
		v_debris = vec4(kind, luck, (1.0 + 9.0 * blur * blur) / size, a);
	} else if (debris) {
		float pick = fract(seed.x * 73.0 + seed.y * 19.0);
		float luck = fract(seed.y * 61.0 + seed.x * 7.0);
		float kind = pick < 0.52 ? 0.0 : (pick < 0.72 ? 1.0 : 2.0);
		if (vestige) {
			kind = INSTANCE_ID % 2 == 0 ? 1.0 : 2.0;
		}
		float base = kind < 0.5 ? 9.0 : (kind < 1.5 ? 62.0 : 8.5);
		size = base * (0.6 + 0.8 * luck) * zoom * screen.y / 1080.0 * (vestige ? 2.5 : 1.0);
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

// Bulle de gaz : au microscope, une paroi presque noire et un coeur qui concentre la lampe.
vec4 bubble(vec2 at, float soft) {
	float d = length(at);
	float body = 1.0 - smoothstep(0.95 - soft, 0.95 + soft, d);
	float wall = body * smoothstep(0.55 - soft, 0.80, d);
	float heart = body * exp(-pow(length(at - vec2(0.10, 0.10)) / 0.26, 2.0));
	float inner = exp(-pow((d - 0.48) / (0.04 + soft), 2.0)) * body;
	float cover = wall * 0.85 + body * 0.06 + inner * 0.18;
	return vec4(vec3(0.07, 0.14, 0.17) * cover + vec3(0.95, 0.98, 0.92) * heart * 0.8, cover);
}

// Diatomée : frustule de silice en navette, fente centrale, stries fines, deux plastes.
vec4 diatom(vec2 at, float soft) {
	float half_width = 0.30 * (1.0 - pow(min(abs(at.x), 1.0), 2.0));
	float d = abs(at.y) - half_width;
	float body = (1.0 - smoothstep(-soft, soft, d)) * step(abs(at.x), 1.0);
	float wall = exp(-pow((d + 0.02) / (0.025 + soft), 2.0)) * step(abs(at.x), 0.99);
	float striae = body * smoothstep(0.4, 0.9, sin(at.x * 52.0)) * smoothstep(0.05, 0.14, abs(at.y))
			* (1.0 - smoothstep(0.03, 0.09, soft));
	float slit = body * exp(-pow(at.y / (0.018 + soft), 2.0)) * smoothstep(0.08, 0.16, abs(at.x));
	float plast = body * exp(-pow((abs(at.x) - 0.42) / 0.24, 2.0) - pow(at.y / 0.13, 2.0));
	float cover = min(body * 0.14 + wall * 0.75 + striae * 0.30 + slit * 0.5 + plast * 0.4, 1.0);
	vec3 tone = mix(vec3(0.16, 0.24, 0.20), vec3(0.28, 0.33, 0.16), clamp(plast * 2.0, 0.0, 1.0));
	return vec4(tone * cover + vec3(0.9, 0.94, 0.9) * body * exp(-pow((d + 0.07) / 0.03, 2.0)) * 0.3, cover);
}

// Grain de pollen : exine épaisse hérissée de pointes, pores ronds.
vec4 pollen(vec2 at, float luck, float soft) {
	float a = atan(at.y, at.x);
	float spikes = pow(abs(sin(a * (8.0 + floor(luck * 5.0)))), 6.0);
	float d = length(at) - 0.68 - 0.09 * spikes;
	float body = 1.0 - smoothstep(-soft, soft, d);
	float wall = body * smoothstep(-0.24, -0.08, d);
	float pores = 0.0;
	for (int k = 0; k < 3; k++) {
		float b = float(k) * 2.1 + luck * 30.0;
		pores += exp(-pow((length(at - vec2(cos(b), sin(b)) * 0.34) - 0.11) / (0.03 + soft), 2.0));
	}
	float grain = 0.5 + 0.5 * sin(at.x * 23.0 + sin(at.y * 17.0)) * sin(at.y * 21.0);
	float cover = min(body * (0.22 + 0.16 * grain) + wall * 0.55 + pores * body * 0.3, 1.0);
	float shine = body * exp(-dot(at + vec2(0.18), at + vec2(0.18)) * 9.0);
	return vec4(vec3(0.34, 0.30, 0.22) * cover + vec3(0.92, 0.93, 0.86) * shine * 0.3, cover);
}

void fragment() {
	if (relics) {
		float soft = v_debris.z;
		vec4 made = v_debris.x < 0.5 ? bubble(v_at, soft)
				: (v_debris.x < 1.5 ? diatom(v_at, soft) : pollen(v_at, v_debris.y, soft));
		COLOR = made * v_look.y;
	} else if (rods) {
		float soft = 1.2 / v_px + 0.25 * v_look.x;
		float d = length(vec2(max(abs(v_at.x) - 0.75, 0.0), v_at.y)) - 0.27;
		float body = 1.0 - smoothstep(-soft, soft, d);
		float wall = body * exp(-pow((d + 0.07) / (0.08 + soft * 0.5), 2.0));
		float a = body * 0.24 + wall * 0.55;
		vec3 core = vec3(0.86, 0.95, 0.84) * body * (1.0 - smoothstep(-0.20, -0.02, d)) * 0.34;
		COLOR = vec4(vec3(0.10, 0.20, 0.19) * a + core, a) * v_look.y;
	} else if (debris) {
		float luck = v_debris.y;
		float soft = v_debris.z;
		// Teintures passées par les siècles : bleu, rose, blanc laiteux.
		float hue = fract(luck * 11.0);
		vec3 dye = hue < 0.45 ? vec3(0.33, 0.45, 0.55)
				: (hue < 0.70 ? vec3(0.46, 0.38, 0.52) : vec3(0.66, 0.70, 0.70));
		if (vestige) {
			// Verre roulé vert bouteille, fil bleu passé.
			dye = v_debris.x < 1.5 ? vec3(0.22, 0.42, 0.62) : vec3(0.30, 0.56, 0.42);
		}
		vec4 made;
		if (v_debris.x < 0.5) {
			made = organic_flake(v_at, luck, soft);
		} else if (v_debris.x < 1.5) {
			made = fibre(v_at, luck, soft, v_px, dye, clock);
		} else {
			made = shard(v_at, luck, soft, dye, v_debris.w);
			if (vestige) {
				// Éclat colonisé : un voile vert par plaques, et des bactéries posées dessus.
				float inside = smoothstep(0.02, 0.2, made.a);
				float patch = smoothstep(0.05, 0.6, sin(v_at.x * 4.3 + luck * 20.0)
						* sin(v_at.y * 5.1 - luck * 9.0) + 0.3 * sin(v_at.x * 11.0 + v_at.y * 7.0));
				vec2 cell = fract(v_at * 6.0 + 0.3 * sin(v_at.yx * 9.0)) - 0.5;
				float bug = (1.0 - smoothstep(0.10, 0.26, length(cell * vec2(1.0, 2.0)))) * patch;
				float film = inside * min(patch * 0.55 + bug * 0.6, 1.0);
				made = made * (1.0 - film) + vec4(mix(vec3(0.16, 0.34, 0.16), vec3(0.08, 0.16, 0.10), bug), 1.0) * film;
			}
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
		COLOR = vec4(warm * a + vec3(0.95, 0.97, 0.86) * bright, a) * v_look.y * 0.7;
	}
}
