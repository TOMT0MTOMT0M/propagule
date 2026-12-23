// Casser la répétition des matières sans les moyenner : mélange par hauteur et pavage par
// hexagones. Grille et rotations adaptées de mmikk/hextile-demo (MIT, © 2022 Morten S. Mikkelsen,
// « Practical Real-Time Hex-Tiling », JCGT 2022) : https://github.com/mmikk/hextile-demo

uniform bool hex_tiling = true; // profil de qualité : faux, deux lectures au lieu de trois

const float HEX_GRID = 1.8; // hexagones par tuile : environ un motif tous les 0,55 côté

struct Skin {
	vec3 color;
	float h;
	vec2 tilt; // pente de la normale dans le repère des UV d'entrée
	float rough;
	float ao;
};

// Le plus haut gagne. Un poids nul ne compte jamais : aucune couture au bord d'une prise.
vec3 height_mix(vec3 h, vec3 w) {
	vec3 v = h * 0.6 + w;
	float m = max(max(v.x, v.y), v.z) - 0.16;
	vec3 k = max(v - m, 0.0) * smoothstep(vec3(0.0), vec3(0.14), w) + w * 0.001;
	return k / (k.x + k.y + k.z);
}

Skin skin_mix(Skin a, Skin b, Skin c, vec3 k) {
	return Skin(
			a.color * k.x + b.color * k.y + c.color * k.z,
			a.h * k.x + b.h * k.y + c.h * k.z,
			a.tilt * k.x + b.tilt * k.y + c.tilt * k.z,
			a.rough * k.x + b.rough * k.y + c.rough * k.z,
			a.ao * k.x + b.ao * k.y + c.ao * k.z);
}

// Une prise tournée par `turn` : les dérivées suivent, la pente de la normale revient en arrière.
Skin skin_at(sampler2DArray tex, sampler2DArray detail, float layer, vec2 uv, vec2 dx, vec2 dy, mat2 turn) {
	vec4 c = textureGrad(tex, vec3(uv, layer), turn * dx, turn * dy);
	vec4 d = textureGrad(detail, vec3(uv, layer), turn * dx, turn * dy);
	return Skin(c.rgb, c.a, (d.xy * 2.0 - 1.0) * turn, d.z, d.w);
}

uvec2 hex_hash(ivec2 id) {
	uvec2 v = uvec2(id) * 1664525u + 1013904223u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	return v ^ (v >> 16u);
}

// La prise d'un hexagone : tournée autour de son centre et décalée au hasard. Rend sa place dans la
// matière, `turn` sa rotation.
vec2 hex_place(vec2 uv, ivec2 id, float spin, out mat2 turn) {
	vec2 rnd = vec2(hex_hash(id) >> 8u) / 16777216.0;
	float angle = (fract(rnd.x * 7.31 + rnd.y * 3.77) - 0.5) * 6.2831853 * spin;
	turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec2 center = vec2(float(id.x) + 0.5 * float(id.y), float(id.y) * 0.8660254) / HEX_GRID;
	return turn * (uv - center) + center + rnd;
}

// Loin, sans hexagones : deux prises tournées et décalées au hasard, dont le numéro vient d'un bruit
// basse fréquence (Inigo Quilez, « texture repetition », 3e méthode) : aucun motif ne revient au pas
// de la tuile. Les numéros pairs sont à l'échelle 1, les impairs à 0,37 ; `second` (0 à 1) donne la
// main à la grande, qui garde du dessin quand le mip de la petite n'est plus qu'un aplat.
// Dérivées du point non décalé : aucune couture.
Skin far_pair(sampler2DArray tex, sampler2DArray detail, float layer, vec2 uv, vec2 dx, vec2 dy, float spin, float second) {
	float k = tone_noise(uv * 0.37 + 5.0) * 8.0;
	int low = int(k);
	bool odd = (low & 1) == 1;
	float share = odd ? 1.0 - fract(k) : fract(k);
	share = pow(smoothstep(0.1, 0.9, share), mix(1.8, 0.45, second));
	mat2 turn_a;
	mat2 turn_b;
	vec2 at_a = hex_place(uv, ivec2(odd ? low + 1 : low, 57), spin, turn_a);
	vec2 at_b = hex_place(uv * 0.37, ivec2(odd ? low : low + 1, 91), spin, turn_b);
	Skin one = skin_at(tex, detail, layer, at_a, dx, dy, turn_a);
	Skin two = skin_at(tex, detail, layer, at_b, dx * 0.37, dy * 0.37, turn_b);
	vec3 mixed = height_mix(vec3(one.h, two.h, 0.0), vec3(1.0 - share, share, 0.0));
	return skin_mix(one, two, one, mixed);
}

