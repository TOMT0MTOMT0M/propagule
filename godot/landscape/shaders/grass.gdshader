shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"
#include "trail.gdshaderinc"

uniform sampler2D glades : hint_default_black, filter_linear, repeat_disable; // clairières (undergrowth.gd)
uniform vec3 focus = vec3(0.0); // caméra
uniform vec4 reach = vec4(0.0, 0.0, 18.0, 26.0); // apparition, disparition
uniform float reed = 0.0;
uniform float clear = 0.3;
uniform vec3 lens = vec3(0.0); // effacement devant l'objectif : début, fin (m), hauteur conservée
uniform sampler2D footprint : hint_default_black, filter_linear, repeat_disable; // pierres et gîte (cover.gd)
uniform float tall_factor = 1.0;
uniform float dew = 0.0; // rosée, petites créatures seulement
uniform vec3 tip_color : source_color = vec3(0.58, 0.55, 0.40);
uniform float bank_tuft = 0.0; // à 1, les touffes du bord des vasques gardent au loin leur pied sombre et leurs écarts (open_banks.gd)

varying vec3 tint;
varying float up_blade;
varying float crush;
varying vec3 world;
varying float dead;
varying float snowy;
varying vec3 soil;
varying float rise; // hauteur au-dessus du pied

#include "cloud_light.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec4 rnd = INSTANCE_CUSTOM;
#ifdef GRASS_COOKED
	// Le nœud ne porte que le coin de son quart de tuile ; la touffe vient de la liste triée (`grass_cook.gd`).
	vec3 cook_foot = o;
	mat3 turn;
	bool cook_none = !cook_tuft(INSTANCE_ID, o, turn, rnd);
	VERTEX = turn * (VERTEX - MODEL_MATRIX[3].xyz) + MODEL_MATRIX[3].xyz + (o - cook_foot);
	// Pas de longueur un : le moteur laisse à la normale la taille de la touffe, et la suite la mélange telle quelle.
	NORMAL = turn * NORMAL;
#endif
	float d = distance(focus.xz, o.xz) * (0.88 + 0.24 * rnd.y);
	float size = smoothstep(reach.x, reach.y + 0.001, d) * (1.0 - smoothstep(reach.z, reach.w, d));
	size *= mix(0.25, 1.0, smoothstep(clear * 0.5, clear * 1.6, distance(focus.xz, o.xz)));
#ifdef GRASS_COOKED
	size = cook_none ? 0.0 : size;
#endif
	// Ce qui ne tient qu'à la touffe : part couverte, hauteur et pente du sol, vigueur.
	float cover = 0.0;
	float high = 0.0;
	vec2 slope = vec2(0.0);
	float vigor = 0.0;
#ifdef OPEN_WORLD
	// Écrits aussi pour une touffe écartée : sans cela le compilateur garde tout leur calcul dans le premier des
	// deux appels de la passe de mouvement.
	tint = vec3(0.0);
	soil = vec3(0.0);
	world = vec3(0.0);
	up_blade = 0.0;
	crush = 0.0;
	dead = 0.0;
	snowy = 0.0;
	rise = 0.0;
	open_soft = 0.0;
	open_lawn = vec4(0.0);
	open_spot = vec2(0.0);
	OpenTuft tuft = OpenTuft(0.0, 0.0, vec2(0.0), 0.0, 0.0, 0.0, 0.0, 0.0, vec3(0.0));
	// Hors de l'anneau de son lit, une touffe ne lit aucune carte. Le reste de son sort vient d'`open_tuft`
	// (`open_grass.gdshaderinc`), que le noyau de calcul lit aussi : rien ne s'y ajoute ici.
	if (size >= 0.02) {
		vec4 open_a;
		vec4 open_b;
		vec4 open_shore;
		open_spot = o.xz;
		open_lawn = open_tuft_maps(o.xz, open_a, open_b, open_shore);
		tuft = open_tuft(o.xz, rnd, open_a, open_b, open_shore, open_shade(o.xz));
		cover = tuft.cover;
		high = tuft.high;
		slope = tuft.slope;
		vigor = tuft.vigor;
	}
