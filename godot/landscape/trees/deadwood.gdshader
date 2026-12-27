shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, world_vertex_coords;
// Bois mort du sous-bois (troncs couchés, souches, galettes de racines, branches) : les écorces de
// `bark.gdshader`, mais la mousse vient du dessus, l'écorce tombe par plaques, la cassure montre le coeur.
// Une seule matière pour toutes les essences : l'instance dit laquelle.
//
// INSTANCE_CUSTOM : couche d'écorce, mousse 0..1, écorce tombée 0..1, tirage.
// COLOR : r ombre, g bois de coeur à nu, b bois fin (relief adouci), a écorce tombée en plus.
// UV2 : x matière (0 bois, 1 terre, 2 champignon), y place dans le champignon (0 attache, 1 bord).
// Éclairage, mouillé, neige et givre comme `bark.gdshader`. À passer par `forest_skins.gd` (`faded`).

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/wind.gdshaderinc"

uniform sampler2DArray bark_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bark_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer_dead = 9.0;
uniform float sway = 0.0; // rameaux fins seulement
uniform float moss_light = 1.0;

varying vec3 world_n;
varying flat float seed;
varying flat vec3 foot;
varying flat vec4 lot;
varying vec2 matter;

#include "res://landscape/shaders/cloud_light.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = fract(dot(o.xz, vec2(0.37109375, 0.712890625)));
	foot = o;
	lot = INSTANCE_CUSTOM;
	matter = UV2;
	world_n = NORMAL;
	float h = max(VERTEX.y - o.y, 0.0);
	VERTEX.xz += wind_dir() * wind_gust(o.xz, TIME) * h * 0.03 * sway * wind_power * wind_force();
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sun_at = world;
	// Compté depuis le pied : rien ne change quand l'origine du monde bouge.
	vec3 spot = world - foot + seed * 37.0;
	vec3 wn = normalize(world_n);
	vec2 uv = UV + vec2(seed, seed * 3.0);
	vec2 long_ = vec2(UV.x * 1.7, UV.y * 2.3) + lot.w * 19.0;
	float coarse = tone_noise(long_);
	float ragged = tone_noise(long_ * 4.3);
	vec4 bark = texture(bark_color, vec3(uv, lot.x));
	vec4 bark_n = texture(bark_normal, vec3(uv, lot.x));
	vec4 grey = texture(bark_color, vec3(uv, layer_dead));
	vec4 grey_n = texture(bark_normal, vec3(uv, layer_dead));
	// L'écorce tombe par plaques ; les plus hautes tiennent le plus longtemps.
	float gone = smoothstep(0.46, 0.54, lot.z + COLOR.a * 0.6 + (coarse - 0.5) * 0.9 + (ragged - 0.5) * 0.45 + (0.5 - bark.a) * 0.25 - 0.02);
	vec4 c = mix(bark, grey, gone);
	vec4 n = mix(bark_n, grey_n, gone);
	vec3 color = c.rgb * mix(0.80, 1.12, lot.w) * mix(0.72, 1.18, coarse);
	// Lèvre sombre sous l'écorce qui se soulève.
	color *= 1.0 - 0.55 * gone * (1.0 - gone) * 4.0;
	float rough = n.b;
	float relief = 1.0;
	// Coeur : bois pâle fraîchement cassé, ou brun rouge pourri en cubes.
	float grain = dot(grey.rgb, vec3(0.333));
	vec3 heart = mix(vec3(0.215, 0.150, 0.092), vec3(0.090, 0.050, 0.028), smoothstep(0.25, 0.75, lot.z + (ragged - 0.5) * 0.6));
	color = mix(color, heart * mix(0.5, 1.4, clamp(grain * 2.6, 0.0, 1.0)), COLOR.g);
	float grow = 0.0;
	float height = c.a;
	if (matter.x > 1.5) {
		// Champignon en console : zones brunes, bord crème, dessous crème.
		float zone = 0.5 + 0.5 * sin(matter.y * 23.0 + ragged * 3.0);
		vec3 top = mix(vec3(0.075, 0.040, 0.022), vec3(0.26, 0.15, 0.075), zone * 0.6 + matter.y * 0.4);
		top = mix(top, vec3(0.36, 0.28, 0.17), smoothstep(0.84, 0.99, matter.y));
		color = mix(vec3(0.28, 0.22, 0.145), top, smoothstep(-0.05, 0.15, wn.y));
		rough = 0.7;
		relief = 0.0;
		height = 1.0;
	} else {
		if (matter.x > 0.5) {
			// Terre arrachée : mottes, radicelles pâles, aiguilles prises dedans.
			float clod = tone_noise(spot.xy * 7.0 + spot.z * 5.0) * 0.4 + tone_noise(spot.zy * 23.0 + spot.x * 19.0) * 0.32 + tone_noise(spot.zy * 71.0 + spot.x * 67.0) * 0.28;
			clod = smoothstep(0.25, 0.75, clod);
			float hair = tone_noise(vec2(spot.z * 150.0 + spot.x * 90.0, spot.y * 22.0));
			color = mix(vec3(0.014, 0.009, 0.006), vec3(0.095, 0.060, 0.035), clod);
			color = mix(color, vec3(0.21, 0.15, 0.09), smoothstep(0.84, 0.95, hair) * 0.4);
			rough = 0.96;
			relief = 0.25;
			height = clod;
		}
		// Mousse : du dessus et du côté de l'ombre (nord), en coussins francs.
		float patch_ = tone_noise(spot.xz * 1.7 + spot.y * 1.3) * 0.50 + tone_noise(spot.xz * 6.3 + spot.y * 5.0) * 0.32 + tone_noise(spot.xy * 23.0 + spot.z * 17.0) * 0.18;
		float face = smoothstep(-0.35, 0.95, wn.y + 0.35 * max(-wn.z, 0.0));
		grow = smoothstep(0.44, 0.62, lot.y * (0.08 + 0.78 * face) + (patch_ - 0.5) * 1.7 + (0.5 - height) * 0.35) * step(0.01, lot.y);
		grow *= (1.0 - 0.75 * COLOR.b) * (1.0 - 0.8 * step(0.5, matter.x));
		float tuft = tone_noise(spot.xz * 47.0 + spot.y * 41.0);
		float fuzz = tone_noise(spot.xy * 131.0 + spot.z * 113.0);
		vec3 green = mix(vec3(0.014, 0.022, 0.006), vec3(0.062, 0.084, 0.020), tuft * 0.55 + fuzz * 0.45);
		green = mix(green, vec3(0.085, 0.088, 0.028), 0.5 * smoothstep(0.4, 0.8, coarse)) * site_moss * moss_light;
		color = mix(color, night_limb(green, 0.8, 6.0), grow);
		rough = mix(rough, 0.96, grow);
	}
	color *= COLOR.r;
	color *= mix(1.0, 0.5, wx_wetness);
	rough = mix(rough, 0.42, wx_wetness * 0.7);
	float white = max(snow_cover(world, wn.y), frost_at(world, wn.y - 0.05));
	color = mix(color, SNOW_TINT, white);
	rough = mix(rough, 0.7, white);
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.3 * (1.0 - 0.5 * wx_wetness) * (1.0 - 0.6 * grow);
	sun_specular = SPECULAR;
	NORMAL_MAP = vec3(mix(n.rg, vec2(0.5), clamp(max(COLOR.b * 0.6, grow * 0.55) + 1.0 - relief, 0.0, 1.0)), 1.0);
	NORMAL_MAP_DEPTH = 1.4;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.55, height)) * mix(0.55, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.45;
}

#include "res://landscape/shaders/surface_light.gdshaderinc"
