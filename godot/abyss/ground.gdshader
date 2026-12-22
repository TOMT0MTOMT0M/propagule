// Fond minéral et tapis pigmentés : noirs par eux-mêmes, éclairés seulement par le vivant.
// La pente de la lumière diffusée sert de direction d'éclairage : le relief se lit sans lampe.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "abyss_common.gdshaderinc"

uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D near_tex : filter_linear, repeat_disable;
uniform sampler2D wide_tex : filter_linear, repeat_disable;
uniform vec2 camera_um;
uniform vec2 view_um;
uniform float clock;

void fragment() {
	vec2 world = camera_um + (UV - 0.5) * view_um;
	vec4 g = textureLod(ground_tex, world / GROUND_SPAN, 0.4);
	float e = 0.22;
	vec2 slope = vec2(
		textureLod(ground_tex, (world + vec2(e, 0.0)) / GROUND_SPAN, 0.6).r - g.r,
		textureLod(ground_tex, (world + vec2(0.0, e)) / GROUND_SPAN, 0.6).r - g.r
	) / e;

	vec3 close = textureLod(near_tex, UV, 0.0).rgb;
	vec3 light = close * 0.9 + textureLod(wide_tex, UV, 0.0).rgb * 1.9;
	vec2 step_uv = vec2(2.0 / 240.0, 2.0 / 135.0);
	vec2 rise = vec2(
		dot(textureLod(near_tex, UV + vec2(step_uv.x, 0.0), 0.0).rgb
			- textureLod(near_tex, UV - vec2(step_uv.x, 0.0), 0.0).rgb, vec3(1.0)),
		dot(textureLod(near_tex, UV + vec2(0.0, step_uv.y), 0.0).rgb
			- textureLod(near_tex, UV - vec2(0.0, step_uv.y), 0.0).rgb, vec3(1.0))
	);
	vec2 toward = rise / (length(rise) + 0.02 * dot(light, vec3(1.0)) + 1e-5);
	float relief = clamp(0.62 - 2.6 * dot(slope, toward), 0.06, 2.4);
	relief *= 0.45 + 0.9 * g.r;

	// Minéral pâle, puis pigments : ce que chacun renvoie, et ce qu'il réémet (fluorescence).
	float bare = 1.0 - clamp(g.g + g.b + g.a, 0.0, 1.0);
	vec3 back = vec3(0.46, 0.40, 0.34) * bare;
	back += g.g * vec3(0.18, 0.055, 0.13) + g.b * vec3(0.06, 0.46, 0.07) + g.a * vec3(0.18, 0.02, 0.015);
	float excite = light.b * 0.75 + light.g * 0.45;
	vec3 fluo = g.g * vec3(0.135, 0.012, 0.085) + g.b * vec3(0.016, 0.12, 0.014) + g.a * vec3(0.20, 0.014, 0.006);
	vec3 color = (light * back * 0.60 + excite * fluo * 1.15) * relief;

	// Colonies lumineuses : grain fin de bactéries, chacune à peine au-dessus du noir.
	float glow = colony(world);
	if (glow > 0.0) {
		// Amas de tailles variées, serrés au centre, épars au bord.
		float clump = smoothstep(0.72 - 0.45 * glow, 0.95 - 0.30 * glow, noise(world * 1.1) * 0.6 + noise(world * 3.1) * 0.4);
		float grain = clump * (0.3 + 2.2 * noise(world * 6.5 + clock * 0.15));
		color += LIGHT_BACTERIA * glow * grain * 0.055;
	}
	COLOR = vec4(color, 1.0);
}
