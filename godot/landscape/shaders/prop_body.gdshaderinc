// Petites choses du sol, colorées par sommet : plantes comestibles, champignons, cassures de bois,
// feuilles mortes, brindilles, cailloux, laisses de crue, insectes. COLOR.a = brillance.
// `niche` < 0 : objet placé par la scène ; sinon tuile qui suit la caméra, posée sur le terrain ici.

// Corps commun de prop, prop_leaf et prop_live. Le moteur range un shader parmi les objets animés
// (passe de mouvement, sommet calculé deux fois) s'il lit `TIME` au sommet, ou s'il a `discard` et lit
// `TIME` au pixel ou dans `light()`. Seul PROP_LIVE (insectes, plantes qui balancent) doit y aller.

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"

uniform int niche = -1; // 0 litière, 1 brindilles, 2 cailloux, 3 laisses, 4 insectes, 5 mousse
uniform int kind = 0; // 1 roche, 2 écorce, 3 feuille morte, 4 mousse
uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy : filter_linear, repeat_disable; // feuillages vus du ciel
uniform vec2 enter = vec2(-1.0); // relais : l'objet paraît entre ces parts de la portée
uniform vec2 reach = vec2(1e5, 2e5);
uniform vec3 focus = vec3(0.0);
uniform float clear = 0.0;
uniform float sway = 0.0;
uniform float variation = 0.3;
uniform float bloom = 0.0; // pruine des baies
uniform bool wood_grain = false; // cassures : UV = (rayon relatif, tour)

varying vec3 world;
varying float shade;

float blotch(vec2 at) {
	return tone_noise(at * 14.0);
}

#include "cloud_light.gdshaderinc"

// Height of the drawn terrain: same 0.375 m grid and diagonal as the near tiles of ground.gd.
const float GRID = 0.375;

float grid_height(vec2 at) {
	return textureLod(map_a, map_uv(at * GRID), 0.0).x;
}

