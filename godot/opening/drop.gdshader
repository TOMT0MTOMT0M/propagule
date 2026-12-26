// Dernière passe : mise au point sur la goutte, traversée de sa surface, descente jusqu'à
// l'échelle du microscope, puis raccord avec l'image de la phase cellule.
shader_type canvas_item;
render_mode unshaded;

#include "res://opening/world.gdshaderinc"

uniform sampler2D behind : filter_linear, repeat_disable; // le décor, souvent rendu plus petit
uniform float behind_part = 1.0;
uniform float untouched = 0.0; // 1 : le décor est la planète, déjà nette et à la taille de l'écran
uniform sampler2D cell_view : filter_linear, repeat_disable;
uniform float drop_far = 400.0; // distance au centre de la goutte, en rayons ; < 1 : dedans
uniform vec2 drop_aim = vec2(0.0); // décalage du centre, en tangentes d'angle
uniform float bokeh = 0.0; // flou du décor, en hauteurs d'écran
uniform float micro = 0.0; // 0 : le monde vu à travers l'eau, 1 : l'eau elle-même
uniform float zoom = 0.0; // grossissement, en puissances de deux
uniform float cell_scale = 0.2;
uniform float cell_seen = 0.0;
uniform float wake = 0.0; // 0 : endormie, 1 : éveillée
uniform float beat = 0.0;
uniform float fade = 1.0;

// Le décor n'occupe que le coin haut gauche de sa cible, de taille fixe.
vec3 fetch(vec2 uv) {
	vec2 half_texel = 0.5 / vec2(textureSize(behind, 0));
	return textureLod(behind, clamp(uv * behind_part, half_texel, vec2(behind_part) - half_texel), 0.0).rgb;
}

// Agrandissement bicubique (Catmull-Rom, neuf lectures).
vec3 upscaled(vec2 uv) {
	vec2 size = vec2(textureSize(behind, 0)) * behind_part;
	vec2 at = uv * size;
	vec2 base = floor(at - 0.5) + 0.5;
	vec2 f = at - base;
	vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
	vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
	vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
	vec2 w3 = f * f * (-0.5 + 0.5 * f);
	vec2 w12 = w1 + w2;
	vec2 p0 = (base - 1.0) / size;
	vec2 p12 = (base + w2 / w12) / size;
	vec2 p3 = (base + 2.0) / size;
	vec3 sum = fetch(vec2(p0.x, p0.y)) * w0.x * w0.y + fetch(vec2(p12.x, p0.y)) * w12.x * w0.y + fetch(vec2(p3.x, p0.y)) * w3.x * w0.y;
	sum += fetch(vec2(p0.x, p12.y)) * w0.x * w12.y + fetch(vec2(p12.x, p12.y)) * w12.x * w12.y + fetch(vec2(p3.x, p12.y)) * w3.x * w12.y;
	sum += fetch(vec2(p0.x, p3.y)) * w0.x * w3.y + fetch(vec2(p12.x, p3.y)) * w12.x * w3.y + fetch(vec2(p3.x, p3.y)) * w3.x * w3.y;
	return clamp(sum, 0.0, 1.0);
}

float luma_at(vec2 texel, vec2 size) {
	return dot(fetch(texel / size), vec3(0.3, 0.55, 0.15));
}

// Contraste orienté de part et d'autre de la frontière entre deux rangées.
float step_at(float x, float b, vec2 size) {
	return luma_at(vec2(x, b - 0.5), size) - luma_at(vec2(x, b + 0.5), size);
}

// Anticrénelage des crêtes et des rives presque horizontales : on retrouve la longueur de la
// marche, puis on la remplace par la pente qu'elle représente.
vec3 smoothed_edges(vec2 uv, vec3 color) {
	vec2 size = vec2(textureSize(behind, 0)) * behind_part;
	vec2 p = uv * size;
	float b = floor(p.y + 0.5);
	float x = floor(p.x) + 0.5;
	float here = step_at(x, b, size);
	if (abs(here) < 0.13) {
		return color;
	}
	float reach[2];
	float turn[2];
	for (int side = 0; side < 2; side++) {
		float way = side == 0 ? -1.0 : 1.0;
		reach[side] = 16.0;
		turn[side] = 0.0;
		for (int i = 1; i < 16; i++) {
			float k = x + way * float(i);
			if (step_at(k, b, size) * here < 0.5 * here * here) {
				reach[side] = float(i);
				if (step_at(k, b - 1.0, size) * here > 0.5 * here * here) {
					turn[side] = -0.5;
				} else if (step_at(k, b + 1.0, size) * here > 0.5 * here * here) {
					turn[side] = 0.5;
				}
				break;
			}
		}
	}
	float left = x - reach[0] + 0.5;
	float right = x + reach[1] - 0.5;
	float half_run = 0.5 * (right - left);
	float along = clamp((p.x - left) / max(half_run, 0.5), 0.0, 2.0);
	float line = b + (along < 1.0 ? turn[0] * (1.0 - along) : turn[1] * (along - 1.0));
	if (turn[0] == 0.0 && turn[1] == 0.0 || abs(p.y - b) > 0.75) {
		return color;
	}
	vec3 above = fetch(vec2(x, b - 0.5) / size);
	vec3 below = fetch(vec2(x, b + 0.5) / size);
	return mix(above, below, clamp((p.y - line) / behind_part + 0.5, 0.0, 1.0));
}