#else
	vec2 uv = map_uv(o.xz);
	vec4 a = textureLod(map_a, uv, 0.0);
	vec4 b = textureLod(map_b, uv, 0.0);
	high = a.x;
	slope = b.xy;
	vigor = 0.42 + 0.75 * max(a.y, 0.0) + 0.9 * (b.w - 0.4) + 0.35 * rnd.z;
	cover = meadow(a, b, o.z);
	if (reed > 0.5) {
		float wet = a.x - river_level(o.z);
		cover = smoothstep(-0.30, -0.05, wet) * smoothstep(0.42, 0.12, wet) * smoothstep(0.50, 0.62, b.w) * (1.0 - a.w);
	}
	// Clairières, pierres et gîte : la rive seule les pose.
	cover *= 1.0 - texture(glades, uv).r;
	cover *= 1.0 - textureLod(footprint, uv, 0.0).r;
#endif
	float over = high - river_level(o.z);
	if (rnd.x > cover || size < 0.02) {
		VERTEX = o - vec3(0.0, 500.0, 0.0);
	} else {
		vec3 local = (VERTEX - o) * size;
#ifdef OPEN_WORLD
		// Tout près, le maillage porte un brin arrondi (open_cover.gd). Il rejoint l'autre brin, rang pour rang
		// (`Shapes.rounded`), avant la distance où l'on change de maillage : rien ne saute.
		float open_far = distance(focus, vec3(o.x, high, o.z));
		float open_fine = step(0.5, COLOR.g);
		float open_flat = open_fine * smoothstep(near_grass.x, near_grass.y + 0.001, open_far);
		vec3 open_slide = mat3(MODEL_MATRIX) * CUSTOM0.xyz * open_flat;
		local += open_slide * size;
		VERTEX += open_slide; // `open_widen` en mesure la distance et la direction de l'œil
		vec2 open_edge = UV2 * mix(1.0, mix(COLOR.a / 0.75, 1.0, open_flat), open_fine);
		if (open_flat > 0.0) {
			vec2 open_oct = vec2(floor(CUSTOM0.w / 4096.0), mod(CUSTOM0.w, 4096.0)) / 4095.0 * 2.0 - 1.0;
			vec3 open_n = vec3(open_oct, 1.0 - abs(open_oct.x) - abs(open_oct.y));
			open_n.xy += mix(vec2(1.0), vec2(-1.0), step(0.0, open_n.xy)) * max(-open_n.z, 0.0);
			NORMAL = mix(NORMAL, mat3(MODEL_MATRIX) * normalize(open_n), open_flat);
		}
#endif
		local.y *= mix(clamp(vigor, 0.28, 1.4), 1.0, reed) * tall_factor;
#ifdef OPEN_WORLD
		local.y *= mix(tuft.tall, 1.25, reed);
		// Un brin étiré reste une lame : de près, il s'élargit avec sa hauteur.
		float open_tall = mix(clamp(vigor, 0.28, 1.4) * tuft.tall, 1.25, reed) * tall_factor;
		local += mat3(MODEL_MATRIX) * vec3(open_edge.x, 0.0, open_edge.y) * ((sqrt(clamp(open_tall, 1.0, 2.25)) - 1.0) * (open_fine - open_flat) * size);
#endif
		float t = UV.y;
#ifdef OPEN_WORLD
		t = mix(t, COLOR.b * (255.0 / 60.0), open_flat); // en soixantièmes : voir `Shapes.rounded`
		UV.y = t; // la rosée y place ses gouttes
#endif
		// Brins morts (un sur huit), dont quelques-uns couchés au sol.
		float fate = fract(COLOR.r * 13.7 + rnd.w * 3.1);
		dead = step(fate, 0.13) * (1.0 - reed);
		if (fate < 0.05 && reed < 0.5) {
			local.xz += normalize(local.xz + vec2(1e-4)) * local.y * 0.85;
			local.y *= 0.10;
		}
		// La neige tasse le pré et enfouit le pied des brins.
		local.y *= 1.0 - 0.35 * wx_snow * (1.0 - reed);
		// Dans une flaque, seules les pointes dépassent.
#ifdef OPEN_WORLD
		// Un brin sur cinq en sort presque entier.
		float open_out = step(0.8, fract(COLOR.r * 9.1 + rnd.w * 5.3));
		local.y *= 1.0 - mix(0.82, 0.25, open_out) * puddle_at(o.xz, slope, over, 0.0) * (1.0 - reed);
#else
		local.y *= 1.0 - 0.82 * puddle_at(o.xz, slope, over, 0.0) * (1.0 - reed);
#endif
#ifdef OPEN_WORLD
		// Devant le corps et tout contre un œil bas, le brin est plus court. L'ombre reste entière.
		if (near_grass.y > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
			local.y *= open_spare(vec3(o.x, high, o.z), focus, open_far, max(local.y, 0.0) / max(t, 0.05), fract(COLOR.r * 7.7 + rnd.y));
		}
#endif
		vec4 mark = trail_at(o.xz);
		crush = mark.g;
		vec2 push = wind_at(o.xz, rnd.z, TIME) * t * t * (1.0 - 0.8 * crush);
		float tall = max(local.y, 0.0);
		local.xz += push * tall * 1.6;
#ifdef OPEN_WORLD
		open_soft = smoothstep(5.0, 30.0, open_far);
		local.y *= open_bow(open_far * (0.88 + 0.24 * rnd.w), lens, 0.36 * vigor * tuft.tall);
		tall = max(local.y, 0.0);
		if (PROJECTION_MATRIX[3][3] < 0.5) {
			float open_away = distance(CAMERA_POSITION_WORLD, VERTEX);
			vec3 open_side = mat3(MODEL_MATRIX) * vec3(open_edge.x, 0.0, open_edge.y);
			local += open_widen(local, open_side, (CAMERA_POSITION_WORLD - VERTEX) / open_away,
					open_away * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y)) * size;
		}
