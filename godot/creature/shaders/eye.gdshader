shader_type spatial;
render_mode cull_back;
// Œil : l'iris est peint sous une cornée lisse. Axe optique = +Z local, sphère de rayon 1.

#include "organic.gdshaderinc"

uniform vec3 iris_inner : source_color = vec3(0.55, 0.33, 0.08);
uniform vec3 iris_outer : source_color = vec3(0.16, 0.08, 0.03);
uniform vec3 sclera : source_color = vec3(0.10, 0.07, 0.05);
uniform vec2 pupil = vec2(0.22, 0.12); // demi-axes horizontal, vertical
uniform float iris_size = 0.72;

varying vec3 local;

void vertex() { local = VERTEX; }

void fragment() {
	vec3 p = normalize(local);
	// Réfraction : on enfonce le plan de l'iris derrière la cornée.
	vec3 v = normalize((inverse(VIEW_MATRIX * MODEL_MATRIX) * vec4(VIEW, 0.0)).xyz);
	vec3 r = refract(-v, p, 1.0 / 1.33);
	float depth = max(p.z - 0.62, 0.0);
	vec2 q = p.xy + r.xy / max(-r.z, 0.35) * depth * 0.8;
	if (p.z < 0.62) { q = p.xy; }
	float d = length(q) / iris_size;
	float a = atan(q.y, q.x);
	vec2 ring = vec2(cos(a), sin(a));
	float fibre = noise_d(vec3(ring * 16.0, d * 2.2)).x + 0.6 * noise_d(vec3(ring * 37.0, d * 4.0)).x;
	float e = length(q / pupil);
	vec3 col = mix(iris_inner, iris_outer, smoothstep(0.35, 1.0, d + fibre * 0.22));
	col *= 1.0 + fibre * 1.1;
	col = mix(col, iris_inner * 1.5, exp(-pow((e - 1.18) * 5.0, 2.0)) * 0.6);
	col = mix(col, sclera, smoothstep(0.90, 1.02, d));
	col *= 1.0 - 0.75 * exp(-pow((d - 0.97) * 9.0, 2.0));
	col *= smoothstep(0.90, 1.04, e);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.9));
	ROUGHNESS = 0.04;
	SPECULAR = 0.6;
	SSS_STRENGTH = 0.0;
}
