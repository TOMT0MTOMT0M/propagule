shader_type spatial;
render_mode cull_back;
// La surface de la neige, près de la créature : une grille fine posée sur le terrain, haute de
// l'épaisseur du manteau, creusée et relevée par la carte des traces (landscape/traces.gd).

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/cloud_light.gdshaderinc"
#include "snow_field.gdshaderinc"
#include "res://landscape/shaders/traces.gdshaderinc"

global uniform float wx_snowfall;

varying vec3 world;
varying flat float mesh_half;
varying vec3 facet;
varying float glint;

// Lue en cinq points : la grille (3 cm) ne fait plus de dents de scie sur les parois.
vec3 marks(vec2 w) {
	float m = traces_mask(w);
	if (m <= 0.0) {
		return vec3(0.0);
	}
	const vec2 e = vec2(0.022, 0.0);
	vec3 sum = traces_at(w).rgb * 2.0;
	sum += traces_at(w + e.xy).rgb + traces_at(w - e.xy).rgb;
	sum += traces_at(w + e.yx).rgb + traces_at(w - e.yx).rgb;
	return sum / 6.0 * m;
}

// Bourrelet en mottes, pas un boudin lisse.
float clods(vec2 w) {
	return tone_noise(w * 11.0) * 0.7 + tone_noise(w * 27.0) * 0.3;
}

// Rides du vent et petites bosses du manteau frais.
float ripples(vec2 w) {
	vec2 d = wind_dir();
	float along = dot(w, d) + tone_noise(w * 0.7) * 1.3;
	float ride = sin(along * 9.0) * 0.5 + 0.5;
	return (ride * ride * tone_noise(w * 0.45 + 5.0) - 0.25) * 0.022 + (tone_noise(w * 3.3) - 0.5) * 0.022;
}

