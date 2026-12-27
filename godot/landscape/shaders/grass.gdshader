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
	vec2 uv = map_uv(o.xz);
	float d = distance(focus.xz, o.xz) * (0.88 + 0.24 * rnd.y);
	float size = smoothstep(reach.x, reach.y + 0.001, d) * (1.0 - smoothstep(reach.z, reach.w, d));
	size *= mix(0.25, 1.0, smoothstep(clear * 0.5, clear * 1.6, distance(focus.xz, o.xz)));
	vec4 a = vec4(0.0);
	vec4 b = vec4(0.0);
	float over = 0.0;
	float cover = 0.0;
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
	// Hors de l'anneau de son lit, une touffe ne lit aucune carte.
	if (size >= 0.02)
#endif
	{
		a = textureLod(map_a, uv, 0.0);
		b = textureLod(map_b, uv, 0.0);
		over = a.x - river_level(o.z);
#ifdef OPEN_WORLD
		vec4 open_shore = open_wide_read(coast_map, o.xz);
		open_spot = o.xz;
		open_lawn = open_parched(open_wide_read(lawn_map, o.xz), open_shore, over);
#endif
		cover = meadow(a, b, o.z);
		if (reed > 0.5) {
			cover = smoothstep(-0.30, -0.05, over) * smoothstep(0.42, 0.12, over) * smoothstep(0.50, 0.62, b.w) * (1.0 - a.w);
		}
#ifdef OPEN_WORLD
		cover = open_cover(cover, b, over, open_shore, reed);
#else
		// Clairières, pierres et gîte : la rive seule les pose.
		cover *= 1.0 - texture(glades, uv).r;
		cover *= 1.0 - textureLod(footprint, uv, 0.0).r;
#endif
	}
	if (rnd.x > cover || size < 0.02) {
		VERTEX = o - vec3(0.0, 500.0, 0.0);
	} else {
		vec3 local = (VERTEX - o) * size;
		float vigor = 0.42 + 0.75 * max(a.y, 0.0) + 0.9 * (b.w - 0.4) + 0.35 * rnd.z;
		local.y *= mix(clamp(vigor, 0.28, 1.4), 1.0, reed) * tall_factor;
#ifdef OPEN_WORLD
		local.y *= mix(open_lawn.y, 1.25, reed);
#endif
		float t = UV.y;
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
		local.y *= 1.0 - 0.82 * puddle_at(o.xz, b.xy, over, 0.0) * (1.0 - reed);
		vec4 mark = trail_at(o.xz);
		crush = mark.g;
		vec2 push = wind_at(o.xz, rnd.z, TIME) * t * t * (1.0 - 0.8 * crush);
		float tall = max(local.y, 0.0);
		local.xz += push * tall * 1.6;
#ifdef OPEN_WORLD
		float open_far = distance(focus, vec3(o.x, a.x, o.z));
		open_soft = smoothstep(5.0, 30.0, open_far);
		local.y *= open_bow(open_far * (0.88 + 0.24 * rnd.w), lens, 0.36 * vigor * open_lawn.y);
		tall = max(local.y, 0.0);
		if (PROJECTION_MATRIX[3][3] < 0.5) {
			float open_away = distance(CAMERA_POSITION_WORLD, VERTEX);
			local += open_widen(local, mat3(MODEL_MATRIX) * vec3(UV2.x, 0.0, UV2.y), (CAMERA_POSITION_WORLD - VERTEX) / open_away,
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
		VERTEX = vec3(o.x + local.x, a.x + local.y + dot(b.xy, local.xz) - 0.04, o.z + local.z);
		vec3 ground_n = normalize(vec3(-b.x, 1.0, -b.y));
		NORMAL = normalize(mix(NORMAL, ground_n, 0.5));
		float dry = meadow_dry(a, b, o.xz);
		// Une touffe partage sa teinte ; le brin n'y ajoute qu'un écart faible.
		float clump = tone_noise(o.xz * 1.9 + 11.0);
		// Sécheresse et teinte du pré : une fois par sommet, pas trois (onze bruits de moins).
		vec3 field = meadow_tint_dry(dry, o.xz);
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
		tint = mix(tint, vec3(0.145, 0.108, 0.062) * (0.7 + 0.6 * rnd.z), dead * 0.9);
		soil = field * 0.8;
#ifdef OPEN_WORLD
		soil = open_foot(field, o.xz);
#endif
		snowy = max(snow_cover(o + vec3(local.x, a.x - o.y, local.z), 0.85), frost_at(o + vec3(local.x, 0.0, local.z), 0.86) * 0.8);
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
	root = mix(root, 0.98, 0.75 * open_soft);
#endif
	// Nervure centrale et stries : invisibles de loin, utiles au ras du sol.
	float rib = 1.0 - 0.28 * smoothstep(0.16, 0.02, abs(UV.x - 0.5)) + 0.10 * sin(UV.x * 60.0);
	float close = smoothstep(2.5, 0.8, -VERTEX.z);
	vec3 color = mix(soil, tint, smoothstep(0.0, 0.15, up_blade));
	color *= mix(0.65, 1.05, root) * mix(1.0, rib, close) * (1.0 - 0.18 * crush);
	color *= 1.0 - 0.35 * wx_wetness;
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
