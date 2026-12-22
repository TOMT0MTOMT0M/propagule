// Empreinte d'une nageuse dans le champ d'agitation : tire la valeur vers 1, sans la dépasser.
shader_type canvas_item;
render_mode unshaded, blend_mix;

varying vec2 v_p;
varying flat float v_strength;

void vertex() {
	v_p = VERTEX;
	v_strength = INSTANCE_CUSTOM.x;
}

void fragment() {
	float d = length(v_p);
	COLOR = vec4(1.0, 1.0, 1.0, v_strength * exp(-d * d * 3.5) * (1.0 - smoothstep(0.8, 1.0, d)));
}
