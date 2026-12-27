shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"
#include "trail.gdshaderinc"

uniform sampler2DArray plants : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray plant_detail : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float layer = 0.0;
uniform bool scatter = false; // posé sur le terrain par le shader
uniform float niche = 0.0; // 0 : sous-bois humide, 1 : tapis bas
uniform sampler2D glades : hint_default_black, filter_linear, repeat_disable; // clairières (undergrowth.gd)
uniform vec3 focus = vec3(0.0); // caméra
uniform vec3 lens = vec3(0.0); // effacement devant l'objectif : début, fin (m), hauteur conservée
uniform sampler2D footprint : hint_default_black, filter_linear, repeat_disable; // pierres et gîte (cover.gd)
uniform vec2 reach = vec2(40.0, 55.0); // disparition (début, fin)
uniform vec2 enter = vec2(-2.0, -1.0); // apparition (début, fin)
uniform float sway = 1.0;
uniform float translucency = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float variation = 0.35;
uniform vec2 tone_span = vec2(0.82, 1.18); // écart de clarté d'un rameau à l'autre
uniform float mip_gain = 0.16; // découpe élargie à chaque niveau de réduction
uniform vec2 edge_fade = vec2(0.06, 0.24); // effacement d'une carte vue par la tranche
uniform float clear_view = 0.0; // 1 : s'éclaircit entre l'œil et le corps du joueur
// Le corps du joueur dans le repère de Godot (open_understory.gd) : croupe et rayon, tête et force. Force nulle : rien.
global uniform vec4 clear_rump;
global uniform vec4 clear_head;

varying vec3 shade;
varying float inner;
varying vec2 seen; // apparu, pas encore disparu
varying float rise; // hauteur au-dessus du pied (plantes semées)

#include "cloud_light.gdshaderinc"

