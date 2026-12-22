// Versé dans la carte de lumière : lueur d'ensemble de l'eau remuée et colonies du fond.
shader_type canvas_item;
render_mode unshaded, blend_add;

#include "abyss_common.gdshaderinc"

uniform sampler2D field_tex : filter_linear, repeat_enable;
uniform vec2 camera_um;
uniform vec2 view_um;
uniform float clock;

void fragment() {
	vec2 world = camera_um + (UV - 0.5) * view_um;
	float level = agitation_at(field_tex, world, clock);
	float crowd = smoothstep(0.20, 0.54, noise(world * 0.035 + 4.0));
	vec3 color = LIGHT_FLASH * level * level * crowd * 0.20;
	color += LIGHT_BACTERIA * colony(world) * 0.075;
	COLOR = vec4(color, 1.0);
}
