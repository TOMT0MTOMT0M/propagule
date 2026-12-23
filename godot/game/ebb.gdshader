shader_type canvas_item;
// L'Étiage vu de dessus. Un seul relief (texture faite par `ebb.gd`, qui lit le même pour le
// jeu) : l'eau est ce qui passe sous le niveau. En baissant, elle découvre une boue luisante
// qui sèche et se fend. Lumière rasante venue de la berge. Cadre de 1920 x 1080.

uniform sampler2D ground : filter_linear, repeat_disable; // r : hauteur, g : pierre
uniform float level = 1.1;
uniform float clock = 0.0;
uniform float dawn = 0.0;
// Sillage (rempli par `ebb.gd`) : points passés, du plus récent au plus ancien.
uniform vec4 trail[24];      // xy : point ; zw : écartement d'un bras, en px/s
uniform vec2 trail_life[24]; // x : âge en secondes ; y : force
uniform int trail_count = 0;
uniform vec4 wake_box = vec4(0.0); // xy : coin bas, zw : coin haut du sillage
uniform vec4 rings[8];       // xy : centre ; z : âge ; w : force
uniform vec4 body = vec4(-500.0, -500.0, 1.0, 0.0); // xy : place ; zw : cap
uniform float presence = 1.0;
uniform vec3 shore = vec3(0.0); // xy : place de la trace mouillée ; z : force
uniform float swell = 0.0;      // inspiration en cours : la lumière monte

const vec2 FRAME = vec2(1920.0, 1080.0);
const vec3 SUN = vec3(0.78, -0.42, 0.46);
const float BANK = 1560.0;
// Ondes du sillage : pesanteur à l'échelle de l'image (px/s²), nombre d'onde le plus court
// (rad/px), ondelettes lancées entre deux points du trajet.
const float PULL = 5500.0;
const float SHORTEST = 0.17;
const int WAVELETS = 4;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 19.19));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	mat2 turn = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
	for (int i = 0; i < 4; i++) {
		s += a * noise(p);
		p = turn * p + 7.3;
		a *= 0.5;
	}
	return s;
}

// x : distance au grain le plus proche ; y : écart aux deux premiers (bord) ; z : hasard.
vec3 cells(vec2 p) {
	vec2 i = floor(p);
	float first = 9.0, second = 9.0, luck = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			float d = length(c + hash2(c) - p);
			if (d < first) {
				second = first;
				first = d;
				luck = hash(c + 3.7);
			} else if (d < second) {
				second = d;
			}
		}
	}
	return vec3(first, second - first, luck);
}

vec2 shape(vec2 p) {
	return texture(ground, p / FRAME).rg;
}

// Relief fin, en pixels de haut : bosses de boue, graviers, fentes de la vase sèche.
float detail(vec2 p, float dry, float rocky) {
	vec2 warp = vec2(fbm(p / 130.0), fbm(p / 130.0 + 31.0)) - 0.5;
	float h = fbm(p / 70.0 + warp) * 22.0 + fbm(p / 17.0) * 5.0;
	vec3 gravel = cells(p / 27.0 + warp * 3.5);
	float wide = mix(4.0, 26.0, fract(gravel.z * 31.0));
	h += step(0.88, gravel.z) * sqrt(max(1.0 - gravel.x * gravel.x * wide, 0.0)) * 6.0;
	if (dry > 0.001) {
		// Grandes plaques, puis petites : jamais deux fois la même taille.
		vec3 big = cells(p / 150.0 + warp * 1.6);
		vec3 small = cells(p / 58.0 + warp * 2.6 + 5.0);
		float split = (1.0 - smoothstep(0.0, 0.028 + 0.075 * dry, big.y)) * 15.0;
		split += (1.0 - smoothstep(0.0, 0.11 * dry, small.y)) * 6.0 * step(0.35, big.z);
		h += smoothstep(0.0, 0.4, big.y) * 7.0 * dry - split * dry;
	}
	if (rocky > 0.01) {
		h += (fbm(p / 26.0) * 34.0 + fbm(p / 7.0) * 6.0) * rocky;
	}
	return h;
}

float caustic(vec2 p) {
	vec2 w = vec2(fbm(p * 0.7 + clock * 0.12), fbm(p * 0.7 - clock * 0.10 + 9.0)) * 1.4;
	vec3 a = cells(p + w + vec2(clock * 0.16, clock * 0.05));
	return pow(1.0 - smoothstep(0.0, 0.34, a.y), 3.0);
}