// Ce qui reste d'une feuille devant le corps, 1 partout ailleurs. Repère de l'œil, tout est ramené au plan z = -1 :
// ce qui est effacé garde la largeur du corps à l'écran, donc s'amincit vers l'œil au lieu de trouer ses côtés.
float clear_keep(vec3 at, vec3 rump, vec3 head, float girth) {
	vec2 from = rump.xy / max(-rump.z, 1e-3);
	vec2 along = head.xy / max(-head.z, 1e-3) - from;
	vec2 off = at.xy / max(-at.z, 1e-3) - from;
	float part = clamp(dot(off, along) / max(dot(along, along), 1e-6), 0.0, 1.0);
	off -= along * part;
	// La profondeur du corps là où la feuille le cache (son inverse est droit à l'écran) : une fronde contre
	// le tronc s'efface aussi quand la tête est plus près de l'œil. Rien ne s'efface à côté ni derrière.
	float behind = 1.0 / mix(1.0 / max(-rump.z, 1e-3), 1.0 / max(-head.z, 1e-3), part);
	float before = smoothstep(girth * 0.8, girth * 1.8, behind + at.z) * smoothstep(0.0, girth, min(-rump.z, -head.z));
	float wide = girth / behind;
	return 1.0 - before * (1.0 - smoothstep(wide * 0.6, wide * 1.4, length(off)));
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	vec4 rnd = scatter ? INSTANCE_CUSTOM : vec4(0.0, seed, seed, fract(seed * 7.7));
	// Teinte par plante, puis par rameau : vert froid à vert-jaune fatigué.
	float mood = clamp(rnd.w * 0.65 + COLOR.b * 0.35, 0.0, 1.0);
	shade = mix(vec3(1.0), mix(vec3(0.70, 0.88, 0.82), vec3(1.42, 1.14, 0.66), mood), variation) * mix(tone_span.x, tone_span.y, fract(COLOR.b * 5.3)) * tint;
	vec2 zones = tone_zones(o.xz);
	shade *= mix(vec3(0.72, 0.90, 0.88), vec3(1.30, 1.08, 0.74), clamp(0.5 + zones.y * 1.3 + zones.x * 0.5, 0.0, 1.0));
	inner = COLOR.r;
	rise = 1e3;
	float d = distance(focus.xz, o.xz) * (0.92 + 0.16 * rnd.y);
	seen = vec2(smoothstep(enter.x, enter.y, d), 1.0 - smoothstep(reach.x, reach.y, d));
	if (scatter) {
		vec2 uv = map_uv(o.xz);
		vec4 a = textureLod(map_a, uv, 0.0);
		vec4 b = textureLod(map_b, uv, 0.0);
		float cover = meadow(a, b, o.z);
		if (niche < 0.5) {
			cover *= smoothstep(0.42, 0.72, a.y + (b.w - 0.5) * 0.55);
		} else {
			cover = cover * 0.5 + smoothstep(0.3, 0.6, a.y) * smoothstep(0.35, 0.8, a.x - river_level(o.z)) * (1.0 - a.w) * 0.6;
		}
		cover *= 1.0 - texture(glades, uv).r;
		cover *= 1.0 - textureLod(footprint, uv, 0.0).r;
		float size = seen.y;
		if (niche > 0.5) {
			// Le tapis bas est plus court que la neige : il passe dessous, il ne la porte pas.
			vec3 foot = vec3(o.x, a.x, o.z);
			float flat_up = normalize(vec3(-b.x, 1.0, -b.y)).y;
			size *= 1.0 - smoothstep(0.25, 0.65, max(frost_at(foot, flat_up), snow_cover(foot, flat_up)));
		}
		seen = vec2(1.0);
		if (rnd.x > cover || size < 0.02) {
			VERTEX = o - vec3(0.0, 500.0, 0.0);
		} else {
			vec3 local = (VERTEX - o) * size;
			vec4 mark = trail_at(o.xz);
			vec2 push = wind_at(o.xz, rnd.z, TIME) * sway * (1.0 - mark.g) + mark.ba * mark.g * 1.1;
			local.xz += push * max(local.y, 0.0);
			local.y *= 1.0 - 0.72 * mark.g;
			rise = local.y;
			VERTEX = vec3(o.x + local.x, a.x + local.y + dot(b.xy, local.xz) - 0.01, o.z + local.z);
			NORMAL = normalize(mix(NORMAL, vec3(-b.x, 1.0, -b.y), 0.4));
		}
	} else {
		// Le tronc plie avec la houle, la branche balance, le rameau frissonne.
		float h = max(VERTEX.y - o.y, 0.0);
		float gust = wind_gust(o.xz, TIME);
		float force = wind_force();
		vec2 dir = wind_dir();
		VERTEX.xz += dir * gust * h * h * 0.0012 * sway * wind_power * force;
		float phase = COLOR.a * 6.283 + TIME * (1.1 + 0.7 * COLOR.a);
		VERTEX += vec3(dir.x * sin(phase), 0.45 * sin(phase * 1.31 + 1.0), dir.y * cos(phase * 0.87)) * (0.012 + 0.045 * gust) * min(h, 8.0) * 0.22 * sway * wind_power * force;
		float flutter = sin(TIME * (5.0 + 3.0 * COLOR.b) + COLOR.b * 50.0 + dot(VERTEX, vec3(2.1, 1.3, 1.7)));
		VERTEX += NORMAL * flutter * COLOR.g * (0.006 + 0.020 * gust) * sway * wind_power * force;
	}
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Fondu entre niveaux de détail : tramage, que l'upscaling temporel lisse.
	float dither = lod_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5);
	vec4 c = texture(plants, vec3(UV, layer));
	vec4 n = texture(plant_detail, vec3(UV, layer));
	// Une carte vue par la tranche trahit le procédé : elle s'efface.
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float edge = scatter ? 1.0 : smoothstep(edge_fade.x, edge_fade.y, abs(dot(plane, VIEW)));
	vec2 px = max(fwidth(UV) * 1024.0, vec2(1.0));
	ALPHA = seen.y <= dither || 1.0 - seen.x > dither ? 0.0 : clamp(c.a * (1.0 + mip_gain * log2(max(px.x, px.y))), 0.0, 1.0) * edge;
	if (lens.y > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
		float keep = max(smoothstep(lens.x, lens.y, length(VERTEX)), 1.0 - smoothstep(lens.z, lens.z * 2.0, rise));
		ALPHA = keep <= dither ? 0.0 : ALPHA;
	}
	// Hors de la passe d'ombre : la plante éclaircie garde son ombre entière.
	if (clear_view > 0.0 && clear_head.w > 0.0 && !IN_SHADOW_PASS) {
		vec3 rump = (VIEW_MATRIX * vec4(clear_rump.xyz, 1.0)).xyz;
		vec3 head = (VIEW_MATRIX * vec4(clear_head.xyz, 1.0)).xyz;
		float kept = mix(1.0, clear_keep(VERTEX, rump, head, clear_rump.w), clear_view * clear_head.w);
		ALPHA = kept <= dither ? 0.0 : ALPHA;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	// L'intérieur de la couronne est plus sombre et plus froid, le bord prend la lumière.
	float open = mix(0.34, 1.0, smoothstep(0.05, 0.85, inner));
	float lit = mix(0.60, 1.0, smoothstep(0.05, 0.85, inner));
	ALBEDO = night_limb(c.rgb * shade * mix(0.70, 1.0, lit) * (1.0 - 0.25 * wx_wetness), 0.65, 6.0);
	BACKLIGHT = vec3(1.55, 1.42, 0.50) * translucency * n.a * open;
	ROUGHNESS = mix(n.z, 0.22, wx_wetness * 0.8);
	SPECULAR = (scatter ? 0.15 : 0.42) * lit;
	// Les normales restent celles de la couronne sur les deux faces : le moteur les retourne, on annule.
	vec3 round_n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(round_n + vec3(n.xy * 2.0 - 1.0, 0.0) * 0.55);
	// Une couronne vue de l'intérieur a ses normales tournées à l'opposé de l'oeil : le reflet rasant du ciel
	// y devenait total et blanchissait le feuillage. On les ramène face à l'oeil, et le lustre baisse.
	float facing = dot(NORMAL, VIEW);
	NORMAL = normalize(NORMAL + VIEW * max(0.30 - facing, 0.0));
	SPECULAR *= smoothstep(-0.15, 0.45, facing);
	// Une part de la lumière du ciel traverse le limbe.
	EMISSION = leaf_glow(ALBEDO) * n.a * lit * (1.0 - 0.5 * wx_cloud);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float white = max(frost_at(world, up * 0.3 + 0.62), snow_cover(world, up + 0.1));
	if (scatter) {
		// Sur une petite feuille la neige tient en grains : le vert reste visible, jamais un aplat.
		white *= 0.75 * smoothstep(0.25, 0.70, wx_grain(world.xz * 90.0) * 0.6 + wx_grain(world.xz * 23.0) * 0.4);
	}
	ALBEDO = mix(ALBEDO, SNOW_TINT, white);
	BACKLIGHT *= 1.0 - white;
	AO = open;
	AO_LIGHT_AFFECT = 0.55;
}

#include "leaf_light.gdshaderinc"
