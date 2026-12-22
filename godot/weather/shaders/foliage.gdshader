shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Herbes et feuillages d'essai : plient selon wx_wind, se mouillent, prennent la neige.
#include "common.gdshaderinc"

uniform sampler2D leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform float textured = 1.0;
uniform vec3 tint : source_color = vec3(0.6, 0.65, 0.4);
uniform float flex = 1.0;
uniform vec4 crater = vec4(0.0); // x, z, rayon, force : l'herbe basse est soufflée et brûlée

varying float burnt;

varying vec3 world;
varying float high;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	high = textured > 0.5 ? 1.0 : UV.y;
	float phase = dot(world.xz, vec2(0.31, 0.47));
	float amp = flex * (textured > 0.5 ? clamp(world.y * 0.012, 0.0, 0.08) : high * high * 0.05);
	float flutter = sin(TIME * (5.0 + wx_wetness) + phase * 9.0 + world.y * 4.0) * 0.25;
	vec3 push = wx_wind * amp * (0.45 + wx_gust + sin(TIME * 1.7 + phase) * 0.3 + flutter * clamp(length(wx_wind) * 0.1, 0.0, 1.0));
	push.y -= length(push.xz) * 0.35;
	// La neige écrase l'herbe basse.
	if (textured < 0.5) {
		push.y -= high * min(wx_snow_depth, 0.2) * 0.5 * wx_open(world);
	}
	burnt = 0.0;
	if (textured < 0.5 && crater.w > 0.0) {
		vec3 root = MODEL_MATRIX[3].xyz;
		vec2 out_dir = root.xz - crater.xy;
		float d = length(out_dir) / crater.z;
		burnt = smoothstep(2.8, 1.5, d);
		if (d < 1.5) {
			push = root - world;
		} else {
			// Couchée vers l'extérieur.
			push += vec3(out_dir.x, -0.0, out_dir.y) / max(length(out_dir), 0.01) * high * 0.14 * burnt;
			push.y -= high * 0.13 * burnt;
		}
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	world += push;
}

void fragment() {
	vec4 col = vec4(1.0);
	if (textured > 0.5) {
		col = texture(leaf, UV);
		ALPHA = col.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	}
	vec3 albedo = col.rgb * tint * (textured > 0.5 ? 1.0 : mix(0.35, 1.0, high));
	albedo *= mix(1.0, 0.65, wx_wetness);
	float patchy = wx_noise(world.xz * 3.0 + world.y * 5.0);
	float snow = wx_snow * wx_open(world) * smoothstep(0.75 - wx_snow * 0.45, 0.95, patchy * 0.6 + (textured > 0.5 ? 1.0 - UV.y : high) * 0.45);
	albedo = mix(albedo, vec3(0.03, 0.022, 0.015), burnt);
	ALBEDO = mix(albedo, vec3(0.78, 0.81, 0.86), snow);
	ROUGHNESS = mix(0.75, 0.3, wx_wetness * (1.0 - snow));
	BACKLIGHT = albedo * 0.6 + vec3(0.1) * snow;
	SPECULAR = 0.3;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
