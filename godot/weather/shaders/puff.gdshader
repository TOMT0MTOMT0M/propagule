shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Volutes de poussière et de fumée : billboards rongés par le bruit, éclairés comme des boules.
// kind 0 : colonne qui dure ; 1 : mur de poussière de l'onde de choc ; 2 : panache de l'impact.
#include "common.gdshaderinc"

uniform int kind = 0;
uniform float age = 0.0;
uniform vec3 origin = vec3(0.0);
uniform float count = 100.0;
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.4);
uniform float light = 1.0;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;

varying flat float seed_a;
varying float alpha;
varying float hot;
varying vec3 tone;

void vertex() {
	float id = float(INSTANCE_ID);
	vec4 h = vec4(wx_hash(vec2(id, 41.0)), wx_hash(vec2(id, 42.0)), wx_hash(vec2(id, 43.0)), wx_hash(vec2(id, 44.0)));
	seed_a = h.w * 50.0;
	vec3 p = origin;
	float size = 1.0;
	hot = 0.0;
	if (kind == 0) {
		float life = 7.0;
		float t = age / life - id / count;
		float phase = fract(t);
		vec2 drift = wx_wind.xz * phase * phase * 1.6;
		float wobble = sin(phase * 9.0 + h.x * 6.0) * 0.35 * phase;
		p += vec3((h.x - 0.5) * (0.7 + phase * 1.8) + drift.x + wobble, phase * (6.0 + 2.5 * h.y), (h.z - 0.5) * (0.7 + phase * 1.8) + drift.y);
		size = 0.45 + phase * 2.1;
		alpha = step(0.0, t) * smoothstep(0.0, 0.06, phase) * pow(1.0 - phase, 1.2) * 0.7;
		tone = mix(vec3(0.07, 0.055, 0.045), vec3(0.24, 0.23, 0.22), phase);
	} else if (kind == 1) {
		float around = (id + h.x) / count * TAU;
		float radius = 1.5 + 13.0 * (1.0 - exp(-age * 1.5)) * (0.75 + 0.35 * h.y) + age * 0.5;
		p += vec3(cos(around), 0.0, sin(around)) * radius;
		float ground = textureLod(wx_height_map, wx_uv(p.xz), 0.0).r;
		size = (0.6 + 1.1 * h.z) * (0.5 + age * 0.9);
		p.y = (ground > -1000.0 ? ground : origin.y) + size * 0.22 + h.w * age * 0.35;
		alpha = smoothstep(0.0, 0.12, age) * smoothstep(5.0, 0.7, age) * 0.6 * step(age, 5.0);
		tone = vec3(0.3, 0.24, 0.18);
	} else {
		float around = h.x * TAU;
		float lift = 0.25 + 0.75 * h.y;
		vec3 way = normalize(vec3(cos(around) * (1.0 - lift * 0.7), lift, sin(around) * (1.0 - lift * 0.7)));
		float reach = (2.0 + 6.0 * h.z * h.z) * (1.0 - exp(-age * 2.6));
		p += way * reach + vec3(wx_wind.x, 0.4, wx_wind.z) * age * 0.3;
		size = 0.35 + 1.3 * h.w * (1.0 - exp(-age * 2.0)) + age * 0.2;
		alpha = smoothstep(0.0, 0.05, age) * smoothstep(7.0, 1.2, age) * 0.85 * step(age, 7.0);
		tone = vec3(0.11, 0.085, 0.065);
		hot = smoothstep(1.1, 0.1, age) * smoothstep(5.0, 1.0, reach) * h.w;
	}
	vec3 world = p + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size * 1.6;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float n = wx_fbm(p * 2.2 + seed_a + vec2(0.0, -age * 0.25));
	float fine = wx_fbm(p * 5.5 - seed_a);
	float r = length(p) + (n - 0.5) * 0.9 + (fine - 0.5) * 0.35;
	float body = smoothstep(0.95, 0.5, r);
	// Volume : la face vers la lumière est claire, le dessous reste sombre.
	vec3 ball = normalize(vec3(p + (vec2(n, fine) - 0.5) * 1.4, sqrt(max(1.0 - dot(p, p), 0.05))));
	vec3 sun = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	float lit = 0.35 + 0.95 * clamp(dot(ball, sun) * 0.6 + 0.4, 0.0, 1.0) + 0.25 * ball.y;
	float raw = textureLod(depth_map, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / 0.5, 0.0, 1.0);
	ALBEDO = tone * lit * light + vec3(3.0, 1.0, 0.2) * hot * smoothstep(0.45, 0.75, n) + vec3(0.4, 0.45, 0.6) * wx_flash * 0.2;
	ALPHA = body * alpha * soft * (0.75 + 0.5 * fine);
}
