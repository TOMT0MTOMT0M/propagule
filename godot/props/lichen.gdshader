shader_type spatial;
// Reindeer lichen (lichen_buisson.gd): a dome covered by a computed mat of branchlets, fringed with
// cut-out sprigs, and the few fruits caught in it. It never moves: no TIME in the vertex stage.
// UV.x < 0: plain colour (fruit); UV.x >= 8: dome, mat tiled at UV - 10; else a sprig of the atlas.
render_mode cull_disabled, world_vertex_coords;

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/cloud_light.gdshaderinc"

uniform sampler2D mat_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mat_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sprig_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float variation = 0.12;
uniform bool srgb_vertex = false; // preview only: the landscape stores linear colours

varying vec3 local; // metres above the foot of the cushion
varying flat float tone;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	local = VERTEX - o;
	tone = 1.0 + variation * (fract(seed * 7.31) - 0.5) * 2.0;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tint = COLOR.rgb;
	if (srgb_vertex) {
		tint = pow(tint, vec3(2.2));
	}
	vec3 color;
	vec3 through = vec3(0.0);
	float rough = 0.92;
	float spec = 0.12;
	float alpha = 1.0;
	float hollow = 1.0;
	if (UV.x < -0.5) {
		color = tint;
		rough = 0.32;
		spec = 0.45;
	} else if (UV.x >= 8.0) {
		vec2 uv = UV - vec2(10.0);
		vec3 base = texture(mat_map, uv).rgb;
		color = base * tint * 0.9;
		hollow = smoothstep(0.004, 0.10, dot(base, vec3(0.3, 0.55, 0.15)));
		// Relief of the mat, in a frame taken from the screen derivatives (no tangents needed).
		vec3 bump = texture(mat_normal, uv).xyz * 2.0 - 1.0;
		vec3 dp1 = dFdx(VERTEX);
		vec3 dp2 = dFdy(VERTEX);
		vec2 du1 = dFdx(UV);
		vec2 du2 = dFdy(UV);
		vec3 n = normalize(NORMAL);
		vec3 p2 = cross(dp2, n);
		vec3 p1 = cross(n, dp1);
		vec3 t = p2 * du1.x + p1 * du2.x;
		vec3 b = p2 * du1.y + p1 * du2.y;
		float scale = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
		NORMAL = normalize(t * scale * bump.x * 0.9 + b * scale * bump.y * 0.9 + n * max(bump.z, 0.2));
	} else {
		// The engine turns the normal on back faces; a sprig is lit like the dome from both sides.
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
		vec4 leaf = texture(sprig_map, UV);
		color = leaf.rgb * tint * 0.86;
		// Thin branches fade out of the far mip levels: give them back.
		alpha = leaf.a * (1.0 + max(textureQueryLod(sprig_map, UV).x, 0.0) * 0.12);
		through = color * 0.35;
	}
	color *= tone * (1.0 - 0.25 * wx_wetness);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float white = max(frost_at(sun_at, up * 0.3 + 0.62), snow_cover(sun_at, up));
	ALBEDO = mix(color, SNOW_TINT, white);
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.6;
	ROUGHNESS = mix(mix(rough, 0.45, wx_wetness * 0.6), 0.7, white);
	SPECULAR = spec;
	BACKLIGHT = through * (1.0 - white);
	AO = mix(0.5, 1.0, smoothstep(0.0, 0.045, local.y)) * mix(0.45, 1.0, hollow);
	AO_LIGHT_AFFECT = 0.55;
}

#include "res://landscape/shaders/leaf_light.gdshaderinc"