// Prises rangées par poids décroissant : la plus lourde, lue d'abord, élimine souvent les autres.
void hex_order(inout ivec2 a, inout ivec2 b, inout ivec2 c, inout vec3 w) {
	if (w.y > w.x) {
		ivec2 id = a;
		a = b;
		b = id;
		w.xy = w.yx;
	}
	if (w.z > w.x) {
		ivec2 id = a;
		a = c;
		c = id;
		w.xz = w.zx;
	}
	if (w.z > w.y) {
		ivec2 id = b;
		b = c;
		c = id;
		w.yz = w.zy;
	}
}

// `spin` : 0 pour une matière à motif orienté, 1 pour toutes les directions.
Skin hex_skin(sampler2DArray tex, sampler2DArray detail, float layer, vec2 uv, vec2 dx, vec2 dy, float spin) {
	// La grille est tordue par un bruit : là où la hauteur ne départage pas deux prises (mousse),
	// la frontière reste déchirée au lieu de suivre le bord droit d'un hexagone.
	vec2 torn = vec2(tone_noise(uv * 9.0), tone_noise(uv * 9.0 + 31.0)) - 0.5;
	vec2 st = uv * HEX_GRID + torn * 0.3;
	vec2 skewed = vec2(st.x - 0.57735027 * st.y, 1.15470054 * st.y);
	ivec2 base = ivec2(floor(skewed));
	vec3 t = vec3(fract(skewed), 0.0);
	t.z = 1.0 - t.x - t.y;
	float s = step(0.0, -t.z);
	float s2 = 2.0 * s - 1.0;
	vec3 w = vec3(-t.z * s2, s - t.y * s2, s - t.x * s2);
	int i = int(s);
	vec3 sharp = w * w * w;
	sharp /= sharp.x + sharp.y + sharp.z;
	ivec2 id_a = base + ivec2(i, i);
	ivec2 id_b = base + ivec2(i, 1 - i);
	ivec2 id_c = base + ivec2(1 - i, i);
	hex_order(id_a, id_b, id_c, sharp);
	// `height_mix` ne garde que ce qui passe à moins de 0,16 du plus haut. Une prise qui n'y serait
	// pas même à la hauteur 1 n'est pas lue ; une prise lue et perdante ne paie pas sa normale. Leur
	// part, moins de 0,3 %, est rendue aux autres.
	mat2 turn_a;
	mat2 turn_b;
	mat2 turn_c;
	vec3 at_a = vec3(hex_place(uv, id_a, spin, turn_a), layer);
	vec3 at_b;
	vec3 at_c;
	vec4 col_a = textureGrad(tex, at_a, turn_a * dx, turn_a * dy);
	vec4 col_b = vec4(0.0);
	vec4 col_c = vec4(0.0);
	vec3 high = vec3(col_a.a * 0.6 + sharp.x, -1.0, -1.0);
	{
		at_b = vec3(hex_place(uv, id_b, spin, turn_b), layer);
		col_b = textureGrad(tex, at_b, turn_b * dx, turn_b * dy);
		high.y = col_b.a * 0.6 + sharp.y;
	}
	{
		at_c = vec3(hex_place(uv, id_c, spin, turn_c), layer);
		col_c = textureGrad(tex, at_c, turn_c * dx, turn_c * dy);
		high.z = col_c.a * 0.6 + sharp.z;
	}
	vec3 won = step(vec3(max(max(high.x, high.y), high.z) - 0.16), high);
	vec3 k = height_mix(vec3(col_a.a, col_b.a, col_c.a), sharp) * won;
	k /= k.x + k.y + k.z;
	vec4 color = col_a * k.x + col_b * k.y + col_c * k.z;
	vec2 tilt = vec2(0.0);
	vec2 matte = vec2(0.0);
	if (k.x > 0.0) {
		vec4 d = textureGrad(detail, at_a, turn_a * dx, turn_a * dy);
		tilt += (d.xy * 2.0 - 1.0) * turn_a * k.x;
		matte += d.zw * k.x;
	}
	if (k.y > 0.0) {
		vec4 d = textureGrad(detail, at_b, turn_b * dx, turn_b * dy);
		tilt += (d.xy * 2.0 - 1.0) * turn_b * k.y;
		matte += d.zw * k.y;
	}
	if (k.z > 0.0) {
		vec4 d = textureGrad(detail, at_c, turn_c * dx, turn_c * dy);
		tilt += (d.xy * 2.0 - 1.0) * turn_c * k.z;
		matte += d.zw * k.z;
	}
	return Skin(color.rgb, color.a, tilt, matte.x, matte.y);
}