float relief(vec2 w, out float base) {
	base = snow_height(w);
	vec3 m = marks(w);
	float soft = smoothstep(0.02, 0.10, base);
	float lumps = clods(w);
	float crumbs = m.b * (lumps - 0.5) * 0.012; // fond de trace grumeleux
	float h = base + ripples(w) * soft * (1.0 - m.b) - m.r + m.g * (0.6 + 0.9 * lumps) + crumbs;
	// Au fond d'une trace il reste un peu de neige tassée ; là où la neige manque, rien.
	return max(h, min(base, 0.010 + lumps * 0.012));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float base;
	float h = relief(world.xz, base);
	vec2 k = abs(world.xz - snow_patch.xy);
	float edge = max(k.x, k.y);
	float ground = textureLod(map_a, map_uv(world.xz), 0.0).x;
	world.y = ground + (base > 0.006 ? h : -0.08) - smoothstep(snow_patch.z - 0.8, snow_patch.z, edge) * 0.04;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	sun_at = world;
	float base;
	float here = relief(world.xz, base);
	if (base < 0.008) {
		discard;
	}
	float dist = length(VERTEX);
	float e = clamp(dist * 0.004, 0.012, 0.12);
	float spare;
	float dx = relief(world.xz + vec2(e, 0.0), spare) - relief(world.xz - vec2(e, 0.0), spare);
	float dz = relief(world.xz + vec2(0.0, e), spare) - relief(world.xz - vec2(0.0, e), spare);
	vec2 g = textureLod(map_b, map_uv(world.xz), 0.0).xy + vec2(dx, dz) / (2.0 * e);
	// La silhouette du pied : la carte lue sans le flou de la géométrie, et sa pente au plus fin.
	vec3 m = marks(world.xz);
	float show = traces_mask(world.xz) * smoothstep(9.0, 4.0, dist);
	float hidden = 0.0;
	float sole = 0.0;
	if (show > 0.0) {
		vec3 sharp = traces_at(world.xz).rgb;
		const vec2 r = vec2(0.008, 0.0);
		float sx = traces_at(world.xz + r.xy).r - traces_at(world.xz - r.xy).r;
		float sz = traces_at(world.xz + r.yx).r - traces_at(world.xz - r.yx).r;
		g += clamp(-vec2(sx, sz) / (2.0 * r.x), vec2(-1.6), vec2(1.6)) * 0.6 * show;
		m = mix(m, sharp, show * 0.85);
		// Ombre du bord sur le fond : la silhouette et les doigts se lisent même en plein blanc.
		hidden = trace_shade(world.xz, vec2(1.0)) * show;
		sole = smoothstep(0.004, 0.012, sharp.r) * show;
	}
	// Grain des cristaux, visible au près.
	float near = smoothstep(7.0, 1.0, dist);
	vec2 q = world.xz * 70.0;
	vec2 grain = vec2(tone_noise(q) - tone_noise(q + vec2(0.7, 0.0)), tone_noise(q) - tone_noise(q + vec2(0.0, 0.7)));
	vec2 q2 = world.xz * 19.0;
	vec2 lumpy = vec2(tone_noise(q2) - tone_noise(q2 + vec2(0.6, 0.0)), tone_noise(q2) - tone_noise(q2 + vec2(0.0, 0.6)));
	g += (grain * 0.28 * near + lumpy * 0.14) * (1.0 - m.b * 0.55) + lumpy * min(m.g * 40.0, 1.0) * 0.5;
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	float hollow = clamp(m.r / 0.14, 0.0, 1.0);
	vec3 fresh = vec3(0.70, 0.735, 0.80) * (0.95 + 0.10 * tone_noise(world.xz * 2.1));
	vec3 packed = vec3(0.50, 0.565, 0.70);
	// De grandes plages : croûte lissée par le vent, plus claire ; poudre mate, un peu plus froide.
	float crust = smoothstep(0.42, 0.68, tone_noise(world.xz * 0.23 + 3.0) * 0.7 + tone_noise(world.xz * 0.9) * 0.3);
	fresh *= mix(vec3(0.90, 0.93, 0.97), vec3(1.05, 1.03, 1.0), crust);
	vec3 color = mix(fresh, packed, m.b * (0.45 + 0.55 * hollow));
	// La lumière qui traverse la neige bleuit les creux.
	color *= mix(vec3(1.0), vec3(0.66, 0.79, 1.02), hollow);
	color *= mix(vec3(1.0), vec3(0.80, 0.86, 0.96), sole) * mix(vec3(1.0), vec3(0.62, 0.72, 0.90), hidden);
	// Manteau mince : le sol sombre transparaît par plaques.
	float thin = 1.0 - smoothstep(0.008, 0.05, here + (tone_noise(world.xz * 23.0) - 0.5) * 0.03);
	color = mix(color, vec3(0.20, 0.19, 0.17), thin * 0.75);
	ALBEDO = color;
	ROUGHNESS = mix(mix(0.80, 0.56, crust), 0.42, m.b);
	SPECULAR = 0.25;
	sun_specular = 0.25;
	AO = 1.0 - hollow * 0.5;
	AO_LIGHT_AFFECT = 0.35;
	BACKLIGHT = vec3(0.10, 0.16, 0.26) * (1.0 - m.b);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// Scintillement : quelques cristaux orientés au hasard renvoient le soleil.
	vec2 cell = floor(world.xz * 160.0);
	vec3 r = vec3(tone_hash(cell), tone_hash(cell + 19.0), tone_hash(cell + 37.0));
	facet = normalize((VIEW_MATRIX * vec4(n + (r - 0.5) * vec3(1.3, 0.4, 1.3), 0.0)).xyz);
	glint = step(0.90, tone_hash(cell + 71.0)) * smoothstep(9.0, 2.0, dist) * (1.0 - m.b);
}

void light() {
	vec3 sun = LIGHT_COLOR * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		sun *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME);
	}
	// Diffusion dans le manteau : la lumière déborde un peu sur le versant à l'ombre, en bleu.
	float raw = dot(NORMAL, LIGHT);
	float wrap = clamp((raw + 0.18) / 1.18, 0.0, 1.0);
	vec3 bleed = mix(vec3(0.55, 0.72, 1.0), vec3(1.0), smoothstep(0.0, 0.5, raw));
	DIFFUSE_LIGHT += sun * wrap * bleed / PI;
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += sun * clamp(raw, 0.0, 1.0) * (pow(clamp(dot(NORMAL, h), 0.0, 1.0), 24.0) * 0.05 + glint * pow(clamp(dot(facet, h), 0.0, 1.0), 220.0) * 6.0);
}