float ripple(vec2 p) {
	return fbm(p / 115.0 + vec2(clock * 0.20, clock * 0.11)) + 0.5 * fbm(p / 47.0 - vec2(clock * 0.27, -clock * 0.16));
}

// Une crête et ses deux creux, en travers : x, sa hauteur ; y, sa pente.
vec2 fold(float off, float width) {
	float u = off / width;
	float bell = exp(-u * u);
	return vec2((1.0 - 1.4 * u * u) * bell, u * (1.4 * u * u - 2.4) * 2.0 * bell / width);
}

// Force qui reste à une vague, `life` : âge et force de départ.
float fading(vec2 life) {
	float late = clamp((life.x - 1.5) / 0.9, 0.0, 1.0);
	return life.y * exp(-life.x * 0.65) * (1.0 - late * late);
}

// Bras du V au plus près de la tête : une vague large, qui s'étale en s'effaçant.
void arm(vec2 p, vec2 a, vec2 b, vec2 la, vec2 lb, inout vec4 best) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0);
	vec2 away = p - a - ab * t;
	float off = length(away);
	float age = mix(la.x, lb.x, t);
	float width = 15.0 + age * 17.0;
	float amp = mix(la.y, lb.y, t) * 9.0 * smoothstep(0.08, 0.42, age) * exp(-age * 1.3) * (1.0 - smoothstep(1.3, 2.3, age));
	float reach = amp * exp(-off * off / (width * width));
	if (reach > best.w) {
		vec2 f = fold(off, width);
		best = vec4(away / max(off, 0.001) * f.y * amp, f.x * amp, reach);
	}
}