// Relief vrai : la hauteur seule, dans les mêmes hexagones que la matière. Les trois prises sont
// réglées une fois au point de la surface, puis suivies le long du rayon (quelques centimètres).
struct Relief {
	mat3 a; // uv du sol vers uv de la prise (affine)
	mat3 b;
	mat3 c;
	vec3 w;
};

mat3 relief_tap(ivec2 id, float spin) {
	vec2 rnd = vec2(hex_hash(id) >> 8u) / 16777216.0;
	float angle = (fract(rnd.x * 7.31 + rnd.y * 3.77) - 0.5) * 6.2831853 * spin;
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec2 center = vec2(float(id.x) + 0.5 * float(id.y), float(id.y) * 0.8660254) / HEX_GRID;
	vec2 shift = center + rnd - turn * center;
	return mat3(vec3(turn[0], 0.0), vec3(turn[1], 0.0), vec3(shift, 1.0));
}

Relief relief_at(vec2 uv, float spin) {
	vec2 torn = vec2(tone_noise(uv * 9.0), tone_noise(uv * 9.0 + 31.0)) - 0.5;
	vec2 st = uv * HEX_GRID + torn * 0.3;
	vec2 skewed = vec2(st.x - 0.57735027 * st.y, 1.15470054 * st.y);
	ivec2 base = ivec2(floor(skewed));
	vec3 t = vec3(fract(skewed), 0.0);
	t.z = 1.0 - t.x - t.y;
	float s = step(0.0, -t.z);
	float s2 = 2.0 * s - 1.0;
	vec3 w = vec3(-t.z * s2, s - t.y * s2, s - t.x * s2);
	int i = int(s);
	vec3 sharp = w * w * w;
	sharp /= sharp.x + sharp.y + sharp.z;
	// Une prise presque absente n'est pas lue.
	sharp = max(sharp - 0.05, vec3(0.0));
	sharp /= sharp.x + sharp.y + sharp.z;
	return Relief(relief_tap(base + ivec2(i, i), spin), relief_tap(base + ivec2(i, 1 - i), spin),
			relief_tap(base + ivec2(1 - i, i), spin), sharp);
}

float relief_height(sampler2DArray tex, float layer, Relief r, vec2 uv, float lod) {
	vec3 h = vec3(0.0);
	vec3 q = vec3(uv, 1.0);
	if (r.w.x > 0.0) {
		h.x = textureLod(tex, vec3((r.a * q).xy, layer), lod).a;
	}
	if (r.w.y > 0.0) {
		h.y = textureLod(tex, vec3((r.b * q).xy, layer), lod).a;
	}
	if (r.w.z > 0.0) {
		h.z = textureLod(tex, vec3((r.c * q).xy, layer), lod).a;
	}
	return dot(h, height_mix(h, r.w));
}
