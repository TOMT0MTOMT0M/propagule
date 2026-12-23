shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Tôle et fer rouillés : restes de calamine ou de peinture sombre, écailles qui se soulèvent,
// piqûres, coulures verticales ; métal nu par endroits (un peu brillant), mat ailleurs.

#include "ground.gdshaderinc"
#include "tiling.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler3D dice : filter_linear, repeat_enable;
uniform float tiles = 1.1;
uniform float moss = 0.2;
uniform float wear = 0.5; // 0 : peinture presque entière ; 1 : rouille et métal nu partout
uniform float bury = 0.12;
uniform float relief = 0.8;
uniform vec3 tint = vec3(1.0); // teinte des restes de peinture et de la rouille

varying vec3 local_pos;
varying vec3 local_n;
varying vec3 world;
varying vec3 world_n;
varying float seed;

#include "cloud_light.gdshaderinc"

vec3 hash33(ivec3 c) {
	uvec3 v = uvec3(c) * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return vec3(v >> 8u) / 16777216.0;
}

// Bruit de valeur lu dans un volume de tirages de 32 cases (`remains.gd`) : une lecture au lieu de huit
// tirages, et trois canaux indépendants d'un coup.
vec3 noise33(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(dice, (i + f + 0.5) / 32.0, 0.0).xyz;
}

float noise3(vec3 p) {
	return noise33(p).x;
}

// Graines en volume (huit cases voisines) : ni couture entre axes, ni étirement sur une face oblique.
// x : distance à la plus proche (en cases), y : à la seconde, z et w : deux tirages de la graine.
vec4 seeds(vec3 p) {
	ivec3 base = ivec3(floor(p - 0.5));
	vec4 out_ = vec4(9.0, 9.0, 0.0, 0.0);
	for (int k = 0; k < 8; k++) {
		ivec3 c = base + ivec3(k & 1, (k >> 1) & 1, k >> 2);
		vec3 h = hash33(c);
		float d = distance(p, vec3(c) + 0.15 + 0.7 * h);
		if (d < out_.x) {
			out_ = vec4(d, out_.x, fract(h.x * 13.7 + h.y * 5.1), fract(h.z * 17.3 + h.x * 3.3));
		} else {
			out_.y = min(out_.y, d);
		}
	}
	return out_;
}

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.317, 0.771)));
	local_pos = VERTEX * s + seed * 7.0;
	local_n = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL / s, 0.0)).xyz);
}

// Une face vue à plat : pavage par hexagones près (`hex` à 1), lecture simple au-delà.
Skin face_skin(float index, vec2 uv, vec2 dx, vec2 dy, float hex, float spin) {
	if (hex <= 0.0) {
		return skin_at(layers, layer_detail, index, uv, dx, dy, mat2(1.0));
	}
	Skin near_skin = hex_skin(layers, layer_detail, index, uv, dx, dy, spin);
	if (hex >= 1.0) {
		return near_skin;
	}
	Skin far_skin = skin_at(layers, layer_detail, index, uv, dx, dy, mat2(1.0));
	return skin_mix(far_skin, near_skin, far_skin, vec3(1.0 - hex, hex, 0.0));
}

// Les seules vues que la face regarde sont lues. La pente de la normale revient en repère d'objet.
Skin tri_skin(float index, vec3 p, vec3 px, vec3 py, vec3 w, float hex, out vec3 bump) {
	Skin sx = Skin(vec3(0.0), 0.0, vec2(0.0), 0.0, 0.0);
	Skin sy = sx;
	Skin sz = sx;
	if (w.x > 0.0) {
		sx = face_skin(index, p.zy, px.zy, py.zy, hex, 0.12);
	}
	if (w.y > 0.0) {
		sy = face_skin(index, p.xz, px.xz, py.xz, hex, 1.0);
	}
	if (w.z > 0.0) {
		sz = face_skin(index, p.xy, px.xy, py.xy, hex, 0.12);
	}
	vec3 k = height_mix(vec3(sx.h, sy.h, sz.h), w) * step(vec3(0.00001), w);
	k /= k.x + k.y + k.z;
	bump = vec3(0.0, sx.tilt.y, sx.tilt.x) * k.x + vec3(sy.tilt.x, 0.0, sy.tilt.y) * k.y + vec3(sz.tilt.x, sz.tilt.y, 0.0) * k.z;
	return skin_mix(sx, sy, sz, k);
}

