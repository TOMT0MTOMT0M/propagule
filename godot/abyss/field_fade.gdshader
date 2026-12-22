// Oubli du champ d'agitation : cible jamais effacée, on la tire vers zéro à chaque image.
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float forget = 0.015;

void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, forget);
}