float drawn_height(vec2 w) {
	vec2 i = floor(w / GRID);
	vec2 f = w / GRID - i;
	float upper = step(1.0, f.x + f.y);
	vec2 c = i + upper;
	vec2 d = mix(f, 1.0 - f, upper);
	float h = grid_height(c);
	float step_to = 1.0 - 2.0 * upper;
	return h + (grid_height(c + vec2(step_to, 0.0)) - h) * d.x + (grid_height(c + vec2(0.0, step_to)) - h) * d.y;
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	shade = 1.0;
	if (niche >= 0) {
		vec4 rnd = INSTANCE_CUSTOM;
		vec3 local = VERTEX - o;
		vec2 home = o.xz;
		float turn = 0.0;
#ifdef PROP_LIVE
		if (niche == 4) {
			// L'insecte trotte en rond, par à-coups.
			float t = TIME * (0.25 + 0.5 * rnd.z) + rnd.y * 20.0;
			t += 0.35 * sin(t * 3.0);
			home += vec2(cos(t), sin(t)) * (0.10 + 0.30 * rnd.w);
			turn = -t;
			local.xz = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * local.xz;
		}
#endif
		vec2 uv = map_uv(home);
		vec4 a = textureLod(map_a, uv, 0.0);
		vec4 b = textureLod(map_b, uv, 0.0);
		float over = a.x - river_level(home.y);
		float cover;
		// La litière s'amasse sous les arbres et dans les creux, par tas, jamais en semis égal.
		float under = textureLod(canopy, uv, 0.0).r;
		float hollow = smoothstep(0.92, 0.70, b.z);
		float heap = tone_noise(home * 1.3 + 17.0);
		if (niche == 0) {
			cover = clamp(under * 1.1 + hollow * 0.45 + smoothstep(0.55, 0.75, b.w) * 0.35, 0.0, 1.0);
			cover = cover * smoothstep(0.22, 0.55, heap + under * 0.3) + 0.45 * smoothstep(0.66, 0.80, heap);
			cover *= smoothstep(0.08, 0.3, over) * (1.0 - a.w * 0.6);
		} else if (niche == 1) {
			cover = (0.12 + 0.55 * smoothstep(0.45, 0.68, b.w) + 0.6 * under) * smoothstep(0.1, 0.4, over);
		} else if (niche == 2) {
			cover = max(smoothstep(0.55, 0.12, over) * smoothstep(-0.35, -0.05, over), a.w) + 0.08;
			cover += 0.55 * smoothstep(0.62, 0.78, tone_noise(home * 0.8 + 5.0)) * step(0.0, over);
		} else if (niche == 5) {
			float damp = under * 0.7 + hollow * 0.4 + a.y * 0.3 + a.w * 0.3;
			cover = (0.12 + smoothstep(0.15, 0.7, damp)) * smoothstep(0.52, 0.70, tone_noise(home * 0.55 + 31.0)) * smoothstep(0.45, 0.8, over);
		} else if (niche == 3) {
			cover = smoothstep(-0.01, 0.03, over) * smoothstep(0.24, 0.08, over) * smoothstep(0.35, 0.55, tone_noise(home * 0.9));
		} else {
			cover = smoothstep(0.2, 0.5, over) * (1.0 - a.w);
		}
		float d = distance(focus.xz, o.xz) * (0.88 + 0.24 * rnd.y);
		float size = 1.0 - smoothstep(reach.x, reach.y, d);
		if (enter.y > 0.0) {
			size *= smoothstep(reach.x * enter.x, reach.x * enter.y, d);
		}
		if (rnd.x > cover || size < 0.02) {
			VERTEX = o - vec3(0.0, 500.0, 0.0);
		} else {
			local *= size;
			// Lying things (leaves, twigs, moss) follow the ground vertex by vertex, not a plane
			// taken at the centre of the clump.
			bool lying = niche == 0 || niche == 1 || niche == 5;
			float base = lying ? drawn_height(home + local.xz) : a.x + dot(b.xy, local.xz);
			VERTEX = vec3(home.x + local.x, base + local.y, home.y + local.z);
			NORMAL = normalize(mix(NORMAL, vec3(-b.x, 1.0, -b.y), niche == 0 ? 0.75 : 0.25));
		}
		seed = rnd.w;
	}
#ifdef PROP_LIVE
	else if (sway > 0.0) {
		float h = max(VERTEX.y - o.y, 0.0);
		VERTEX.xz += wind_at(o.xz, seed, TIME) * h * h * sway;
	}
#endif
	shade = 1.0 + variation * (fract(seed * 7.31) - 0.5) * 2.0;
	world = VERTEX;
}

