// L'objectif : bords moins nets, aberration légère, halo, vignettage, grain du capteur.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D image : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform float defocus = 0.0; // 0 au repos, monte pendant un changement d'objectif
// Interrupteurs : pour mesurer le coût de chaque effet, et comme réglage de qualité.
uniform float burst = 1.0; // passage de palier : 0 au déclenchement, 1 une fois fini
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
	float field = field_on ? smoothstep(0.22, 1.05, r2) * 2.2 : 0.0;
	float radius = (field + defocus * 13.0) * unit;
	vec2 split = at * r2 * (3.2 + defocus * 5.0) * unit * px;
	vec2 uv = SCREEN_UV;
	float flash = 0.0;
	if (burst < 1.0) {
		// Une onde de pression part de la cellule et plie l'image sur son passage.
		float r = sqrt(r2);
		float front = (r - (0.10 + 1.25 * (1.0 - pow(1.0 - burst, 2.2)))) / 0.055;
		float fade = (1.0 - burst) * smoothstep(0.0, 0.06, burst);
		float shell = exp(-front * front) * fade;
		uv -= at / max(r, 0.01) * vec2(px.x / px.y, 1.0) * shell * 0.022;
		flash = shell * 0.16 + exp(-r2 * 7.0) * 0.20 * fade * fade * fade;
	}
	vec3 color = soft_read(uv, radius, px);
	if (split_on) {
		color.r = soft_read(uv + split, radius, px).r;
		color.b = soft_read(uv - split, radius, px).b;
	}
	if (glow_on) {
		vec3 glow = soft_read(uv, 26.0 * unit, px);
		color += max(glow - vec3(0.60), vec3(0.0)) * 0.30;
		color = mix(color, glow, 0.05);
	}
	// Contraste doux, puis chute de lumière vers les bords.
	color = mix(color, color * color * (3.0 - 2.0 * color), 0.35);
	// Harmonie : couleurs un peu plus franches, ombres tirées vers le bleu-vert.
	float grey = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color = mix(vec3(grey), color, 1.18);
	color *= mix(vec3(0.93, 1.0, 1.05), vec3(1.02, 1.0, 0.98), smoothstep(0.1, 0.7, grey));
	color += vec3(1.0, 0.86, 0.58) * flash;
	color *= 1.0 - 0.42 * smoothstep(0.18, 1.15, r2);
	if (grain_on) {
		float grain = hash21(FRAGCOORD.xy + fract(clock * 7.13) * 91.0) - 0.5;
		color += grain * 0.020;
	}
	COLOR = vec4(color, 1.0);
}
