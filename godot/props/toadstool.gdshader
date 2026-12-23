shader_type spatial;
// Toadstools (toadstools.gd): matt to satin skin with a darker centre, radial striae at the rim, stains and
// stuck soil; lamellae underneath, fibres on the stem. They never move: no TIME in the vertex stage.
// UV.x = 4 × part + turn, UV.y = distance from the centre or height on the stem.
render_mode cull_disabled, world_vertex_coords;

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/cloud_light.gdshaderinc"

uniform float variation = 0.15;

varying vec3 local;
varying flat float tone;
varying vec3 face;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	local = VERTEX - o;
	face = NORMAL;
	tone = 1.0 + variation * (fract(seed * 7.31) - 0.5) * 2.0;
}

// Noise laid on the three planes: no streaks down the flanks. `f` is in cells per metre.
float speck(float f, float seed) {
	vec3 w = pow(abs(face), vec3(6.0));
	w /= w.x + w.y + w.z;
	return tone_noise(local.zy * f + seed) * w.x + tone_noise(local.xz * f + seed) * w.y + tone_noise(local.xy * f + seed) * w.z;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float part = floor(UV.x / 4.0 + 0.01);
	float turn = UV.x - part * 4.0;
	float r = UV.y;
	vec3 color = COLOR.rgb;
	float rough = 0.85;
	float spec = 0.2;
	float ao = 1.0;
	float grain = speck(900.0, 0.0);
	float cloudy = speck(130.0, 0.0) * 0.6 + speck(370.0, 3.0) * 0.4;
	float soil = smoothstep(0.73, 0.84, speck(190.0, 7.0) * 0.65 + speck(640.0, 0.0) * 0.35);
	if (part < 0.5) {
		// Darker centre, paler towards the rim, streaked fibres under the skin.
		color *= mix(0.36, 1.05, smoothstep(0.05, 0.75, r + (cloudy - 0.5) * 0.35));
		float streak = tone_noise(vec2(turn * 140.0, r * 5.0));
		color *= 0.80 + 0.14 * streak * smoothstep(0.1, 0.5, r) + 0.40 * (cloudy - 0.5);
		float striae = smoothstep(0.35, 0.65, abs(fract(turn * 62.0 + streak * 0.5) - 0.5) * 2.0);
		color *= 1.0 - 0.24 * striae * smoothstep(0.76, 0.95, r);
		color = mix(color, color * 1.35 + vec3(0.02, 0.014, 0.008), smoothstep(0.68, 0.86, speck(260.0, 31.0)) * 0.45);
		color = mix(color, color * 0.7, smoothstep(0.80, 0.90, speck(450.0, 13.0)));
		color = mix(color, vec3(0.055, 0.035, 0.018) * (0.6 + grain), soil * 0.9);
		rough = mix(0.46, 0.75, cloudy);
		rough = mix(rough, 0.95, soil);
		spec = 0.25;
	} else if (part < 1.5) {
		float blade = abs(fract(turn * 60.0) - 0.5) * 2.0;
		color *= 0.45 + 0.85 * smoothstep(0.2, 0.75, blade);
		ao = 0.6;
	} else if (part < 2.5) {
		float fibre = tone_noise(vec2(turn * 55.0, r * 6.0)) * 0.6 + tone_noise(vec2(turn * 120.0, r * 17.0)) * 0.4;
		color *= 0.75 + 0.5 * fibre;
		// Earth on the swollen foot.
		float dirt = smoothstep(0.34, 0.02, r + (cloudy - 0.5) * 0.3);
		color = mix(color, vec3(0.050, 0.032, 0.016) * (0.6 + grain), max(dirt, soil * 0.6));
		ao = mix(0.6, 1.0, smoothstep(0.0, 0.3, r)) * mix(1.0, 0.7, smoothstep(0.9, 1.0, r));
	} else {
		color *= 0.6 + 0.7 * grain;
		color = mix(color, color * vec3(0.55, 0.42, 0.28), smoothstep(0.45, 0.7, cloudy));
		rough = 0.95;
		spec = 0.1;
	}
	color *= tone * (0.9 + 0.2 * grain) * (1.0 - 0.25 * wx_wetness);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float white = max(frost_at(sun_at, up * 0.3 + 0.62), snow_cover(sun_at, up));
	ALBEDO = mix(color, SNOW_TINT, white);
	ROUGHNESS = mix(mix(rough, 0.2, wx_wetness * 0.7), 0.7, white);
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
}

#include "res://landscape/shaders/leaf_light.gdshaderinc"