vec3 blurred(vec2 uv, float radius, vec2 px) {
	if (radius < px.y * 1.5) {
		vec3 mid = upscaled(uv);
		// Efface la trame des nuages : seuls les voisins de teinte proche sont mêlés.
		vec2 d = 1.0 / (vec2(textureSize(behind, 0)) * behind_part);
		vec3 sum = mid;
		float total = 1.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * TAU / 8.0 + 0.39;
			vec3 c = fetch(uv + vec2(cos(a), sin(a)) * d * (i % 2 == 0 ? 1.2 : 2.3));
			vec3 gap = c - mid;
			float w = exp(-dot(gap, gap) * 500.0);
			sum += c * w;
			total += w;
		}
		return smoothed_edges(uv, sum / total);
	}
	vec2 cell4 = mod(floor(uv / px), 2.0);
	float turn = (cell4.x * 2.0 + cell4.y) * 0.6;
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 64; i++) {
		// Spirale tournée d'un pixel à l'autre : la mosaïque se fond dans le grain.
		float a = float(i) * 2.39996 + turn;
		float r = sqrt((float(i) + 0.5) / 64.0) * radius;
		vec3 c = fetch(uv + vec2(cos(a) * px.x / px.y, sin(a)) * r);
		// Les points brillants l'emportent, comme dans un vrai objectif.
		float w = 0.15 + pow(max(c.r, max(c.g, c.b)), 5.0) * 2.5;
		sum += c * w;
		total += w;
	}
	return sum / total;
}

float soft_noise(vec2 p) {
	return 0.5 + 0.6 * noise2(p) + 0.3 * noise2(p * 2.3 + 7.0);
}

// Même éclairage que le fond de la phase cellule : la suite s'y raccorde sans saut.
vec3 lamp_field(vec2 at) {
	vec2 q = at - vec2(-0.12, -0.10);
	float lamp = exp(-dot(q, q) * 1.25);
	vec3 c = mix(vec3(0.27, 0.34, 0.37), vec3(0.76, 0.78, 0.71), lamp);
	return c * (0.86 + 0.26 * soft_noise(at * 1.7 + clock * 0.012));
}

// Débris, filaments et bulles : chaque couche grossit, passe devant l'oeil, et une plus fine
// la remplace. Le mouvement d'échelle ne s'arrête donc jamais.
void motes(vec2 at, inout vec3 color, float strength) {
	for (int k = 0; k < 8; k++) {
		float life = zoom / 7.0 + float(k) / 8.0;
		float s = fract(life);
		float turn = floor(life);
		float size = exp2(s * 7.0);
		vec2 q = at * 34.0 / size + vec2(float(k) * 17.3, turn * 9.1);
		q += 0.25 * vec2(noise2(q * 0.3 + clock * 0.05), noise2(q * 0.3 + 40.0 - clock * 0.04));
		vec2 id = floor(q);
		uint h = cell_hash(ivec3(int(id.x), int(turn) * 8 + k + 100, int(id.y)));
		vec4 luck = vec4(uvec4(h, h >> 8u, h >> 16u, h >> 24u) & uvec4(255u)) / 255.0;
		if (luck.x > 0.30) {
			continue;
		}
		// Rien ne doit toucher le bord de sa case : la coupure se verrait.
		vec2 rim_at = min(q - id, 1.0 - q + id);
		float whole = smoothstep(0.0, 0.14, min(rim_at.x, rim_at.y));
		vec2 f = q - id - 0.36 - 0.28 * luck.yz;
		float a = luck.w * TAU + clock * 0.06 * (luck.y - 0.5);
		f = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * f;
		float blur = 0.010 + 0.11 * smoothstep(0.45, 1.0, s) + 0.05 * abs(luck.z - 0.5);
		float d;
		float rad = 0.07 + 0.11 * luck.y;
		if (luck.x < 0.07) {
			// Diatomée : fuseau strié.
			d = length(f * vec2(0.42, 1.9)) - rad * 0.75;
		} else if (luck.x < 0.12) {
			// Filament d'algue.
			f.y += 0.05 * sin(f.x * 13.0 + luck.w * 9.0);
			d = length(vec2(max(abs(f.x) - 0.26, 0.0), f.y)) - 0.018;
		} else {
			d = length(f * vec2(1.0, 1.0 + 0.5 * luck.z)) - rad * 0.6;
		}
		float body = 1.0 - smoothstep(-blur, blur, d);
		float rim = exp(-pow(d / (blur + 0.012), 2.0));
		float core = 1.0 - smoothstep(-0.10, -0.01, d);
		if (luck.x < 0.07) {
			body *= 0.80 + 0.20 * sin(f.x * 150.0) * (1.0 - smoothstep(0.02, 0.05, blur));
		}
		float seen = whole * strength * smoothstep(0.05, 0.5, s) * (1.0 - smoothstep(0.72, 1.0, s));
		vec3 tint = mix(vec3(0.62, 0.72, 0.42), vec3(0.78, 0.66, 0.46), luck.z);
		color *= mix(vec3(1.0), tint, seen * body * 0.55);
		color *= 1.0 - seen * rim * 0.34;
		color += seen * core * vec3(0.09, 0.09, 0.07);
	}
}

