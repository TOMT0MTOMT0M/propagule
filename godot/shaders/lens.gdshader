// L'objectif : bords moins nets, aberration légère, halo, vignettage, grain du capteur.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D image : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform float defocus = 0.0; // 0 au repos, monte pendant un changement d'objectif
// Interrupteurs : pour mesurer le coût de chaque effet, et comme réglage de qualité.
uniform bool field_on = true;
uniform bool split_on = true;
uniform bool glow_on = true;
uniform bool grain_on = true;

float hash21(vec2 p) {
	p = fract(p * vec2(443.897, 441.423));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

// Petit disque de prises : un flou d'objectif, sans les carrés d'une seule lecture de mipmap.
vec3 soft_read(vec2 uv, float radius, vec2 px) {
	if (radius < 0.35) {
		return textureLod(image, uv, 0.0).rgb;
	}
	vec3 sum = vec3(0.0);
	float lod = max(log2(radius * 0.7), 0.0);
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 2.39996;
		float r = sqrt((float(i) + 0.5) / 12.0) * radius;
		sum += textureLod(image, uv + vec2(cos(a), sin(a)) * r * px, lod).rgb;
	}
	return sum / 12.0;
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 at = (SCREEN_UV - 0.5) * vec2(px.y / px.x, 1.0);
	float r2 = dot(at, at);
	float unit = 1.0 / (px.y * 1080.0);
	float field = field_on ? smoothstep(0.22, 1.05, r2) * 5.0 : 0.0;
	float radius = (field + defocus * 13.0) * unit;
	vec2 split = at * r2 * (3.2 + defocus * 5.0) * unit * px;
	vec3 color = soft_read(SCREEN_UV, radius, px);
	if (split_on) {
		color.r = soft_read(SCREEN_UV + split, radius, px).r;
		color.b = soft_read(SCREEN_UV - split, radius, px).b;
	}
	if (glow_on) {
		vec3 glow = soft_read(SCREEN_UV, 26.0 * unit, px);
		color += max(glow - vec3(0.60), vec3(0.0)) * 0.30;
		color = mix(color, glow, 0.05);
	}
	// Contraste doux, puis chute de lumière vers les bords.
	color = mix(color, color * color * (3.0 - 2.0 * color), 0.35);
	color *= 1.0 - 0.42 * smoothstep(0.18, 1.15, r2);
	if (grain_on) {
		float grain = hash21(FRAGCOORD.xy + fract(clock * 7.13) * 91.0) - 0.5;
		color += grain * 0.028;
	}
	COLOR = vec4(color, 1.0);
}
