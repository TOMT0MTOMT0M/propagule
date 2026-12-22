shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Arbre lointain : une seule carte, huit prises de vue autour du tronc, éclairée par sa carte de normales.

#include "wind.gdshaderinc"
#include "tone.gdshaderinc"

uniform sampler2D shots : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D shot_normals : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 6.0);
uniform vec3 tint = vec3(1.0);
uniform vec3 focus = vec3(0.0);
uniform vec2 enter = vec2(-2.0, -1.0);
uniform vec2 reach = vec2(3000.0, 3200.0);

varying flat vec4 frames; // deux vues voisines, mélange, rang de l'espèce
varying flat vec3 mood;
varying float seen;
varying flat vec3 card_x;
varying flat vec3 card_z;

#include "cloud_light.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	bool flat_view = PROJECTION_MATRIX[3][3] > 0.5; // carte d'ombre : vue parallèle du soleil
	vec3 toward = flat_view ? INV_VIEW_MATRIX[2].xyz : INV_VIEW_MATRIX[3].xyz - o;
	vec3 z = normalize(vec3(toward.x, 0.0, toward.z) + vec3(0.0, 0.0, 1e-5));
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), z));
	vec3 tilt = normalize(vec3(0.0, 1.0, 0.0) - z * clamp(normalize(toward).y, 0.0, 0.8) * 0.8);
	vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y);
	VERTEX = o + (x * q.x + tilt * (q.y - 0.025)) * size;
	float gust = wind_gust(o.xz, TIME);
	VERTEX.xz += wind_dir() * gust * q.y * q.y * size * 0.010 * wind_power * wind_force();
	NORMAL = z;
	card_x = x;
	card_z = z;
	float turn = (atan(z.x, z.z) - INSTANCE_CUSTOM.x * 6.2831853) / 6.2831853 * grid.x;
	float low = floor(turn);
	frames = vec4(mod(low, grid.x), mod(low + 1.0, grid.x), turn - low, INSTANCE_CUSTOM.y);
	mood = mix(vec3(0.80, 0.92, 0.86), vec3(1.25, 1.08, 0.78), INSTANCE_CUSTOM.z);
	vec2 zones = tone_zones(o.xz);
	mood *= mix(vec3(0.72, 0.90, 0.88), vec3(1.30, 1.08, 0.74), clamp(0.5 + zones.y * 1.3 + zones.x * 0.5, 0.0, 1.0));
	float d = distance(focus.xz, o.xz) * (0.92 + 0.16 * fract(dot(o.xz, vec2(0.371, 0.713))));
	seen = smoothstep(enter.x, enter.y, d) * (1.0 - smoothstep(reach.x, reach.y, d));
	if (seen <= 0.0) {
		VERTEX = o - vec3(0.0, 900.0, 0.0);
	}
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dither = lod_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5);
	float frame = dither < frames.z ? frames.y : frames.x;
	vec2 inside = clamp(UV, vec2(0.004), vec2(0.996));
	vec2 uv = (vec2(frame, frames.w) + inside) / grid;
	// La vue est tirée au sort par pixel : `uv` saute d'une case à l'autre entre voisins. Avec les dérivées
	// implicites, le GPU prenait alors le plus petit mip (moyenne de l'atlas) : la carte entière
	// apparaissait en rectangle pâle. Les dérivées viennent donc du UV de la carte.
	vec2 dx = dFdx(UV) / grid;
	vec2 dy = dFdy(UV) / grid;
	vec4 c = textureGrad(shots, uv, dx, dy);
	vec4 n = textureGrad(shot_normals, uv, dx, dy);
	vec2 px = max(fwidth(UV) * 256.0, vec2(1.0));
	// Complément du tramage de la géométrie : les deux se relaient sans trou.
	ALPHA = 1.0 - seen > dither ? 0.0 : clamp(c.a * (1.0 + 0.22 * log2(max(px.x, px.y))), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.40;
	// Le vide est noir dans la photo : diviser par la couverture retire le liseré.
	vec3 color = c.rgb / max(c.a, 0.05) * 0.4;
	vec3 m = normalize(n.rgb / max(n.a, 0.05) * 2.0 - 1.0 + vec3(0.0, 0.0, 1e-4));
	vec3 world_n = card_x * m.x + vec3(0.0, 1.0, 0.0) * m.y + card_z * m.z;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	float white = snow_cover((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, world_n.y + 0.25);
	ALBEDO = mix(color * mood * (1.0 - 0.25 * wx_wetness), SNOW_TINT, white);
	ALBEDO *= tint;
	BACKLIGHT = vec3(1.40, 1.30, 0.50) * 0.75 * (1.0 - white);
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	AO = 0.8;
	AO_LIGHT_AFFECT = 0.4;
}

#include "leaf_light.gdshaderinc"