#else
		// Jamais plus fin qu'un pixel interne.
		if (PROJECTION_MATRIX[3][3] < 0.5) {
			vec3 side = mat3(MODEL_MATRIX) * vec3(UV2.x, 0.0, UV2.y);
			float half_w = length(side);
			if (half_w > 1e-5) {
				float pixel = distance(CAMERA_POSITION_WORLD, VERTEX) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
				local += side / half_w * max(pixel * 0.55 - half_w, 0.0) * size;
			}
		}
#endif
		local.y -= dot(push, push) * tall * 0.9;
		// Couchée au passage : le brin pivote vers le sens de la marche puis se relève (trail.gd).
		float lean = crush * (1.05 + 0.35 * rnd.y);
		local.xz += mark.ba * tall * sin(lean);
		local.y = mix(local.y, local.y * cos(lean) + 0.012, step(0.001, crush));
		VERTEX = vec3(o.x + local.x, high + local.y + dot(slope, local.xz) - 0.04, o.z + local.z);
		vec3 ground_n = normalize(vec3(-slope.x, 1.0, -slope.y));
		NORMAL = normalize(mix(NORMAL, ground_n, 0.5));
#ifdef OPEN_WORLD
		// Une touffe partage sa teinte ; le brin n'y ajoute qu'un écart faible.
		float dry = tuft.dry;
		float clump = tuft.clump;
		vec3 field = meadow_tint_burnt(dry, tuft.burnt);
#else
		float dry = meadow_dry(a, b, o.xz);
		// Une touffe partage sa teinte ; le brin n'y ajoute qu'un écart faible.
		float clump = tone_noise(o.xz * 1.9 + 11.0);
		// Sécheresse et teinte du pré : une fois par sommet, pas trois (onze bruits de moins).
		vec3 field = meadow_tint_dry(dry, o.xz);
#endif
		float tone = rnd.w;
#ifdef OPEN_WORLD
		// Au loin, un brin passe sous le pixel : il prend la moyenne de ses voisins, sinon le pré grouille.
		tone = mix(tone, 0.5, open_soft);
		dead = mix(dead, 0.13 * (1.0 - reed), open_soft);
		NORMAL = normalize(mix(NORMAL, ground_n, 0.35 + 0.5 * open_soft));
#endif
		vec3 fresh = field * (0.62 + 0.62 * clump) * (0.82 + 0.36 * tone);
		fresh = mix(fresh, fresh * vec3(0.78, 1.04, 1.10), smoothstep(0.55, 0.85, clump) * (1.0 - dry));
		float straw = step(0.97 - 0.34 * dry, fract(rnd.w * 7.3 + COLOR.r));
#ifdef OPEN_WORLD
		straw = mix(straw, 0.03 + 0.34 * dry, open_soft);
#endif
		tint = mix(fresh, tip_color * site_straw * 6.0 * (0.45 + 0.35 * rnd.z), max(straw * 0.6, t * t * (0.05 + 0.20 * dry)));
		tint = mix(tint, mix(vec3(0.075, 0.098, 0.030), tip_color * 0.6, t * 0.45), reed);
