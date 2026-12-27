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

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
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

// Grain posé dans sa case (jamais à cheval : une seule case à lire). xy : écart à son centre,
// en cases ; zw : hasards.
vec4 grain(vec2 q) {
	vec2 c = floor(q);
	return vec4(q - c - 0.34 - 0.32 * hash2(c), hash2(c + 17.3));
}

// Caillou : x, son dôme (0 à 1) ; y, son hasard. `often` : part des cases occupées.
vec2 pebble_at(vec2 q, float often) {
	vec4 g = grain(q);
	float radius = 0.16 + 0.17 * g.w * g.w;
	vec2 d = g.xy / radius * vec2(0.85 + 0.3 * g.w, 1.15);
	return vec2(step(g.z, often) * max(1.0 - dot(d, d), 0.0), g.z / often);
}

// Feuille morte : x, sa forme ; y, sa nervure ; z, son hasard.
vec3 leaf_at(vec2 q, float often) {
	vec4 g = grain(q);
	float a = g.w * 6.283;
	vec2 d = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * g.xy;
	float half_wide = 0.15 * (1.0 - d.x * d.x / 0.11);
	float on = step(g.z, often) * smoothstep(0.0, 0.025, half_wide - abs(d.y)) * step(abs(d.x), 0.33);
	return vec3(on, on * (1.0 - smoothstep(0.004, 0.022, abs(d.y))), g.z / often);
}

// Relief fin, en pixels de haut : bosses de boue, graviers, fentes de la vase sèche (`split` :
// la profondeur de la fente, de 0 à 1), pierraille et touffes de la berge.
float detail(vec2 p, vec2 warp, float dry, float rocky, out float split) {
	float h = fbm(p / 70.0 + warp) * 22.0 + fbm(p / 17.0) * 5.0;
	h += sqrt(pebble_at(p / 25.0 + warp * 3.5, 0.13).x) * 4.5;
	split = 0.0;
	if (dry > 0.001) {
		// Grandes plaques, puis petites : jamais deux fois la même taille.
		vec3 big = cells(p / 135.0 + warp * 2.2);
		vec3 small = cells(p / 52.0 + warp * 3.2 + 5.0);
		float wide_gap = 1.0 - smoothstep(0.0, 0.022 + 0.028 * dry, big.y);
		float thin_gap = (1.0 - smoothstep(0.0, 0.055 * dry, small.y)) * step(0.35, big.z);
		split = clamp(wide_gap + thin_gap * 0.7, 0.0, 1.0) * smoothstep(0.0, 0.4, dry);
		// La croûte sèche est plate : des plaques, et des fentes fines entre elles.
		h = mix(h, 14.0, 0.7 * smoothstep(0.0, 0.5, dry));
		h -= (wide_gap * 7.0 + thin_gap * 3.0) * dry;
	}
	if (rocky > 0.01) {
		h += (fbm(p / 26.0) * 34.0 + fbm(p / 7.0) * 6.0) * rocky;
	}
	if (p.x > BANK - 70.0) {
		float on = smoothstep(BANK - 70.0, BANK + 10.0, p.x);
		h += (sqrt(pebble_at(p / 44.0 + warp * 2.0, 0.34).x) * 11.0 + sqrt(pebble_at(p / 16.0 + 7.7, 0.45).x) * 4.0
				+ noise(p / 9.0) * 4.0) * on;
	}
	return h;
}

float caustic(vec2 p, vec2 bend) {
	vec3 a = cells(p + bend + vec2(clock * 0.16, clock * 0.05));
	float line = 1.0 - smoothstep(0.0, 0.30, a.y);
	return line * line * line * (0.30 + 1.35 * smoothstep(0.34, 0.78, a.x));
}

// Coussins de tailles inégales : x, le bombé ; y, le hasard.
vec2 clumps(vec2 p) {
	vec2 q = p + (vec2(noise(p / 12.0), noise(p / 12.0 + 5.0)) - 0.5) * 15.0;
	vec3 large = cells(q / 19.0);
	vec3 small = cells(q / 7.5 + 3.0);
	float a = (1.0 - clamp(large.x * (0.95 + 1.3 * large.z), 0.0, 1.0));
	float b = (1.0 - clamp(small.x * 1.25, 0.0, 1.0)) * 0.7;
	return vec2(max(a, b), a > b ? large.z : small.z);
}

