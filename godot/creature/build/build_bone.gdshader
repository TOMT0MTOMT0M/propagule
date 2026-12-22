shader_type spatial;
render_mode cull_disabled;
// Os ivoire mat : grain poreux, extrémités plus jaunes et cartilagineuses, lueur pâle à la pose.

#include "res://creature/shaders/organic.gdshaderinc"

uniform vec3 ivory : source_color = vec3(0.80, 0.72, 0.56);
uniform vec3 marrow : source_color = vec3(0.40, 0.29, 0.18);
uniform vec3 cartilage : source_color = vec3(0.58, 0.62, 0.62);

instance uniform float grow = 1.0;
instance uniform float fresh = 0.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (UV.y > grow) {
		discard;
	}
	vec4 broad = noise_d(local * 22.0);
	vec4 fine = noise_d(local * 90.0 + 3.0);
	vec4 pore = noise_d(local * 260.0 + 7.0);
	float ends = smoothstep(0.16, 0.0, min(UV.y, 1.0 - UV.y));
	float pit = smoothstep(0.18, 0.42, pore.x);
	vec3 col = mix(ivory, marrow, clamp(broad.x * 0.9 + 0.12, 0.0, 0.55));
	col = mix(col, cartilage, ends * 0.55);
	col *= 1.0 - pit * 0.4 + fine.x * 0.18;
	vec3 grad = fine.yzw * 90.0 * 0.0007 - pore.yzw * 260.0 * 0.00035 * pit;
	NORMAL = bump(VERTEX, normalize(NORMAL), local, grad, 1.0);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		col *= 0.35;
	}
	ALBEDO = col;
	ROUGHNESS = 0.62 + fine.x * 0.12 - ends * 0.2;
	SPECULAR = 0.35;
	AO = 1.0 - pit * 0.35;
	BACKLIGHT = vec3(0.10, 0.06, 0.03);
	EMISSION = vec3(0.55, 0.42, 0.24) * fresh * fresh * 0.45;
}
