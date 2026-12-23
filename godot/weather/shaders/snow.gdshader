shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Flocons : une couche (boîte, taille, netteté) ; trois couches donnent la profondeur.
// Ils filent le temps d'une prise de vue : ronds par temps calme, traits dans la tempête.
#include "common.gdshaderinc"

uniform vec3 box = vec3(20.0, 12.0, 20.0);
uniform float size = 0.012;
uniform float soft = 0.4;
uniform float opacity = 0.9;
uniform float light = 1.0;

varying float fade;
varying float spin;
varying float stretch;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = vec3(wx_hash(vec2(id, 11.0)), wx_hash(vec2(id, 12.0)), wx_hash(vec2(id, 13.0)));
	float k = wx_hash(vec2(id, 14.0));
	vec3 vel = vec3(wx_wind.x * 0.8, -0.8 - k * 0.9, wx_wind.z * 0.8);
	vec3 p = seed * box + vel * TIME;
	float t = TIME * (0.6 + k);
	p += vec3(sin(t + seed.x * 40.0) + 0.5 * sin(t * 2.3 + seed.y * 20.0), 0.3 * sin(t * 1.7 + k * 9.0), cos(t * 0.8 + seed.z * 30.0)) * (0.22 + length(wx_wind) * 0.02);
	// Bouffées : des paquets de flocons plus serrés qui ondulent ensemble.
	p.y += sin(p.x * 0.7 + p.z * 0.5 - TIME * 1.4) * 0.35 * min(length(wx_wind) * 0.1, 1.5);
	vec3 center = CAMERA_POSITION_WORLD - INV_VIEW_MATRIX[2].xyz * box.x * 0.4;
	p = mod(p - center + box * 0.5, box) + center - box * 0.5;
	float d = length(CAMERA_POSITION_WORLD - p);
	float pixel = d * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float s = size * (0.5 + 1.1 * seed.y * seed.y);
	float shown = max(s * 1.25, pixel * 2.4);
	vec2 v = (VIEW_MATRIX * vec4(vel, 0.0)).xy;
	float trail = min(length(v) / 110.0, shown * 6.0);
	vec2 axis = length(v) > 0.05 ? normalize(v) : vec2(0.0, -1.0);
	vec2 flat_offset = axis * VERTEX.y * (shown + trail) + vec2(-axis.y, axis.x) * VERTEX.x * shown;
	vec3 world = p + INV_VIEW_MATRIX[0].xyz * flat_offset.x + INV_VIEW_MATRIX[1].xyz * flat_offset.y;
	stretch = (shown + trail) / shown;
	fade = smoothstep(1.0, 3.5, d) * smoothstep(box.x * 0.75, box.x * 0.3, d) * wx_open(p);
	fade *= clamp(s * 1.25 / shown, 0.7, 1.0) / sqrt(1.0 + (stretch - 1.0) * 0.45);
	fade *= step(textureLod(wx_height_map, wx_uv(p.xz), 0.0).r, p.y) * wx_dry(p);
	spin = seed.x * 6.28 + TIME * (k - 0.5) * 3.0;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x) + spin;
	// Flocon irrégulier : agrégat de cristaux, jamais un disque net. Filé, il redevient un trait doux.
	float ragged = 1.0 / clamp(stretch, 1.0, 4.0);
	float r = length(p) * (1.0 + (0.22 * sin(a * 3.0) + 0.15 * sin(a * 5.0 + spin)) * ragged);
	ALBEDO = vec3(1.04, 1.07, 1.13) * (light + wx_flash * 2.0);
	ALPHA = smoothstep(1.0, 1.0 - soft, r) * fade * opacity;
}
