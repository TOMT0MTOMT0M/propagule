// Minuscules : éteintes au repos, elles s'allument quand l'eau est cisaillée.
// Sans état : l'âge de l'agitation se relit dans le champ (il décroît en exponentielle),
// et chaque grain en tire ses propres éclairs, brefs et décalés.
shader_type canvas_item;
render_mode unshaded, blend_add;

#include "abyss_common.gdshaderinc"

uniform sampler2D field_tex : filter_linear, repeat_enable;
uniform sampler2D near_tex : filter_linear, repeat_disable;
uniform vec2 camera_um;
uniform vec2 view_um;
uniform float clock;
uniform bool light_pass = false;

varying vec2 v_p;
varying flat vec4 v_look; // lumière propre, flou, hasard, taille
varying flat vec3 v_lit;

float pulse(float t, float fall) {
	return t < 0.0 ? 0.0 : min(t / 0.02, 1.0) * exp(-t / fall);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec2 wander = vec2(sin(clock * 0.31 + seed.z * 60.0), cos(clock * 0.27 + seed.w * 60.0)) * 0.9;
	vec2 rel = fract(seed.xy + (wander - camera_um) / FIELD_SPAN + 0.5) - 0.5;
	vec2 world = camera_um + rel * FIELD_SPAN;
	// Nuages : dense par endroits, presque rien ailleurs.
	float crowd = smoothstep(0.20, 0.54, noise(world * 0.035 + 4.0) + 0.20 * (seed.z - 0.5));
	float level = agitation_at(field_tex, world, clock);
	float age = -AGITATION_TAU * log(max(level, 1e-4));
	float shine = 0.0;
	if (level > 0.02) {
		float delay = seed.z * seed.z * 1.5;
		float fall = 0.10 + 0.14 * seed.w;
		shine = pulse(age - delay, fall) + 0.6 * pulse(age - delay - 0.35 - 0.5 * seed.w, fall);
		shine += 0.35 * pulse(age - delay - 1.0 - 0.7 * seed.w, fall);
		// Au contact, tant que l'eau reste cisaillée : crépitement.
		float crackle = noise(vec2(clock * 5.0 + seed.z * 90.0, seed.w * 90.0));
		shine += smoothstep(0.75, 0.95, level) * smoothstep(0.58, 0.75, crackle);
		shine += 0.05 * level;
	}
	float size = (0.30 + 0.38 * seed.w * seed.w) * crowd;
	float blur = pow(fract(seed.z * 17.0), 3.0);
	float grow = 2.0 + 1.6 * blur;
	float turn = seed.w * TAU + clock * 0.2;
	v_p = VERTEX * grow;
	v_look = vec4(shine, blur, seed.z, size);
	vec2 uv = (world - camera_um) / view_um + 0.5;
	v_lit = textureLod(near_tex, uv, 0.0).rgb;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX;
	float hidden = shine < 0.01 && dot(v_lit, vec3(1.0)) < 0.01 ? 0.0 : 1.0;
	VERTEX = world + corner * grow * size * hidden;
}

void fragment() {
	float d = length(v_p * vec2(0.82, 1.15));
	float shine = v_look.x;
	if (light_pass) {
		COLOR = vec4(LIGHT_FLASH * shine * exp(-d * d * 1.2) * 1.5, 1.0);
	} else {
		float blur = 0.10 + 0.8 * v_look.y;
		float body = 1.0 - smoothstep(1.0 - blur, 1.0 + blur, d);
		float shell = exp(-pow((d - 0.86) / (0.14 + 0.4 * v_look.y), 2.0));
		// Deux points sources dans le grain, plus la lueur qui baigne son corps.
		float a = length(v_p - vec2(0.34, 0.10));
		float b = length(v_p + vec2(0.30, 0.22));
		float points = exp(-a * a * 11.0) + 0.7 * exp(-b * b * 14.0);
		float spread = 1.0 / (1.0 + 3.0 * v_look.y);
		vec3 color = LIGHT_FLASH * shine * (points * 2.6 + body * 0.50 + exp(-d * d * 1.3) * 0.16) * spread;
		color += v_lit * (shell * 0.30 + body * 0.07) * spread;
		COLOR = vec4(color * (1.0 - smoothstep(1.7, 2.0, max(abs(v_p.x), abs(v_p.y)) / (1.0 + 0.8 * v_look.y))), 1.0);
	}
}
