shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Roche, béton, acier et écorce : matière projetée sur trois axes en repère d'objet,
// puis coulures, mousse et terre selon l'orientation et la hauteur au-dessus du sol.

#include "ground.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int layer = 2;
uniform float tiles = 0.55;
uniform float moss = 0.6;
uniform float stains = 0.0;
uniform float rust_bleed = 0.0;
uniform float bury = 0.35;
uniform float relief = 0.8;

varying vec3 local_pos;
varying vec3 local_n;
varying vec3 world;
varying vec3 world_n;
varying float seed;

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.317, 0.771)));
	local_pos = VERTEX * s + seed * 7.0;
	local_n = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL / s, 0.0)).xyz);
}

vec4 tri(sampler2DArray tex, float index, vec3 p, vec3 w) {
	return texture(tex, vec3(p.zy, index)) * w.x + texture(tex, vec3(p.xz, index)) * w.y + texture(tex, vec3(p.xy, index)) * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(local_n)), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = local_pos * tiles;
	vec4 c = tri(layers, float(layer), p, w);
	vec4 d = tri(layer_detail, float(layer), p, w);
	vec4 wide = tri(layers, float(layer), p * 0.23 + 0.4, w);
	vec3 color = c.rgb * mix(0.72, 1.3, wide.a);
	float rough = d.z;
	float cavity = COLOR.r;
	vec3 n = normalize(world_n);

	// Coulures : bandes verticales sombres sous les arêtes, traînées de rouille.
	float streak = texture(layers, vec3(world.x * 0.55 + world.z * 0.55, world.y * 0.045, 2.0)).a;
	float vertical = 1.0 - abs(n.y);
	color *= 1.0 - stains * vertical * smoothstep(0.42, 0.75, streak) * 0.65;
	float bleed = smoothstep(0.60, 0.78, texture(layers, vec3(world.z * 0.4 + world.x * 0.6 + 0.3, world.y * 0.06 + seed, 5.0)).a) * rust_bleed;
	color = mix(color, vec3(0.20, 0.085, 0.032) * (0.6 + 0.8 * c.a), bleed * 0.7);
	color *= mix(0.45, 1.0, cavity);

	vec4 ma = texture(map_a, map_uv(world.xz));
	float above = world.y - ma.x;
	// Mousse : dessus, creux et pied de l'objet.
	vec4 mc = texture(layers, vec3(world.xz * 0.9 + world.y * 0.4, 1.0));
	vec4 md = texture(layer_detail, vec3(world.xz * 0.9 + world.y * 0.4, 1.0));
	float patchy = texture(layers, vec3(world.xz * 0.11 + world.y * 0.07 + seed, 0.0)).a;
	float grow = smoothstep(-0.1, 0.75, n.y) * 0.8 + (1.0 - cavity) * 0.7 + smoothstep(0.7, 0.0, above) * 0.45 + (patchy - 0.5) * 1.6;
	float m = smoothstep(0.62, 0.80, grow * moss * 1.25 + (mc.a - c.a) * 0.35) * step(0.001, moss);
	color = mix(color, mc.rgb * mix(0.8, 1.25, patchy), m);
	rough = mix(rough, md.z, m);

	// Terre remontée au contact du sol : l'objet sort de terre au lieu d'y être posé.
	vec4 soil = texture(layers, vec3(world.xz * 0.62, 0.0));
	float earth = smoothstep(bury, 0.0, above + (soil.a - 0.5) * bury * 1.4);
	color = mix(color, soil.rgb, earth);
	float wet = 1.0 - smoothstep(0.03, 0.22, world.y - river_level(world.z) + (c.a - 0.5) * 0.1);
	color *= mix(1.0, 0.42, wet);
	rough = mix(rough, 0.28, wet * 0.85);

	vec2 tilt = mix(d.xy, md.xy, m) * 2.0 - 1.0;
	vec3 bump = tilt.x * (w.x * vec3(0.0, 0.0, 1.0) + (w.y + w.z) * vec3(1.0, 0.0, 0.0)) + tilt.y * (w.y * vec3(0.0, 0.0, 1.0) + (w.x + w.z) * vec3(0.0, 1.0, 0.0));
	n = normalize(n + (MODEL_MATRIX * vec4(bump, 0.0)).xyz / length(MODEL_MATRIX[0].xyz) * relief);
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	AO = cavity * mix(1.0, d.w, 0.7) * mix(1.0, 0.45, earth);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