// Le fond des hauts-fonds : sable ridé, vase, brins d'algues, galets, feuilles mortes.
vec3 bed(vec2 at, vec2 warp, float grit) {
	float sandy = smoothstep(0.40, 0.56, noise(at / 190.0 + warp * 2.0 + 19.0));
	vec2 way = vec2(0.93, 0.36);
	float phase = dot(at, way) / 38.0 + warp.x * 4.5 + noise(at / 58.0) * 1.2;
	float saw = fract(phase) * 2.0 - 1.0;
	float crest = saw * saw;
	vec3 sand = mix(vec3(0.23, 0.23, 0.15), vec3(0.58, 0.53, 0.33), crest) * (1.0 + saw * 0.24);
	vec3 mud = mix(vec3(0.11, 0.12, 0.075), vec3(0.23, 0.21, 0.12), noise(at / 37.0));
	vec3 col = mix(mud, sand, sandy) * (0.78 + 0.44 * grit);
	vec2 along = vec2(dot(at, way) / 36.0, dot(at, vec2(-way.y, way.x)) / 4.5);
	float weed = smoothstep(0.50, 0.68, noise(at / 100.0 + 3.0)) * smoothstep(0.40, 0.72, noise(along + warp * 11.0));
	col = mix(col, mix(vec3(0.06, 0.17, 0.05), vec3(0.19, 0.27, 0.07), grit), weed * 0.85);
	vec2 stone = pebble_at(at / 24.0 + warp * 3.0 + 2.0, 0.22);
	col *= 1.0 - 0.3 * pebble_at((at + vec2(-4.0, 3.0)) / 24.0 + warp * 3.0 + 2.0, 0.22).x;
	col = mix(col, mix(vec3(0.19, 0.22, 0.21), vec3(0.56, 0.52, 0.38), stone.y) * (0.6 + 0.6 * stone.x), step(0.01, stone.x) * smoothstep(0.0, 0.3, stone.x));
	vec3 leaf = leaf_at(at / 62.0 + warp * 1.3, 0.30);
	col *= 1.0 - 0.28 * leaf_at((at + vec2(-6.0, 4.0)) / 62.0 + warp * 1.3, 0.30).x * (1.0 - leaf.x);
	vec3 dead = mix(vec3(0.17, 0.12, 0.055), vec3(0.33, 0.28, 0.13), leaf.z) * (0.85 + 0.3 * grit);
	col = mix(col, dead * (1.0 + 0.5 * leaf.y), leaf.x);
	return col;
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
	vec2 at = p + (slope * 55.0 + waves.xy * 26.0) * clamp(depth * 4.0, 0.0, 1.0);
	vec2 here = shape(at);
	float above = max(here.r - level, 0.0);
	float dry = smoothstep(0.04, 0.24, above) * (1.0 - smoothstep(BANK - 20.0, BANK + 30.0, at.x)) * (1.0 - smoothstep(0.02, 0.15, here.g));
	float rocky = here.g;

	vec2 warp = vec2(fbm(at / 130.0), fbm(at / 130.0 + 31.0)) - 0.5;
	float split, unused_x, unused_y;
	float h0 = detail(at, warp, dry, rocky, split);
	float hx = detail(at + vec2(2.0, 0.0), warp, dry, rocky, unused_x);
	float hy = detail(at + vec2(0.0, 2.0), warp, dry, rocky, unused_y);
	float big_x = shape(at + vec2(6.0, 0.0)).g - rocky;
	float big_y = shape(at + vec2(0.0, 6.0)).g - rocky;
	vec3 n = normalize(vec3(-(hx - h0) / 2.0 - big_x * 9.0, -(hy - h0) / 2.0 - big_y * 9.0, 1.0));
	vec3 sun = normalize(SUN);
	float lit = max(dot(n, sun), 0.0);

	// Trois boues : vase luisante, croûte pâle fendue, film d'algues vert à brun.
	float patch = fbm(at / 230.0);
	float grit = noise(at / 3.0);
	float ragged = fbm(at / 44.0 + 8.0) - 0.47;
	float crust = smoothstep(0.10, 0.17, above + ragged * 0.30);
	vec3 soaked = mix(vec3(0.070, 0.052, 0.036), vec3(0.165, 0.120, 0.068), patch);
	vec3 parched = mix(vec3(0.37, 0.31, 0.23), vec3(0.60, 0.53, 0.40), fbm(at / 90.0));
	parched *= 0.86 + 0.28 * noise(at / 14.0);
	vec3 albedo = mix(soaked, parched, crust);
	albedo *= 0.80 + 0.40 * grit;
	albedo *= 1.0 - 0.68 * split;
	float filmy = smoothstep(0.50, 0.60, fbm(at / 105.0 + 4.0) + ragged * 0.35) * (1.0 - smoothstep(0.10, 0.30, above));
	float hairs = noise(vec2(at.x / 11.0, at.y / 5.0) + warp * 38.0);
	vec3 film = mix(vec3(0.075, 0.180, 0.035), vec3(0.27, 0.31, 0.07), hairs);
	film = mix(film, vec3(0.19, 0.13, 0.055) * (0.7 + 0.6 * hairs), smoothstep(0.02, 0.17, above + ragged * 0.2));
	albedo = mix(albedo, film, filmy * (1.0 - split) * 0.92);
	vec2 stone_bit = pebble_at(at / 25.0 + warp * 3.5, 0.13);
	albedo = mix(albedo, mix(vec3(0.20, 0.19, 0.17), vec3(0.44, 0.40, 0.33), stone_bit.y) * (0.85 + 0.3 * grit), smoothstep(0.0, 0.4, stone_bit.x) * 0.9);

	// Berge : terre, graviers, litière.
	float bank = smoothstep(-26.0, 30.0, at.x - BANK + (fbm(at / 60.0) - 0.5) * 90.0);
	if (bank > 0.0) {
		vec3 earth = mix(vec3(0.115, 0.080, 0.052), vec3(0.265, 0.200, 0.135), smoothstep(0.3, 0.7, fbm(at / 48.0)));
		earth *= 0.70 + 0.60 * noise(at / 5.0);
		vec2 big_stone = pebble_at(at / 44.0 + warp * 2.0, 0.34);
		vec2 small_stone = pebble_at(at / 16.0 + 7.7, 0.45);
		earth = mix(earth, mix(vec3(0.17, 0.16, 0.15), vec3(0.42, 0.39, 0.34), small_stone.y), smoothstep(0.0, 0.35, small_stone.x));
		earth = mix(earth, mix(vec3(0.21, 0.20, 0.19), vec3(0.50, 0.47, 0.41), big_stone.y) * (0.8 + 0.4 * grit), smoothstep(0.0, 0.2, big_stone.x));
		vec3 litter = leaf_at(at / 34.0 + warp * 2.6 + 4.0, 0.42);
		earth = mix(earth, mix(vec3(0.13, 0.085, 0.045), vec3(0.34, 0.27, 0.16), litter.z) * (1.0 + 0.4 * litter.y), litter.x * (1.0 - step(0.01, big_stone.x)));
		albedo = mix(albedo, earth, bank);
	}
	// Pierres : lichen clair, lignes laissées par l'eau.
	float stone = smoothstep(0.03, 0.22, rocky);
	if (stone > 0.0) {
		vec3 rock = mix(vec3(0.13, 0.130, 0.120), vec3(0.36, 0.34, 0.29), fbm(at / 41.0));
		rock += vec3(0.13) * step(0.82, noise(at / 4.0));
		float lichen = smoothstep(0.49, 0.56, fbm(at / 23.0 + warp * 3.0));
		rock = mix(rock, vec3(0.56, 0.62, 0.50) * (0.8 + 0.3 * noise(at / 3.5)), lichen * 0.85);
		float line = above + (noise(at / 13.0) - 0.5) * 0.03;
		rock *= 1.0 - 0.38 * (1.0 - smoothstep(0.02, 0.09, line));
		rock = mix(rock, vec3(0.55, 0.53, 0.43), 0.30 * exp(-pow((line - 0.085) * 70.0, 2.0)) + 0.18 * exp(-pow((line - 0.16) * 110.0, 2.0)));
		albedo = mix(albedo, rock, stone);
	}
	stone = max(stone, bank);
	// Mousse sur la pierre, touffes sur la berge : des coussins inégaux.
	float where_moss = smoothstep(0.50, 0.62, fbm(at / 105.0 + 11.0) + (noise(at / 16.0) - 0.5) * 0.16) * stone;
	if (where_moss > 0.0) {
		vec2 tuft = clumps(at);
		vec3 moss = mix(vec3(0.028, 0.070, 0.016), mix(vec3(0.17, 0.33, 0.07), vec3(0.24, 0.34, 0.11), tuft.y), tuft.x * (0.55 + tuft.y * 0.75));
		moss *= 0.8 + 0.4 * grit;
		albedo = mix(albedo, moss, where_moss * smoothstep(0.0, 0.22, tuft.x + where_moss - 0.55));
	}

	float cavity = clamp(0.55 + (h0 - 12.0) / 34.0, 0.35, 1.1);
	vec3 col = albedo * (vec3(0.30, 0.38, 0.46) * cavity + vec3(2.15, 1.72, 1.18) * lit);

	// Boue fraîche : elle brille.
	float gloss = (1.0 - smoothstep(0.0, 0.17, above + ragged * 0.2)) * (1.0 - stone * 0.6) * (1.0 - filmy * 0.6);
	vec3 half_way = normalize(sun + vec3(0.0, 0.0, 1.0));
	vec3 glossy_n = normalize(n + vec3(0.0, 0.0, 0.6));
	col += vec3(1.0, 0.90, 0.68) * pow(max(dot(glossy_n, half_way), 0.0), 90.0) * gloss * 1.5 * (1.0 - wet);
	col += vec3(0.16, 0.20, 0.24) * pow(1.0 - n.z, 1.5) * gloss * (1.0 - wet);

	if (wet > 0.0) {
		float deep = clamp(depth / 0.45, 0.0, 1.0);
		// Le fond : ses matières se lisent sur les hauts-fonds, puis l'eau les prend.
		vec3 floor_col = bed(at, warp, grit);
		if (stone > 0.0) {
			floor_col = mix(floor_col, albedo * 1.25, stone);
		}
		vec3 soft_bed = mix(col, floor_col * (0.55 + 0.95 * lit + 0.35 * cavity), smoothstep(0.0, 0.07, depth) * 0.88);
		// Ambre clair au bord, vert d'eau, bleu profond au large.
		float shade_in = clamp(deep + (noise(at / 120.0) - 0.5) * 0.18, 0.0, 1.0);
		vec3 tint = mix(vec3(1.02, 1.04, 0.70), vec3(0.58, 0.96, 0.76), smoothstep(0.10, 0.46, shade_in));
		tint = mix(tint, vec3(0.20, 0.48, 0.68), smoothstep(0.42, 0.96, shade_in));
		vec3 under = soft_bed * tint;
		vec3 body_col = mix(vec3(0.030, 0.165, 0.140), vec3(0.014, 0.140, 0.165), smoothstep(0.35, 0.65, shade_in));
		body_col = mix(body_col, vec3(0.008, 0.070, 0.135), smoothstep(0.65, 1.0, shade_in));
		under = mix(under, body_col, smoothstep(0.30, 1.0, shade_in) * 0.74);
		// Au large, le fond se devine encore : rides, débris, cailloux noyés qui s'effacent.
		float sunk = 1.0 - 0.75 * smoothstep(0.6, 1.7, depth / 0.45);
		vec2 boulder = pebble_at(at / 46.0 + warp * 2.5 + 11.0, 0.30);
		float shape_of = dot(floor_col, vec3(0.3, 0.55, 0.15)) - 0.24 + sqrt(boulder.x) * (0.04 + 0.22 * boulder.y)
				- 0.14 * pebble_at((at + vec2(-7.0, 5.0)) / 46.0 + warp * 2.5 + 11.0, 0.30).x * (1.0 - step(0.01, boulder.x));
		under = max(under + vec3(0.14, 0.34, 0.33) * shape_of * sunk * smoothstep(0.30, 0.65, shade_in), vec3(0.0));
		float light = 0.0;
		float clear = 1.0 - smoothstep(0.30, 0.85, deep);
		if (clear > 0.0) {
			vec2 bend = (vec2(noise(at / 71.0 + clock * 0.12), noise(at / 71.0 - clock * 0.10 + 9.0)) - 0.5) * 1.1;
			light = caustic(at / 108.0, bend) * 0.52 + caustic(at / 47.0 + 4.0, bend * 2.0) * 0.30;
			light *= clear * (0.25 + 1.5 * smoothstep(0.25, 0.75, noise(at / 155.0 + clock * 0.05)));
		}
		// Une crête rassemble la lumière sur le fond, un creux la disperse ; la vase la mange.
		float murk = clamp(waves.w * (0.55 + 0.9 * fbm(at / 38.0 + vec2(clock * 0.15, 0.0))), 0.0, 1.0);
		light *= clamp(1.0 + waves.z * 0.35, 0.2, 2.6) * (1.0 - 0.75 * murk);
		under += mix(vec3(0.68, 0.90, 0.66), vec3(0.45, 0.82, 0.68), smoothstep(0.05, 0.45, deep)) * light * 0.29 * smoothstep(0.0, 0.04, depth);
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
	// Autour des flaques de vase, il est faible et interrompu.
	float pool = (1.0 - smoothstep(BANK - 220.0, BANK - 80.0, p.x)) * (1.0 - smoothstep(0.0, 0.1, g.g));
	float broken = mix(1.0, smoothstep(0.45, 0.72, noise(p / 29.0 + 3.0)) * 0.6, pool);
	col += vec3(0.80, 0.90, 0.70) * exp(-abs(depth - 0.007) * 190.0) * (0.05 + 0.50 * smoothstep(0.35, 0.8, noise(p / 43.0 - clock * 0.5))) * broken;
	col *= 1.0 - mix(0.28, 0.14, pool) * exp(-abs(depth + 0.014) * 160.0);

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
	col += vec3(1.0, 0.72, 0.16) * lip * (0.33 + 0.09 * sin(clock * 3.0 + p.y / 110.0) + 0.45 * swell) * (1.0 - dawn);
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