#ifdef OPEN_WORLD
		if (bank_tuft > 0.0) {
			// Toutes du même vert, elles se fondaient au loin en un carton jaune. L'une est sombre, l'autre claire, une sur
			// trois a séché.
			float tuft_old = smoothstep(0.55, 0.90, fract(rnd.w * 5.3 + COLOR.r * 0.35));
			vec3 tuft_tone = mix(tint, vec3(dot(tint, vec3(0.2126, 0.7152, 0.0722))), 0.15) * (0.50 + 0.65 * rnd.z);
			tint = mix(tint, mix(tuft_tone, vec3(0.120, 0.094, 0.052), 0.6 * tuft_old), bank_tuft * open_soft);
		}
#endif
		tint = mix(tint, vec3(0.145, 0.108, 0.062) * (0.7 + 0.6 * rnd.z), dead * 0.9);
		soil = field * 0.8;
#ifdef OPEN_WORLD
		soil = mix(soil, tuft.foot, 0.6);
#endif
		snowy = max(snow_cover(o + vec3(local.x, high - o.y, local.z), 0.85), frost_at(o + vec3(local.x, 0.0, local.z), 0.86) * 0.8);
		up_blade = t;
		rise = local.y;
		world = VERTEX;
	}
}

void fragment() {
#ifndef OPEN_WORLD
	// Tramage des brins collés à l'objectif ; la passe d'ombre (orthographique) les garde entiers.
	if (lens.y > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
		float keep = max(smoothstep(lens.x, lens.y, length(VERTEX)), 1.0 - smoothstep(lens.z, lens.z * 2.0, rise));
		if (keep <= lod_dither(FRAGCOORD.xy, TIME, false)) {
			discard;
		}
	}
#endif
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float root = smoothstep(0.0, 0.75, up_blade);
#ifdef OPEN_WORLD
	root = mix(root, 0.98, 0.75 * open_soft * (1.0 - bank_tuft));
#endif
	// Nervure centrale et stries : invisibles de loin, utiles au ras du sol.
	float rib = 1.0 - 0.28 * smoothstep(0.16, 0.02, abs(UV.x - 0.5)) + 0.10 * sin(UV.x * 60.0);
	float close = smoothstep(2.5, 0.8, -VERTEX.z);
	vec3 color = mix(soil, tint, smoothstep(0.0, 0.15, up_blade));
	color *= mix(0.65, 1.05, root) * mix(1.0, rib, close) * (1.0 - 0.18 * crush);
	color *= 1.0 - 0.35 * wx_wetness;
	color = night_limb(color, 0.3, 0.0); // la clarté du pré ne bouge pas
	float white = snowy * smoothstep(0.25, 0.75, up_blade + 0.25 * sin(world.x * 41.0 + world.z * 37.0));
	ALBEDO = mix(color, SNOW_TINT, max(white, snowy * smoothstep(0.35, 0.05, up_blade)));
	BACKLIGHT = vec3(1.30, 1.36, 0.52) * root * mix(1.0, 0.72 + 0.4 * rib, close) * (1.0 - 0.7 * dead) * (1.0 - white);
	ROUGHNESS = mix(0.50, 0.24, wx_wetness);
	SPECULAR = 0.35 * root;
#ifdef OPEN_WORLD
	SPECULAR *= 1.0 - 0.35 * open_soft;
#endif
	AO = mix(0.50, 1.0, root);
	AO_LIGHT_AFFECT = 0.20;
	vec3 blade_n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = blade_n;
	if (dew > 0.0) {
		// Fines gouttes : de petits points très lisses, répartis le long du brin.
		vec2 cell = vec2(UV.x * 2.0, UV.y * 38.0);
		vec2 id = floor(cell);
		float pick = fract(sin(dot(id + floor(world.xz * 40.0), vec2(12.9898, 78.233))) * 43758.5453);
		float drop = smoothstep(0.42, 0.25, length(fract(cell) - 0.5)) * step(0.86, pick) * dew * close * smoothstep(0.15, 0.6, up_blade);
		ROUGHNESS = mix(ROUGHNESS, 0.14, drop);
		SPECULAR = mix(SPECULAR, 0.6, drop);
		ALBEDO *= 1.0 - 0.3 * drop;
		EMISSION = vec3(0.005, 0.006, 0.007) * drop;
		NORMAL = normalize(NORMAL + vec3((fract(cell) - 0.5) * vec2(2.4, -2.4), 0.0) * drop);
	}
}

#include "leaf_light.gdshaderinc"
