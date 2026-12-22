shader_type spatial;
// Sol neutre de studio : sable fin tassé, qui se fond dans le fond de prise de vue.

#include "organic.gdshaderinc"

uniform vec3 tone : source_color = vec3(0.30, 0.28, 0.26);
uniform float grain = 0.0045;
uniform float relief = 1.0;
varying vec3 world;

void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float px = max(length(dFdx(world)), length(dFdy(world)));
	vec4 broad = noise_d(world * 1.1);
	vec4 mid = noise_d(world * 6.0 + broad.x);
	vec3 grad = (broad.yzw * 0.03 + mid.yzw * 0.06) * relief;
	float tint = broad.x * 0.18 + mid.x * 0.12;
	// Mottes puis grains : deux tailles, sans cailloux isolés.
	vec4 clod = noise_d(world * 31.0 + mid.x * 2.0);
	grad += clod.yzw * 0.16 * relief * (1.0 - smoothstep(0.25, 0.7, px * 31.0));
	tint += clod.x * 0.16;
	float fade = 1.0 - smoothstep(0.25, 0.7, px / grain);
	if (fade > 0.0) {
		float b; vec3 sl; vec3 to; vec3 rnd;
		cells(world / grain, 1.0, b, sl, to, rnd);
		grad += -to * mix(0.8, 2.2, rnd.x) * fade * relief; // grains ronds
		tint += ((rnd.y - 0.5) * 0.55 - 0.25 * (1.0 - clamp(b / 0.2, 0.0, 1.0))) * fade;
	}
	ALBEDO = tone * (1.0 + tint);
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
	NORMAL = bump(VERTEX, normalize(NORMAL), world, grad, 1.0);
}
