// Neige organique : ne brille jamais seule. Son éclat est celui de la lumière diffusée à
// l'endroit où elle flotte, donc elle n'existe à l'image que près d'une source.
shader_type canvas_item;
render_mode unshaded, blend_add;

#include "abyss_common.gdshaderinc"

uniform sampler2D near_tex : filter_linear, repeat_disable;
uniform sampler2D wide_tex : filter_linear, repeat_disable;
uniform vec2 camera_um;
uniform vec2 view_um;
uniform float clock;

varying vec2 v_p;
varying flat vec3 v_lit;
varying flat vec2 v_look; // flou, hasard

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float depth = seed.w * 2.0 - 1.0;
	float parallax = 1.0 + depth * 0.45;
	vec2 span = view_um * 1.15;
	vec2 drift = vec2(0.5, 0.9) * clock + vec2(sin(clock * 0.2 + seed.x * 50.0), cos(clock * 0.23 + seed.y * 50.0));
	vec2 rel = (fract(seed.xy + (drift - camera_um * parallax) / span) - 0.5) * span;
	vec2 uv = rel / view_um + 0.5;
	vec3 light = textureLod(near_tex, uv, 0.0).rgb + textureLod(wide_tex, uv, 0.0).rgb * 0.5;
	// Seuil doux : sous un certain éclairement, la caméra ne voit rien.
	float seen = dot(light, vec3(0.3, 0.5, 0.5));
	light *= smoothstep(0.004, 0.05, seen);
	float blur = depth * depth;
	float size = 0.11 + 0.26 * seed.z * seed.z + 1.5 * blur;
	v_p = VERTEX;
	v_look = vec2(blur, seed.z);
	v_lit = light * (0.20 + 2.2 * exp(-blur * 7.0));
	VERTEX = camera_um + rel + VERTEX * size * (seen > 0.004 ? 1.0 : 0.0);
}

void fragment() {
	float a = atan(v_p.y, v_p.x);
	float ragged = 1.0 - 0.22 * (1.0 - v_look.x) * (0.5 + 0.5 * sin(a * 3.0 + v_look.y * 40.0));
	float d = length(v_p) / ragged;
	float soft = mix(0.45, 0.12, v_look.x);
	float shape = 1.0 - smoothstep(1.0 - soft, 1.0, d);
	shape *= mix(1.0, 0.55 + 0.45 * smoothstep(0.5, 0.9, d), v_look.x);
	COLOR = vec4(v_lit * shape * vec3(1.6, 1.0, 0.95), 1.0);
}