vec3 axes(vec3 n) {
	vec3 w = n * n;
	w *= w * w;
	w /= w.x + w.y + w.z;
	w *= step(vec3(0.08), w);
	return w / (w.x + w.y + w.z);
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(VERTEX);
	vec3 lx = dFdx(local_pos);
	vec3 ly = dFdy(local_pos);
	vec3 gl = cross(ly, lx);
	gl = dot(gl, gl) > 1e-20 ? normalize(gl) : normalize(local_n);
	vec3 wx = dFdx(world);
	vec3 wy = dFdy(world);
	vec3 gw = cross(wy, wx);
	vec3 n = normalize(world_n);
	gw = dot(gw, gw) > 1e-20 ? normalize(gw) * sign(dot(gw, n) + 1e-6) : n;
	float pixel = max(length(lx), length(ly));
	float near_ = 1.0 - smoothstep(0.004, 0.012, pixel);
	vec3 body_bump;
	Skin body = tri_skin(6.0, local_pos * tiles, lx * tiles, ly * tiles, axes(gl), hex_tiling ? 1.0 - smoothstep(20.0, 30.0, dist) : 0.0, body_bump);
	float cavity = COLOR.r;
	float above = world.y - texture(map_a, map_uv(world.xz)).x;
	float vertical = smoothstep(0.75, 0.35, abs(gw.y));
	float height = 0.0;

	// La rouille : brun noir au cœur, brun rouge, ocre aux bords des plaques.
	float huge = noise3(local_pos * 1.1 + seed * 31.0);
	float mid = noise3(local_pos * 4.7 + 9.0) * 0.65 + noise3(local_pos * 13.0) * 0.35;
	float age = mid * 0.62 + huge * 0.38;
	vec3 color = mix(vec3(0.036, 0.020, 0.015), vec3(0.108, 0.047, 0.027), smoothstep(0.30, 0.50, age));
	color = mix(color, vec3(0.235, 0.138, 0.066), smoothstep(0.55, 0.72, age));
	float grain = clamp(dot(body.color, vec3(0.2126, 0.7152, 0.0722)) / 0.11, 0.35, 2.0);
	color *= mix(1.0, grain, 0.6);
	float rough = 0.92;
	float metallic = 0.0;

	// Écailles : la croûte se soulève en plaques au bord net.
	vec4 flake = seeds(local_pos * 24.0 + (noise33(local_pos * 31.0) - 0.5) * 1.7);
	float crusty = smoothstep(0.52, 0.70, noise3(local_pos * 2.6 + 21.0) + (wear - 0.5) * 0.3) * near_;
	float crack = 1.0 - smoothstep(0.0, 0.09, flake.y - flake.x);
	color *= 1.0 - crusty * crack * 0.35 * smoothstep(0.35, 0.65, noise3(local_pos * 23.0));
	color *= mix(1.0, mix(0.8, 1.25, flake.z), crusty);
	height += crusty * flake.w * 0.0025 * smoothstep(0.0, 0.3, flake.y - flake.x);
	// Piqûres.
	vec4 pit = seeds(local_pos * 55.0);
	float hole = smoothstep(0.32, 0.16, pit.x) * step(0.66, pit.w) * near_;
	color *= 1.0 - 0.65 * hole;
	height -= hole * 0.0015;

	// Restes de calamine et de peinture : plaques sombres au bord dentelé, cernées d'ocre.
	float coat = noise3(local_pos * 2.2 + 47.0) * 0.7 + noise3(local_pos * 8.0) * 0.22 + noise3(local_pos * 37.0) * 0.08;
	float level = 0.43 + wear * 0.36;
	// Bord mangé : la peinture part en écailles, puis en poussière.
	coat += (noise3(local_pos * 90.0) - 0.5) * 0.09 + (flake.z - 0.5) * 0.10 * near_;
	float paint = smoothstep(level, level + 0.075, coat - 0.10 * smoothstep(0.55, 0.8, mid)) * mix(0.55, 0.92, noise3(local_pos * 6.0 + 3.0));
	float rim = smoothstep(level - 0.05, level, coat) * (1.0 - paint);
	color = mix(color, vec3(0.215, 0.120, 0.055), rim * 0.6);
	vec3 skin_ = mix(vec3(0.040, 0.040, 0.043), vec3(0.085, 0.125, 0.115), step(0.5, fract(seed * 5.3))) * mix(0.75, 1.25, mid);
	color = mix(color, skin_, paint);
	rough = mix(rough, 0.74, paint);
	height += paint * 0.0016 * near_;

	// Métal à nu : les endroits frottés et les arêtes.
	float bend = length(fwidth(local_n)) / max(pixel, 1e-4);
	float worn = 0.6 * smoothstep(0.78, 0.92, noise3(local_pos * 3.3 + 71.0) * 0.7 + noise3(local_pos * 19.0) * 0.3 + (wear - 0.5) * 0.2);
	worn = max(worn, smoothstep(18.0, 40.0, bend) * smoothstep(0.45, 0.65, mid));
	color = mix(color, vec3(0.15, 0.130, 0.115) * mix(0.7, 1.2, noise3(local_pos * 60.0)), worn);
	rough = mix(rough, 0.42, worn);
	metallic = mix(paint * 0.08, 0.7, worn);

	// Coulures de rouille sur les faces debout, par-dessus tout.
	if (vertical > 0.0) {
		vec2 side = abs(gw.xz);
		side *= side;
		side /= side.x + side.y + 1e-4;
		float fall = tone_noise(vec2(world.z * 11.0, world.y * 1.1 + seed * 9.0)) * side.x + tone_noise(vec2(world.x * 11.0, world.y * 1.1 + seed * 9.0)) * side.y;
		float thin = tone_noise(vec2(world.z * 37.0, world.y * 2.6)) * side.x + tone_noise(vec2(world.x * 37.0, world.y * 2.6)) * side.y;
		float streak = smoothstep(0.46, 0.74, fall * 0.65 + thin * 0.35) * vertical;
		color = mix(color, mix(vec3(0.060, 0.026, 0.014), vec3(0.175, 0.088, 0.038), thin), streak * 0.75);
		rough = mix(rough, 0.9, streak);
		metallic *= 1.0 - streak * 0.8;
	}
	color *= mix(0.45, 1.0, cavity) * tint;

	float m = 0.0;
	if (moss > 0.001) {
		float grow = smoothstep(0.35, 0.9, gw.y) * 0.7 + smoothstep(0.30, 0.0, above) * 0.5 + (1.0 - cavity) * 0.5;
		grow += (noise3(world * 2.3 + 4.0) - 0.55) * 1.0 + (noise3(world * 9.0) - 0.5) * 0.6 + (noise3(world * 33.0) - 0.5) * 0.3;
		m = smoothstep(0.66, 0.74, grow * moss * 1.6);
		float cushion = noise3(world * 19.0);
		vec3 green = mix(vec3(0.030, 0.050, 0.010), vec3(0.130, 0.190, 0.030), smoothstep(0.2, 0.8, cushion)) * mix(0.7, 1.3, noise3(world * 90.0));
		color = mix(color, green * site_moss, m);
		rough = mix(rough, 0.96, m);
		metallic *= 1.0 - m;
		height = mix(height, cushion * 0.014, m);
	}

	vec4 soil = vec4(0.0, 0.0, 0.0, 0.5);
	if (above < bury * 1.8) {
		soil = texture(layers, vec3(world.xz * 0.62 + world.y * 0.31, 0.0));
	}
	float earth = smoothstep(bury, 0.0, above + (soil.a - 0.5) * bury * 1.4);
	color = mix(color, soil.rgb * site_soil, earth);
	metallic *= 1.0 - earth;
	float wet = 1.0 - smoothstep(0.03, 0.22, world.y - river_level(world.z));
	color *= mix(1.0, 0.45, wet);
	rough = mix(rough, 0.25, wet * 0.85);

	vec3 body_world = (MODEL_MATRIX * vec4(body_bump, 0.0)).xyz / length(MODEL_MATRIX[0].xyz);
	n = normalize(n + body_world * relief * 0.55 * (1.0 - 0.8 * paint) * (1.0 - m));
	vec3 r1 = cross(wy, n);
	vec3 r2 = cross(n, wx);
	float det = dot(wx, r1);
	if (abs(det) > 1e-12) {
		vec3 slope = (r1 * dFdx(height) + r2 * dFdy(height)) / det;
		n = normalize(n - slope / max(1.0, length(slope) / 1.5));
	}
	color *= mix(1.0, 0.6, wx_wetness * (1.0 - 0.3 * wet));
	rough = mix(rough, 0.28, wx_wetness * 0.6);
	float white = max(snow_cover(world, n.y), frost_at(world, n.y - 0.05));
	color = mix(color, SNOW_TINT, white);
	rough = mix(rough, 0.7, white);
	metallic *= 1.0 - white;
	ALBEDO = color;
	ROUGHNESS = rough;
	METALLIC = metallic;
	SPECULAR = 0.45 * (1.0 - 0.5 * wx_wetness);
	sun_specular = SPECULAR;
	AO = cavity * mix(1.0, 0.45, earth);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

#include "surface_light.gdshaderinc"
