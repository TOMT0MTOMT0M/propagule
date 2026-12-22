shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Roche, béton, acier et écorce : matière projetée sur trois axes en repère d'objet,
// puis coulures, mousse et terre selon l'orientation et la hauteur au-dessus du sol.

#include "ground.gdshaderinc"
#include "tiling.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int layer = 2;
uniform float tiles = 0.55;
uniform float moss = 0.6;
uniform float stains = 0.0;
uniform int imprint = 0; // 1 et 3 : barres disparues (dalle, mur), 2 : profilé disparu
uniform float facets = 0.0; // cassures à arêtes vives
uniform float bury = 0.35;
uniform float relief = 0.8;
uniform vec3 tint = vec3(1.0);
uniform vec3 glow = vec3(0.0); // lueur des cassures (lieu irradié)

varying vec3 local_pos;
varying vec3 raw;
varying vec3 local_n;
varying vec3 world;
varying vec3 world_n;
varying float seed;

#include "cloud_light.gdshaderinc"

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.317, 0.771)));
	local_pos = VERTEX * s + seed * 7.0;
	local_n = NORMAL;
	raw = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL / s, 0.0)).xyz);
}

vec4 tri(sampler2DArray tex, float index, vec3 p, vec3 w) {
	return texture(tex, vec3(p.zy, index)) * w.x + texture(tex, vec3(p.xz, index)) * w.y + texture(tex, vec3(p.xy, index)) * w.z;
}

// Trois axes départagés par la hauteur : une face mange l'autre pierre à pierre, sans voile.
// La pente de la normale revient en repère d'objet, axe par axe.
void tri_skin(float index, vec3 p, vec3 w, out vec4 c, out vec4 d, out vec3 bump) {
	vec4 cx = texture(layers, vec3(p.zy, index));
	vec4 cy = texture(layers, vec3(p.xz, index));
	vec4 cz = texture(layers, vec3(p.xy, index));
	vec4 dx = texture(layer_detail, vec3(p.zy, index));
	vec4 dy = texture(layer_detail, vec3(p.xz, index));
	vec4 dz = texture(layer_detail, vec3(p.xy, index));
	vec3 k = height_mix(vec3(cx.a, cy.a, cz.a), w);
	c = cx * k.x + cy * k.y + cz * k.z;
	d = dx * k.x + dy * k.y + dz * k.z;
	vec2 tx = dx.xy * 2.0 - 1.0;
	vec2 ty = dy.xy * 2.0 - 1.0;
	vec2 tz = dz.xy * 2.0 - 1.0;
	bump = vec3(0.0, tx.y, tx.x) * k.x + vec3(ty.x, 0.0, ty.y) * k.y + vec3(tz.x, tz.y, 0.0) * k.z;
}

