shader_type spatial;
render_mode cull_disabled;
// La plante à tubercule : couleurs de sommets (sRGB), revers plus pâle, nervures, prise au vent
// (la même que le reste du paysage). UV : travers (-1..1) et long de la feuille ; COLOR.a : souplesse.
#include "res://landscape/shaders/wind.gdshaderinc"

varying float leaf;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 push = wind_at(origin.xz, fract(origin.x * 7.31 + origin.z * 3.17), TIME) * COLOR.a * 0.16;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * vec3(push.x, -0.15 * length(push), push.y);
	leaf = UV2.x;
}

void fragment() {
	vec3 tone = pow(COLOR.rgb, vec3(2.2));
	float rib = 1.0 - smoothstep(0.03, 0.12, abs(UV.x));
	float veins = smoothstep(0.72, 1.0, sin((UV.y * 13.0 - abs(UV.x) * 3.0) * 6.283));
	tone = mix(tone, tone * 1.7 + vec3(0.015), max(rib, veins * 0.35) * leaf);
	if (!FRONT_FACING) {
		tone = mix(tone, vec3(dot(tone, vec3(0.3, 0.6, 0.1))) * vec3(1.15, 1.25, 1.05), 0.55 * leaf);
	}
	ALBEDO = tone;
	ROUGHNESS = 0.62;
	SPECULAR = 0.3;
	BACKLIGHT = tone * 0.6;
}