vec3 inside(vec2 at, vec3 seen_through) {
	vec3 color = mix(seen_through, lamp_field(at), micro);
	motes(at, color, smoothstep(0.0, 0.35, micro) * (1.0 - cell_seen * smoothstep(0.25, 0.9, cell_scale)));
	return color;
}

// Une goutte : ce qu'elle réfracte (le paysage renversé) et ce qu'elle reflète.
// `around` : le décor derrière la goutte, qu'on voit droit une fois qu'on y entre.
vec4 bead(vec3 rd, vec3 mid, float wobble, float squash, bool fine, vec2 at, vec3 around) {
	// Une goutte en vol est un peu aplatie ; de tout près, on la laisse ronde.
	vec3 flatten = vec3(1.0, 1.0 + squash * smoothstep(1.3, 2.8, length(mid)), 1.0);
	mid *= flatten;
	rd = normalize(rd * flatten);
	float b = dot(rd, mid);
	float far = length(mid);
	float disc = 1.0 - dot(mid - rd * b, mid - rd * b);
	if (disc <= 0.0 || (far > 1.0 && b < 0.0)) {
		return vec4(0.0);
	}
	vec3 dir = rd;
	vec3 color = vec3(0.0);
	float edge = 1.0;
	float bounce = 0.0;
	vec3 p = vec3(0.0);
	if (far <= 1.0) {
		// Juste sous la surface, l'eau resserre encore le champ ; l'effet se dissipe ensuite.
		dir = refract(rd, vec3(0.0, 0.0, 1.0), mix(1.0, 1.0 / 1.333, smoothstep(0.6, 1.0, far)));
	} else {
		p = rd * (b - sqrt(disc));
		vec3 n = p - mid;
		vec3 shiver = vec3(sin(n.y * 3.0 + clock * 1.3), sin(n.x * 2.6 - clock * 1.7), sin(n.y * 2.2 + n.x * 2.0 + clock));
		n = normalize(n + wobble * shiver);
		float c = clamp(-dot(rd, n), 0.0, 1.0);
		bounce = 0.02 + 0.98 * pow(1.0 - c, 5.0);
		// Bord adouci sur un pixel et demi.
		edge = smoothstep(0.0, 3.0 * tan_half / 1080.0 * far, 1.0 - sqrt(1.0 - disc));
		dir = refract(rd, n, 1.0 / 1.333);
		vec3 unused;
		vec3 mirror = view_basis * reflect(rd, n);
		mirror.y = abs(mirror.y) + 0.01;
		mirror = normalize(mirror);
		vec3 sky = air(vec3(0.0, 0.002, 0.0), mirror, 1e6, 4, unused) + sun_disc(mirror) * 0.4;
		color = develop(sky) * bounce;
		if (fine) {
			// L'éclat du soleil : un point vif et son halo, près du bord.
			float aim = dot(view_basis * reflect(rd, n), sun_dir) - 1.0;
			color += vec3(1.0, 0.92, 0.76) * (exp(aim * 700.0) * 0.9 + exp(aim * 40.0) * 0.10);
		}
	}
	vec3 rel = p - mid;
	float go = -dot(rel, dir) + sqrt(max(pow(dot(rel, dir), 2.0) - dot(rel, rel) + 1.0, 0.0));
	vec3 n2 = normalize(rel + dir * go);
	vec3 outward = refract(dir, -n2, 1.333);
	if (dot(outward, outward) < 0.1) {
		outward = reflect(dir, -n2);
	}
	vec3 seen = vec3(0.5);
	if (micro < 0.999) {
		// Tout près, l'image renversée passerait par le foyer de la goutte (une tache sombre
		// au centre) : elle se fond avant dans le décor hors du point, qui n'a aucun contour
		// à dédoubler, puis le point se refait dessus.
		float upright = fine ? 1.0 - smoothstep(2.2, 2.9, far) : 0.0;
		seen = around;
		if (upright < 1.0) {
			vec3 turned = develop(world(cam, normalize(view_basis * outward), fine ? 0.004 : 0.03, 0.5, false));
			// L'eau prend un peu de lumière et de couleur.
			seen = mix(turned * vec3(0.90, 0.88, 0.85) + vec3(0.012, 0.022, 0.026), around, upright);
		}
	}
	color += (fine ? inside(at, seen) : seen) * (1.0 - bounce);
	return vec4(color, edge);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	float aspect = px.y / px.x;
	vec2 at = (UV - 0.5) * vec2(aspect, 1.0);
	vec3 color;
	if (micro < 0.999) {
		color = untouched < 1.0 ? blurred(UV, bokeh, px) : fetch(UV);
		vec3 around = color;
		vec3 rd = normalize(vec3(at.x * 2.0 * tan_half, -at.y * 2.0 * tan_half, -1.0));
		if (drop_far < 350.0) {
			vec3 hero = normalize(vec3(drop_aim, -1.0)) * drop_far;
			// Les embruns autour, figés avec elle.
			for (int i = 0; i < 16; i++) {
				uint h = cell_hash(ivec3(i, 71, 3));
				vec3 luck = vec3(uvec3(h, h >> 10u, h >> 20u) & uvec3(1023u)) / 511.5 - 1.0;
				float scale = 0.10 + 0.30 * luck.z * luck.z;
				vec3 off = vec3(luck.x * 21.0, luck.y * 11.0 - 1.5, luck.z * 26.0 - 4.0);
				vec3 mid = (hero + off) / scale;
				if (-mid.z < 2.0 || dot(rd, normalize(mid)) < 0.9) {
					continue;
				}
				vec4 small = bead(rd, mid, 0.03 + 0.11 * abs(luck.y), 0.04 + 0.16 * abs(luck.x), false, at, around);
				color = mix(color, small.rgb, small.a * (1.0 - smoothstep(120.0, 350.0, drop_far)));
			}
			vec4 big = bead(rd, hero, 0.035 * smoothstep(1.0, 3.0, drop_far), 0.045, true, at, around);
			color = mix(color, big.rgb, big.a);
		}
	} else {
		color = inside(at, vec3(0.0));
	}
	if (cell_seen > 0.0) {
		vec2 uv = (UV - 0.5) / cell_scale;
		// Un battement traverse l'eau depuis la cellule.
		float r = length(at) / cell_scale;
		float ring = exp(-pow((r - beat * 1.1) / 0.09, 2.0)) * (1.0 - beat) * step(0.001, beat);
		uv -= normalize(uv + 1e-5) * ring * 0.012;
		float soft = (1.0 - wake) * 0.0035 / cell_scale;
		soft += px.y * 0.5 * (1.0 / cell_scale - 1.0);
		float whole = smoothstep(0.985, 1.0, cell_scale);
		soft += smoothstep(0.40, 0.75, max(abs(uv.x), abs(uv.y))) * 0.035 * (1.0 - whole);
		vec3 cell = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 2.39996;
			vec2 o = vec2(cos(a) / aspect, sin(a)) * sqrt((float(i) + 0.5) / 12.0);
			// Hors de l'image, elle se reflète en miroir : aucun cadre, même pendant l'approche.
			vec2 wrapped = 1.0 - abs(mod(uv + 0.5 + o * soft, 2.0) - 1.0);
			cell += textureLod(cell_view, wrapped, 0.0).rgb;
		}
		cell /= 12.0;
		// Champ rond qui s'élargit : aucun bord d'image visible pendant l'approche.
		float open = smoothstep(0.75, 1.0, cell_scale);
		float mask = 1.0 - smoothstep(0.20 + 0.55 * open, 0.49 + 0.55 * open, length(uv));
		color = mix(color, cell, mask * cell_seen);
		// Endormie : terne et froide. La couleur revient depuis le centre.
		float warm = clamp(wake * 2.2 - r * 0.9, 0.0, 1.0);
		vec3 dull = vec3(dot(color, vec3(0.3, 0.55, 0.15))) * vec3(0.72, 0.84, 0.90);
		color = mix(mix(color, dull, 0.8 * cell_seen), color, warm);
		color += ring * vec3(0.16, 0.14, 0.08);
	}
	float film = 1.0 - smoothstep(0.4, 1.0, cell_seen);
	color *= 1.0 - 0.18 * film * smoothstep(0.22, 1.1, dot(at, at));
	color += (hash_px(FRAGCOORD.xy + fract(clock * 7.13) * 91.0) - 0.5) * 0.022 * film;
	COLOR = vec4(color * fade, 1.0);
}