// Matière calculée ou scannée, projetée sur trois axes ; `bump` en repère du monde.
void skin(float layer, vec3 q, vec3 n, out vec3 tone, out vec4 det, out vec3 bump) {
	vec3 w = n * n;
	w *= w;
	w /= w.x + w.y + w.z;
	vec3 c = texture(layers, vec3(q.zy, layer)).rgb * w.x + texture(layers, vec3(q.xz, layer)).rgb * w.y + texture(layers, vec3(q.xy, layer)).rgb * w.z;
	vec4 dx = texture(layer_detail, vec3(q.zy, layer));
	vec4 dy = texture(layer_detail, vec3(q.xz, layer));
	vec4 dz = texture(layer_detail, vec3(q.xy, layer));
	det = dx * w.x + dy * w.y + dz * w.z;
	vec2 tx = dx.xy * 2.0 - 1.0, ty = dy.xy * 2.0 - 1.0, tz = dz.xy * 2.0 - 1.0;
	bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	// Rapport à la teinte moyenne : la couleur vient du sommet, le relief de la matière.
	tone = clamp(c / max(textureLod(layers, vec3(0.5, 0.5, layer), 12.0).rgb, vec3(0.01)), 0.35, 2.2);
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float gloss = COLOR.a;
	// Grain : un aplat se lit tout de suite comme du plastique.
	float grain = tone_noise(world.xz * 90.0 + world.y * 70.0);
	vec3 color = COLOR.rgb * shade * (0.82 + 0.36 * grain);
	float rough = mix(0.85, 0.22, gloss);
	// Pruine : voile cireux bleuté, mat, en plaques ; seulement sur ce qui est bleu (les baies).
	if (bloom > 0.0 && COLOR.b > COLOR.g * 1.05) {
		float veil = smoothstep(0.35, 0.75, tone_noise(world.xz * 160.0 + world.y * 130.0) * 0.7 + tone_noise(world.xz * 420.0 - world.y * 300.0) * 0.3) * bloom;
		color = mix(color, vec3(0.20, 0.23, 0.36), veil * 0.65);
		color *= 0.75 + 0.5 * tone_noise(world.xz * 37.0 + world.y * 53.0);
		rough = mix(rough, 0.9, veil);
		gloss *= 1.0 - veil;
	}
	if (wood_grain) {
		float wobble = tone_noise(vec2(UV.y * 17.0, UV.x * 3.0)) + tone_noise(vec2(UV.y * 6.0, UV.x * 8.0) + 9.0);
		float ring = 0.5 + 0.5 * sin(UV.x * 46.0 + wobble * 5.0);
		float fibre = tone_noise(vec2(UV.y * 110.0, UV.x * 5.0));
		color *= (1.0 + 1.0 * ring) * (0.55 + 0.9 * fibre);
		color *= 1.0 - 0.7 * smoothstep(0.55, 0.85, tone_noise(vec2(UV.y * 31.0, UV.x * 1.5) + 4.0)) * smoothstep(0.1, 0.6, UV.x);
		// Bois resté dehors : grisé par plaques, piqué de sombre.
		color = mix(color, vec3(dot(color, vec3(0.3, 0.55, 0.15))) * 1.15, 0.6 * smoothstep(0.3, 0.7, tone_noise(world.xz * 14.0 + world.y * 9.0)));
		color *= 0.55 + 0.9 * tone_noise(world.xz * 120.0 + world.y * 80.0);
		rough = 0.9;
	}
	float ao = 1.0;
	if (kind > 0) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 tone = vec3(1.0);
		vec4 det = vec4(0.5, 0.5, 0.8, 1.0);
		vec3 bump = vec3(0.0);
		color = COLOR.rgb * shade;
		if (kind == 1) {
			// Deux pierres : roche litée ou grain d'agrégat.
			float layer = fract(UV.x * 7.0) < 0.55 ? 2.0 : 5.0;
			skin(layer, world * 4.5 + UV.x * 9.0, wn, tone, det, bump);
			float speck = tone_noise(world.xz * 520.0 + world.y * 410.0);
			color *= mix(vec3(1.0), tone, 0.85) * (0.8 + 0.4 * speck) * site_stone;
			// Grandes taches : deux pierres voisines n'ont pas la même robe.
			color *= 0.75 + 0.5 * tone_noise(world.xz * 31.0 + world.y * 47.0 + UV.x * 40.0);
			rough = clamp(det.z - gloss * 0.25, 0.4, 0.95);
			gloss *= 0.4;
		} else if (kind == 2) {
			if (UV.x > -0.5) {
				vec3 uvw = vec3(UV.x * 9.0, UV.y * 4.0, 7.0);
				vec4 c = texture(layers, uvw);
				det = texture(layer_detail, uvw);
				color *= clamp(c.rgb / max(textureLod(layers, vec3(0.5, 0.5, 7.0), 12.0).rgb, vec3(0.01)), 0.3, 2.3);
				color *= 0.65 + 0.7 * c.a;
				float lichen = smoothstep(0.62, 0.74, tone_noise(world.xz * 55.0 + world.y * 90.0));
				color = mix(color, vec3(0.13, 0.14, 0.11), lichen * 0.25);
				// Sillons le long du bois : la pente vient de la hauteur, faute de tangente.
				bump = (vec3(tone_noise(world.xz * 310.0), tone_noise(world.zx * 270.0 + 7.0), tone_noise(world.xz * 290.0 + 13.0)) - 0.5) * 1.1;
			} else {
				color *= 0.6 + 0.8 * tone_noise(world.xz * 600.0 + world.y * 600.0);
			}
			rough = 0.88;
#ifdef PROP_LEAF
		} else if (kind == 3) {
			float id = floor(UV.y * 0.5);
			float t = UV.y - id * 2.0;
			float u = UV.x;
			vec2 q = vec2(u * 0.5 + id * 3.1, t + id * 1.7);
			float blot = tone_noise(q * 7.0);
			float fine = tone_noise(q * 34.0);
			// Trous et bords rongés. Découpe par seuil : mêmes pixels que `discard`, qui avec le `TIME`
			// de `light()` rangerait ces feuilles immobiles parmi les objets animés.
			ALPHA = fine * 0.55 + tone_noise(q * 11.0 + 9.0) * 0.45 > 0.85 - 0.12 * abs(u) ? 0.0 : 1.0;
			ALPHA_SCISSOR_THRESHOLD = 0.5;
			color *= 0.72 + 0.55 * blot;
			color = mix(color, color * vec3(0.55, 0.46, 0.40), smoothstep(0.66, 0.84, tone_noise(q * 15.0 + 3.0)));
			color *= 1.0 - 0.45 * smoothstep(0.6, 1.0, abs(u)) * blot;
			color *= 0.85 + 0.3 * fine;
			float mid = 1.0 - smoothstep(0.02, 0.10 + fwidth(u), abs(u));
			float ribs = fract((t - abs(u) * 0.22) * 6.0);
			float rib = (1.0 - smoothstep(0.03, 0.14 + fwidth(t) * 6.0, min(ribs, 1.0 - ribs))) * smoothstep(0.95, 0.4, abs(u));
			float nerve = max(mid, rib * 0.7);
			color = mix(color, color * 1.6 + vec3(0.018, 0.012, 0.004), nerve * 0.5);
			bump = (vec3(blot, fine, tone_noise(q * 19.0 + 21.0)) - 0.5) * 0.55 + wn * 0.0;
			rough = mix(0.55, 0.85, blot);
			gloss *= 0.6;
#endif
		} else {
			skin(1.0, world * 3.0, wn, tone, det, bump);
			color *= mix(vec3(1.0), tone, 0.75) * site_moss;
			color *= 0.75 + 0.5 * tone_noise(world.xz * 260.0 + world.y * 190.0);
			ao = mix(1.0, det.w, 0.6);
			rough = 0.97;
			gloss = 0.0;
		}
		wn = normalize(wn + bump * (kind == 1 ? 0.7 : 1.0));
		n = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		// Au bord de l'eau, ce qui dépasse à peine est sombre et luisant.
		float shore = 1.0 - smoothstep(0.02, 0.20, world.y - river_level(world.z) + (blotch(world.xz) - 0.5) * 0.08);
		color *= mix(1.0, 0.45, shore);
		rough = mix(rough, 0.18, shore * (kind == 4 ? 0.3 : 0.85));
		gloss = max(gloss, shore * 0.5);
	}
	color *= 1.0 - 0.35 * wx_wetness;
	float white = snow_cover(world, (INV_VIEW_MATRIX * vec4(n, 0.0)).y);
	ALBEDO = mix(color, SNOW_TINT, white);
	ROUGHNESS = mix(rough, 0.2, wx_wetness * 0.7);
	ROUGHNESS = mix(ROUGHNESS, 0.7, white);
	SPECULAR = 0.25 + 0.35 * gloss;
	sun_specular = SPECULAR;
	BACKLIGHT = color * (kind == 1 || kind == 2 ? 0.0 : 0.5) * (1.0 - white);
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
	NORMAL = n;
}

#include "surface_light.gdshaderinc"
