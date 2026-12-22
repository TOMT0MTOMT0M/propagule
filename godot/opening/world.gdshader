// Plein écran : la Terre, la descente et la mer, dans un seul espace continu.
shader_type canvas_item;
render_mode unshaded;

#include "res://opening/world.gdshaderinc"

// Étoiles : une par case d'une grille sur les faces d'un cube, taille d'un pixel environ.
vec3 stars(vec3 rd, float px) {
	vec3 a = abs(rd);
	float m = max(a.x, max(a.y, a.z));
	int side = a.x == m ? 5 : (a.y == m ? 9 : 13);
	vec2 face = side == 5 ? rd.yz / a.x : (side == 9 ? rd.xz / a.y : rd.xy / a.z);
	vec2 q = face * 90.0;
	uint h = cell_hash(ivec3(ivec2(floor(q)), side));
	vec4 luck = vec4(uvec4(h, h >> 8u, h >> 16u, h >> 24u) & uvec4(255u)) / 255.0;
	float d = length(fract(q) - 0.2 - 0.6 * luck.xy) / 90.0 / px;
	// Exposée pour la Terre éclairée, la nuit n'en montre presque pas.
	float power = pow(luck.z, 12.0) * 0.22 + 0.001;
	return mix(vec3(1.0, 0.80, 0.62), vec3(0.72, 0.84, 1.0), luck.w) * power * exp(-d * d * 1.1);
}

uniform vec2 pixel = vec2(0.00052, 0.00093); // inverse de la taille du décor

void fragment() {
	float aspect = pixel.y / pixel.x;
	vec2 at = (UV - 0.5) * vec2(2.0 * aspect, -2.0) * tan_half;
	vec3 rd = normalize(view_basis * vec3(at, -1.0));
	float px = 2.0 * tan_half * pixel.y;
	vec3 color = world(cam, rd, px, 0.15 + 0.7 * fract(hash_px(FRAGCOORD.xy) + clock * 37.08), true);
	vec2 sea = shell(cam, rd, 0.0);
	if (cam.y > 60.0 && !(sea.x < sea.y && sea.x > 0.0)) {
		color += stars(rd, px) * exp(-dot(color, vec3(30.0))) * smoothstep(60.0, 400.0, cam.y);
	}
	COLOR = vec4(develop(color) + (hash_px(FRAGCOORD.xy + 17.0) - 0.5) / 255.0, 1.0);
}