// Relief de l'eau dérangée : xy, sa pente ; z, sa hauteur en pixels ; w, l'eau trouble derrière.
// Trois choses s'ajoutent : les bras du V, le train d'ondes que chaque point du trajet a lancé
// (ondes longues plus rapides que les courtes : ce sont elles qui font les crêtes en échelon et
// les ondelettes entre les bras), et le bombement au-dessus du corps.
vec4 wake(vec2 p) {
	vec4 sum = vec4(0.0);
	if (all(greaterThan(p, wake_box.xy)) && all(lessThan(p, wake_box.zw))) {
		vec4 best = vec4(0.0);
		for (int i = 0; i < 23; i++) {
			if (i + 1 >= trail_count) {
				break;
			}
			vec2 la = trail_life[i];
			vec2 lb = trail_life[i + 1];
			if (la.y + lb.y < 0.02 || la.x > 2.4) {
				continue;
			}
			vec4 a = trail[i];
			vec4 b = trail[i + 1];
			arm(p, a.xy + a.zw * la.x, b.xy + b.zw * lb.x, la, lb, best);
			arm(p, a.xy - a.zw * la.x, b.xy - b.zw * lb.x, la, lb, best);
			// Nuage de vase le long du trajet.
			vec2 ab = b.xy - a.xy;
			float t = clamp(dot(p - a.xy, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0);
			vec2 l = mix(la, lb, t);
			vec2 away = p - a.xy - ab * t;
			float wide = 15.0 + l.x * 24.0;
			sum.w = max(sum.w, l.y * exp(-dot(away, away) / (wide * wide)) * exp(-l.x * 0.7) * smoothstep(0.0, 0.25, l.x) * (1.0 - smoothstep(1.3, 2.4, l.x)));
			float share = (lb.x - la.x) / float(WAVELETS);
			for (int k = 0; k < WAVELETS; k++) {
				float f = (float(k) + 0.5) / float(WAVELETS);
				vec2 life = mix(la, lb, f);
				vec2 d = p - mix(a.xy, b.xy, f);
				float r = sqrt(dot(d, d) + 400.0);
				float wave = PULL * life.x * life.x / (4.0 * r * r);
				float band = wave / SHORTEST;
				float amp = fading(life) * share * wave * wave * wave * exp(-band * band) * 23000.0;
				float turn = wave * r;
				sum.z += amp * cos(turn);
				sum.xy += amp * sin(turn) * wave / r * d;
			}
		}
		sum.xyz += best.xyz;
	}
	for (int i = 0; i < 8; i++) {
		vec4 ring = rings[i];
		if (ring.w <= 0.0) {
			continue;
		}
		vec2 away = p - ring.xy;
		float r = length(away);
		vec2 f = fold(r - (12.0 + ring.z * 62.0), 9.0 + ring.z * 9.0);
		float amp = ring.w * 2.6 * exp(-ring.z * 1.3) * (1.0 - smoothstep(1.4, 2.2, ring.z));
		sum.xyz += vec3(away / max(r, 0.001) * f.y, f.x) * amp;
	}
	// L'eau poussée par le dos : un dôme allongé, plus haut quand elle force.
	vec2 q = (p - body.xy) * mat2(vec2(body.z, body.w), vec2(-body.w, body.z));
	vec2 size = vec2(74.0, 44.0);
	float dome = 9.0 * trail_life[0].y * presence * exp(-dot(q / size, q / size));
	vec2 fall = -2.0 * dome * q / (size * size);
	sum.xyz += vec3(body.zw * fall.x + vec2(-body.w, body.z) * fall.y, dome);
	return sum;
}

// L'ombre sous la surface : un fuseau flou qui ondule, sans contour ni détail.
float shadow_shape(vec2 p) {
	vec2 q = p - body.xy;
	vec2 heading = body.zw;
	vec2 local = vec2(dot(q, heading), dot(q, vec2(-heading.y, heading.x)));
	float back = smoothstep(25.0, -70.0, local.x);
	local.y += sin(local.x * 0.045 + clock * 7.0) * 9.0 * back * (0.35 + 0.65 * trail_life[0].y);
	vec2 trunk = (local - vec2(8.0, 0.0)) / vec2(45.0, 27.0);
	vec2 tail = (local + vec2(38.0, 0.0)) / vec2(36.0, 12.0);
	return (1.0 - (1.0 - exp(-dot(trunk, trunk))) * (1.0 - 0.65 * exp(-dot(tail, tail)))) * presence;
}

void fragment() {
	vec2 p = UV * FRAME;
	vec2 g = shape(p);
	float edge_grain = (fbm(p / 31.0) - 0.5) * 0.045;
	float depth = level - g.r + edge_grain;
	float wet = smoothstep(-0.004, 0.006, depth);

	// Sous l'eau, le fond se voit dévié par les rides.
	vec2 slope = vec2(0.0);
	if (depth > 0.0) {
		float r0 = ripple(p);
		slope = vec2(ripple(p + vec2(3.0, 0.0)) - r0, ripple(p + vec2(0.0, 3.0)) - r0) * 3.0;
	}
	vec4 waves = wake(p);
	vec2 at = p + (slope * 130.0 + waves.xy * 26.0) * clamp(depth * 4.0, 0.0, 1.0);
	vec2 here = shape(at);
	float above = max(here.r - level, 0.0);
	float dry = smoothstep(0.05, 0.34, above) * (1.0 - smoothstep(BANK - 20.0, BANK + 30.0, at.x));
	float rocky = here.g;

	float h0 = detail(at, dry, rocky);
	float hx = detail(at + vec2(2.0, 0.0), dry, rocky);
	float hy = detail(at + vec2(0.0, 2.0), dry, rocky);
	float big_x = shape(at + vec2(6.0, 0.0)).g - rocky;
	float big_y = shape(at + vec2(0.0, 6.0)).g - rocky;
	vec3 n = normalize(vec3(-(hx - h0) / 2.0 - big_x * 9.0, -(hy - h0) / 2.0 - big_y * 9.0, 1.0));
	vec3 sun = normalize(SUN);
	float lit = max(dot(n, sun), 0.0);

	// Matière : vase brune, limon pâle en séchant, veines et grains.
	float patch = fbm(at / 230.0);
	vec3 soaked = mix(vec3(0.085, 0.066, 0.045), vec3(0.16, 0.125, 0.075), patch);
	vec3 parched = mix(vec3(0.40, 0.31, 0.20), vec3(0.55, 0.46, 0.32), fbm(at / 90.0));
	vec3 albedo = mix(soaked, parched, smoothstep(0.02, 0.36, above));
	albedo *= 0.80 + 0.40 * noise(at / 3.0);
	vec3 film = mix(vec3(0.10, 0.17, 0.04), vec3(0.23, 0.26, 0.07), noise(at / 9.0));
	albedo = mix(albedo, film, smoothstep(0.56, 0.72, fbm(at / 120.0 + 4.0)) * (1.0 - dry) * 0.8);
	vec3 gravel = cells(at / 27.0 + (vec2(fbm(at / 130.0), fbm(at / 130.0 + 31.0)) - 0.5) * 3.5);
	float wide = mix(4.0, 26.0, fract(gravel.z * 31.0));
	float pebble = step(0.88, gravel.z) * smoothstep(0.0, 0.5, 1.0 - gravel.x * gravel.x * wide);
	albedo = mix(albedo, mix(vec3(0.20, 0.19, 0.17), vec3(0.42, 0.36, 0.26), fract(gravel.z * 17.0)), pebble * 0.8);
	// Pierres et berge.
	float bank = smoothstep(-26.0, 30.0, at.x - BANK + (fbm(at / 60.0) - 0.5) * 90.0);
	float stone = max(smoothstep(0.03, 0.22, rocky), bank);
	vec3 rock = mix(vec3(0.15, 0.145, 0.13), vec3(0.34, 0.31, 0.25), fbm(at / 41.0));
	rock += vec3(0.16) * step(0.82, noise(at / 4.0));
	albedo = mix(albedo, rock, stone);
	// Mousse : coussins de petites billes, éclairées une à une.
	float where_moss = smoothstep(0.50, 0.62, fbm(at / 105.0 + 11.0)) * stone;
	vec3 tuft = cells(at / 9.0);
	float dome = 1.0 - clamp(tuft.x * 1.3, 0.0, 1.0);
	vec3 moss = mix(vec3(0.035, 0.085, 0.015), vec3(0.24, 0.36, 0.06), dome * (0.5 + tuft.z * 0.7));
	albedo = mix(albedo, moss, where_moss);

	float cavity = clamp(0.55 + (h0 - 12.0) / 34.0, 0.35, 1.1);
	vec3 col = albedo * (vec3(0.30, 0.38, 0.46) * cavity + vec3(2.15, 1.72, 1.18) * lit);

	// Boue fraîche : elle brille.
	float gloss = (1.0 - smoothstep(0.0, 0.17, above)) * (1.0 - stone * 0.6);
	vec3 half_way = normalize(sun + vec3(0.0, 0.0, 1.0));
	vec3 glossy_n = normalize(n + vec3(0.0, 0.0, 0.6));
	col += vec3(1.0, 0.90, 0.68) * pow(max(dot(glossy_n, half_way), 0.0), 90.0) * gloss * 1.5 * (1.0 - wet);
	col += vec3(0.16, 0.20, 0.24) * pow(1.0 - n.z, 1.5) * gloss * (1.0 - wet);

	if (wet > 0.0) {
		float deep = clamp(depth / 0.45, 0.0, 1.0);
		// Le fond se noie dans un voile : la mise au point est sur la cellule.
		vec3 silt = mix(vec3(0.20, 0.25, 0.17), vec3(0.34, 0.36, 0.24), fbm(at / 90.0 + 2.0)) * (0.7 + 0.6 * fbm(at / 210.0));
		silt = mix(silt, rock * 1.3, stone);
		vec3 soft_bed = mix(col, silt, smoothstep(0.02, 0.22, depth) * 0.72);
		vec3 under = soft_bed * mix(vec3(0.62, 0.92, 0.86), vec3(0.14, 0.40, 0.45), deep);
		under = mix(under, vec3(0.012, 0.075, 0.085), deep * 0.78);
		float light = caustic(at / 96.0) * 0.55 + caustic(at / 57.0 + 4.0) * 0.20;
		// Une crête rassemble la lumière sur le fond, un creux la disperse ; la vase la mange.
		float murk = clamp(waves.w * (0.55 + 0.9 * fbm(at / 38.0 + vec2(clock * 0.15, 0.0))), 0.0, 1.0);
		light *= clamp(1.0 + waves.z * 0.35, 0.2, 2.6) * (1.0 - 0.75 * murk);
		under += vec3(0.55, 0.80, 0.55) * light * (0.42 - 0.34 * deep) * smoothstep(0.0, 0.05, depth);
		under = mix(under, vec3(0.115, 0.135, 0.085) * (0.8 + 0.5 * fbm(at / 24.0)), murk * 0.70);
		// Le ciel se mire sur les rides, et le soleil y pétille.
		vec3 surface = normalize(vec3(-slope * 7.0 - waves.xy * 0.55, 1.0));
		float sky = smoothstep(0.35, 0.75, fbm(p / 260.0 + surface.xy * 2.0 + vec2(clock * 0.03, 0.0)));
		under += vec3(0.20, 0.34, 0.42) * sky * (0.10 + 0.16 * deep);
		under += vec3(1.3, 1.15, 0.80) * pow(max(dot(surface, half_way), 0.0), 900.0) * 0.45;
		// Matière en suspension, sur deux profondeurs.
		for (int k = 0; k < 2; k++) {
			vec2 q = (p + vec2(clock * (9.0 + 7.0 * float(k)), sin(clock * 0.6) * 8.0)) / (34.0 + 30.0 * float(k));
			vec2 c = floor(q);
			float mote = smoothstep(0.09, 0.0, length(fract(q) - 0.2 - 0.6 * hash2(c))) * step(0.82, hash(c + 9.0));
			under += vec3(0.45, 0.62, 0.45) * mote * 0.35;
		}
		// Le flanc tourné vers le jour prend le ciel, l'autre laisse voir le noir de l'eau. Les
		// rides du vent hachent la crête : jamais un trait continu.
		float facing = -dot(waves.xy, normalize(sun.xy));
		float chop = 0.55 + 0.9 * noise(p / 13.0 + slope * 30.0 + clock * 0.4);
		float edge = smoothstep(0.0, 0.05, depth);
		under *= 1.0 - edge * (0.72 * clamp(-facing * 1.1, 0.0, 1.0) + 0.25 * clamp(-waves.z * 0.12, 0.0, 1.0));
		under += vec3(0.32, 0.45, 0.44) * chop * edge * (0.85 * pow(clamp(facing, 0.0, 1.2), 1.2) + 0.50 * clamp(waves.z * 0.11, 0.0, 1.0));
		col = mix(col, under, wet);
	}
	// Dans la vase, le passage laisse un sillon.
	col *= 1.0 - 0.35 * waves.w * (1.0 - wet);
	// Ménisque : un filet clair au bord, doublé d'une ombre.
	col += vec3(0.80, 0.90, 0.70) * exp(-abs(depth - 0.007) * 190.0) * (0.05 + 0.50 * smoothstep(0.35, 0.8, noise(p / 43.0 - clock * 0.5)));
	col *= 1.0 - 0.28 * exp(-abs(depth + 0.014) * 160.0);

	// La créature : une ombre, vue à travers les rides. Dans la vase, un dos mouillé à peine.
	float shade = shadow_shape(p + slope * 90.0 + waves.xy * 5.0);
	col = mix(col, vec3(0.004, 0.014, 0.015), shade * mix(0.62, 0.90, wet));
	col += vec3(0.70, 0.62, 0.42) * shade * smoothstep(0.80, 0.96, noise(p / 4.0 + clock * 0.6)) * 0.25 * (1.0 - wet);
	// Trace mouillée sur la grève.
	if (shore.z > 0.0) {
		float reach = length(p - shore.xy) + (noise(p / 7.0) - 0.5) * 18.0;
		float damp = (1.0 - smoothstep(9.0, 30.0, reach)) * shore.z;
		col *= 1.0 - 0.34 * damp;
		col += vec3(1.0, 0.90, 0.66) * damp * smoothstep(0.72, 0.92, noise(p / 3.0 + clock * 0.7)) * 0.30;
	}

	// L'objectif : un soleil jaune sur la berge.
	float lip = exp(-pow((p.x - BANK + 6.0 + (fbm(p / 60.0) - 0.5) * 70.0) / 34.0, 2.0));
	col += vec3(1.0, 0.72, 0.16) * lip * (0.20 + 0.09 * sin(clock * 3.0 + p.y / 110.0) + 0.45 * swell) * (1.0 - dawn);
	col += vec3(0.50, 0.34, 0.12) * swell * smoothstep(700.0, 1800.0, p.x) * (0.34 + 0.06 * sin(clock * 6.0));
	// Rais rasants et brume d'air au-delà de la berge.
	float slant = (p.y + p.x * 0.52) / 170.0;
	float ray = smoothstep(0.1, 1.0, noise(vec2(slant * 0.6, clock * 0.09)) * noise(vec2(slant * 1.4 + p.x / 900.0, 4.0 - clock * 0.06)) * 1.6);
	col += vec3(0.60, 0.44, 0.20) * ray * smoothstep(700.0, 2000.0, p.x) * 0.38;
	col = mix(col, vec3(1.05, 0.82, 0.52), smoothstep(BANK + 80.0, 2150.0, p.x) * 0.55);

	// Profondeur de champ et vignette ; l'aube les chasse.
	float far = length((UV - 0.5) * vec2(1.30, 1.0));
	col *= 1.0 - 0.60 * smoothstep(0.30, 0.95, far) * (1.0 - 0.8 * dawn);
	col = col / (1.0 + col * 0.18) * 1.14;
	col = mix(col, col * vec3(1.35, 1.15, 0.92) + vec3(0.10, 0.075, 0.035), dawn);
	COLOR = vec4(col, 1.0);
}