// L'acier a disparu : il reste sa forme en creux et la rouille bue par le béton autour.
float steel_gone(vec3 q) {
	if (imprint == 2) {
		q.y -= 0.16;
		vec2 web = abs(q.zy) - vec2(0.03, 0.20);
		vec2 lip = abs(vec2(q.z, abs(q.y) - 0.20)) - vec2(0.13, 0.03);
		return min(length(max(web, 0.0)), length(max(lip, 0.0)));
	}
	vec2 bar = imprint == 1 ? vec2(abs(fract(q.x / 0.42) - 0.5) * 0.42, q.y) : vec2(abs(fract(q.x / 0.46) - 0.5) * 0.46, q.z);
	float other = imprint == 1 ? length(vec2(abs(fract(q.z / 0.42) - 0.5) * 0.42, q.y - 0.02)) : length(vec2(abs(fract(q.y / 0.50) - 0.5) * 0.50, q.z - 0.02));
	return min(length(bar), other) - 0.014;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 w = pow(abs(normalize(local_n)), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = local_pos * tiles;
	vec4 c;
	vec4 d;
	vec3 body_bump;
	tri_skin(float(layer), p, w, c, d, body_bump);
	vec4 wide = tri(layers, float(layer), p * 0.23 + 0.4, w);
	vec3 color = c.rgb * mix(0.72, 1.3, wide.a);
	float rough = d.z;
	float cavity = COLOR.r;
	vec3 n = normalize(world_n);

	// Coulures : bandes verticales sombres sous les arêtes, traînées de rouille.
	float streak = texture(layers, vec3(world.x * 0.55 + world.z * 0.55, world.y * 0.045, 2.0)).a;
	float vertical = 1.0 - abs(n.y);
	color *= 1.0 - stains * vertical * smoothstep(0.42, 0.75, streak) * 0.65;
	if (imprint > 0) {
		float d = max(steel_gone(raw), 0.0);
		// Auréole irrégulière, plus longue vers le bas : l'eau a entraîné la rouille.
		float soak = texture(layers, vec3(raw.xy * 0.8 + raw.z * 0.6, 6.0)).a;
		float drip = imprint == 1 ? 0.0 : max(steel_gone(raw + vec3(0.0, 0.10 + 0.22 * soak, 0.0)), 0.0);
		float rust = smoothstep(0.085, 0.0, d + (soak - 0.5) * 0.07);
		rust = max(rust, 0.55 * smoothstep(0.09, 0.0, drip + (soak - 0.5) * 0.09) * vertical);
		vec3 iron = mix(vec3(0.085, 0.034, 0.018), vec3(0.34, 0.135, 0.045), clamp(soak * 1.2 + smoothstep(0.0, 0.05, d) * 0.4 - 0.2, 0.0, 1.0));
		color = mix(color, iron * (0.7 + 0.6 * c.a), rust * 0.88);
		rough = mix(rough, 0.95, rust);
	}
	color *= mix(0.45, 1.0, cavity);
	if (layer == 2 || layer == 5) {
		color *= site_stone;
	}
	color *= tint;

	vec4 ma = texture(map_a, map_uv(world.xz));
	float above = world.y - ma.x;
	// Mousse : sur les replats, dans les creux et au pied ; projetée sur trois axes, sans étirement.
	vec3 wm = pow(abs(n), vec3(4.0));
	wm /= wm.x + wm.y + wm.z;
	vec4 mc;
	vec4 md;
	vec3 moss_bump;
	tri_skin(1.0, world * 0.9, wm, mc, md, moss_bump);
	// Comme au sol : grains adoucis, touffes inégales, peu de bosses.
	float clump = tone_noise(world.xz * 7.0 + world.y * 5.0) * 0.6 + tone_noise(world.xy * 19.0 + world.z * 13.0) * 0.4;
	mc.rgb = mix(mc.rgb, textureLod(layers, vec3(world.xz, 1.0), 9.0).rgb, 0.55) * (0.55 + 0.9 * clump);
	moss_bump *= 0.45;
	float patchy = texture(layers, vec3(world.xz * 0.11 + world.y * 0.07 + seed, 0.0)).a;
	float foot = smoothstep(0.45, 0.0, above);
	float grow = smoothstep(-0.1, 0.75, n.y) * 0.8 + (1.0 - cavity) * 0.7 + foot * 0.45 + (patchy - 0.5) * 1.6;
	float m = smoothstep(0.62, 0.80, grow * moss * 1.25 + (mc.a - c.a) * 0.35) * step(0.001, moss);
	m *= max(smoothstep(0.2, 0.7, n.y), max(foot, (1.0 - cavity) * 0.6));
	color = mix(color, mc.rgb * site_moss * mix(0.8, 1.25, patchy), m);
	rough = mix(rough, md.z, m);

	// Terre remontée au contact du sol : l'objet sort de terre au lieu d'y être posé.
	vec4 soil = texture(layers, vec3(world.xz * 0.62, 0.0));
	float earth = smoothstep(bury, 0.0, above + (soil.a - 0.5) * bury * 1.4);
	color = mix(color, soil.rgb * site_soil, earth);
	float wet = 1.0 - smoothstep(0.03, 0.22, world.y - river_level(world.z) + (c.a - 0.5) * 0.1);
	color *= mix(1.0, 0.42, wet);
	rough = mix(rough, 0.28, wet * 0.85);

	if (facets > 0.0) {
		vec3 plane = normalize(cross(dFdy(world), dFdx(world)));
		plane *= sign(dot(plane, n) + 1e-4);
		n = normalize(mix(n, plane, facets * smoothstep(9.0, 3.0, length(VERTEX))));
	}
	// La mousse est plaquée en repère du monde, la matière du corps en repère d'objet.
	vec3 body_world = (MODEL_MATRIX * vec4(body_bump, 0.0)).xyz / length(MODEL_MATRIX[0].xyz);
	n = normalize(n + mix(body_world, moss_bump, m) * relief);
	color *= mix(1.0, 0.55, wx_wetness * (1.0 - 0.3 * wet));
	rough = mix(rough, 0.48, wx_wetness * 0.6);
	float white = max(snow_cover(world, n.y), frost_at(world, n.y - 0.05));
	color = mix(color, SNOW_TINT, white);
	rough = mix(rough, 0.7, white);
	ALBEDO = color;
	if (glow != vec3(0.0)) {
		// Veines rares qui battent lentement, dans les creux seulement.
		vec4 vein = tri(layers, 2.0, local_pos * 1.7 + 3.0, w);
		float line = smoothstep(0.035, 0.0, abs(vein.a - 0.47)) * smoothstep(0.42, 0.7, tri(layers, 0.0, local_pos * 0.6, w).a);
		float beat = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TIME * 0.45 + seed * 6.0), 2.0);
		EMISSION = glow * line * beat;
	}
	ROUGHNESS = rough;
	SPECULAR = 0.4 * (1.0 - 0.6 * wx_wetness);
	sun_specular = SPECULAR;
	AO = cavity * mix(1.0, d.w, 0.7) * mix(1.0, 0.45, earth);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

#include "surface_light.gdshaderinc"
