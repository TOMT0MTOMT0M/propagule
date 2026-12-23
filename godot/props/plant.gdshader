shader_type spatial;
// Living berry shrub (plant_berry.gd): veined leaves with a paler underside and backlight, kinked wood,
// bloom-covered berries. It sways, so it belongs to the animated objects. Leaves are cards cut to their
// outline by alpha scissor.
render_mode cull_disabled, world_vertex_coords;

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/wind.gdshaderinc"
#include "res://landscape/shaders/cloud_light.gdshaderinc"

uniform float sway = 0.25;
uniform float variation = 0.15;

varying vec3 local; // metres from the foot of the plant: patterns that do not swim
varying flat float part;
varying flat float tone;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	local = VERTEX - o;
	part = UV2.x;
	tone = 1.0 + variation * (fract(seed * 7.31) - 0.5) * 2.0;
	float h = max(local.y, 0.0);
	vec2 push = wind_at(o.xz, seed, TIME) * h * h * sway;
	// Each leaf and berry shivers a little on its own stalk.
	float beat = sin(TIME * (4.0 + 3.0 * COLOR.a) + COLOR.a * 40.0 + seed * 9.0);
	VERTEX.xz += push + wind_dir() * beat * wind_force() * step(0.5, part) * 0.0016;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 color = COLOR.rgb * tone;
	float rough = 0.85;
	float spec = 0.25;
	vec3 through = vec3(0.0);
	float ao = mix(0.55, 1.0, smoothstep(0.0, 0.22, local.y));
	float grain = tone_noise(local.xz * 700.0 + local.y * 530.0);
	if (part > 1.5) {
		// Bloom: a pale blue waxy veil over most of the fruit, rubbed off in patches down to the dark
		// glossy skin. The hue of the place stays readable under it.
		// Noise on the three planes: round patches, not streaks.
		vec3 q = local * 190.0 + COLOR.a * 31.0;
		float patches = (tone_noise(q.xy) + tone_noise(q.zy + 17.0) + tone_noise(q.xz + 41.0)) / 3.0;
		float rubbed = smoothstep(0.49, 0.66, patches + (grain - 0.5) * 0.10);
		vec3 bloom = COLOR.rgb * 1.35 + vec3(0.100, 0.150, 0.230) * clamp(1.0 - 2.2 * COLOR.r, 0.3, 1.0);
		color = mix(bloom * (0.82 + 0.36 * grain), COLOR.rgb * 0.55, rubbed) * tone;
		rough = mix(0.66, 0.14, rubbed);
		spec = mix(0.30, 0.60, rubbed);
		// Sunken crown: dry, brown-black.
		float crown = smoothstep(0.76, 0.84, UV.y);
		color = mix(color, vec3(0.012, 0.007, 0.006), crown);
		rough = mix(rough, 0.9, crown);
		through = COLOR.rgb * 0.6;
		ao = 0.95;
	} else if (part > 0.5) {
		float u = abs(UV.x);
		float t = UV.y;
		// Obovate outline: narrow at the stalk, widest past the middle, rounded end.
		float end = max(t - 0.62, 0.0) / 0.38;
		float wide = t < 0.62 ? mix(0.10, 1.0, pow(sin(t / 0.62 * 1.5708), 1.2)) : sqrt(max(1.0 - end * end, 0.0));
		ALPHA = step(u, wide);
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		u /= max(wide, 0.05);
		float mid = 1.0 - smoothstep(0.02, 0.09 + fwidth(UV.x), u);
		float ribs = fract((t - u * 0.28) * 4.5);
		float rib = (1.0 - smoothstep(0.04, 0.14 + fwidth(t) * 4.5, min(ribs, 1.0 - ribs))) * smoothstep(0.95, 0.35, u);
		float mottle = tone_noise(local.xz * 190.0 + local.y * 260.0 + COLOR.a * 17.0);
		color *= 0.86 + 0.28 * mottle + 0.08 * (grain - 0.5);
		color = mix(color, color * 1.6 + vec3(0.024, 0.026, 0.002), max(mid, rib * 0.65) * 0.55);
		// Reddened margin on a good part of the leaves, a few brown specks.
		float margin = smoothstep(0.82, 1.08, u + (mottle - 0.5) * 0.3);
		color = mix(color, vec3(0.11, 0.050, 0.020), margin * smoothstep(0.75, 0.95, fract(COLOR.a * 5.7)));
		color = mix(color, vec3(0.055, 0.032, 0.012), smoothstep(0.80, 0.88, tone_noise(local.xz * 420.0 - local.y * 380.0)) * 0.35);
		rough = 0.74;
		spec = 0.18;
		through = color * vec3(3.0, 2.8, 0.6);
		if (!FRONT_FACING) {
			// Underside: paler, greyer, matt, the midrib standing out.
			color = mix(color, vec3(dot(color, vec3(0.3, 0.55, 0.15))), 0.35) * 1.55 + vec3(0.008, 0.012, 0.010);
			color = mix(color, color * 1.35, mid);
			rough = 0.85;
			spec = 0.15;
		}
	} else {
		color *= 0.65 + 0.7 * grain;
	}
	color *= 1.0 - 0.25 * wx_wetness;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float white = max(frost_at(sun_at, up * 0.3 + 0.62), snow_cover(sun_at, up));
	ALBEDO = mix(color, SNOW_TINT, white);
	ROUGHNESS = mix(mix(rough, 0.22, wx_wetness * 0.7), 0.7, white);
	SPECULAR = spec;
	BACKLIGHT = through * (1.0 - white);
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
}

#include "res://landscape/shaders/leaf_light.gdshaderinc"
