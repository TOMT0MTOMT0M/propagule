shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Duvet d'une créature qui bouge. Le ruban arrive sans largeur ; NORMAL porte la direction du
// brin, déjà tournée par les os. UV2 = (teinte, longueur en mètres). CUSTOM0 = (os dominant,
// gonflement, dos-ventre, 0) : le brin suit la peau sous lui quand elle enfle ou tressaute.

uniform vec3 root_color : source_color = vec3(0.10, 0.07, 0.05);
uniform vec3 tip_color : source_color = vec3(0.55, 0.42, 0.28);
uniform float width = 0.0013; // mètres
uniform vec3 flow = vec3(0.0); // air autour du corps, m/s, monde : vent moins vitesse
uniform float soak = 0.0; // poil mouillé : collé et sombre
uniform float squash = 0.0;
uniform float jolt = 0.0; // ébranlement à l'impact, mètres
uniform float tone[80];
varying float up;
varying float damp_here;
varying float cover;
varying float shade;

void vertex() {
	up = UV.y;
	shade = UV2.x;
	float len = UV2.y;
	float dorsal = CUSTOM0.z;
	float wet = smoothstep(-0.02, 0.15, soak - dorsal * 0.85) * smoothstep(0.02, 0.12, soak);
	damp_here = wet;
	// Trempés, les brins se rejoignent par paquets (CUSTOM1 : écart au cœur de la mèche).
	len *= mix(1.0, 0.8, wet);
	VERTEX += NORMAL * (tone[int(CUSTOM0.x + 0.5)] * CUSTOM0.y + squash * (1.0 - 0.6 * dorsal));
	VERTEX += CUSTOM1.xyz * wet * min(up * 1.6, 1.0);
	VERTEX.y += jolt * 0.3 * (1.0 - dorsal);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 axis = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Couché par le vent et la vitesse, alourdi par le poids et l'eau ; le bout plus que le pied.
	vec3 push = flow * 0.09;
	push *= min(1.0, 1.1 / max(length(push), 0.001));
	float flutter = sin(TIME * (7.0 + 5.0 * shade) + shade * 40.0);
	push += vec3(0.6, 0.3, 0.6) * flutter * (0.02 + 0.10 * length(push));
	push.y -= 0.22 + 0.55 * wet;
	float tip = up * up;
	world += (push - axis * min(length(push), 1.0) * 0.55) * len * tip;
	vec3 eye = CAMERA_POSITION_WORLD - world;
	float pixel = abs(length(eye) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	eye = normalize(eye);
	vec3 side = normalize(cross(axis, eye) + vec3(1e-5));
	float w = width * (1.0 - up * 0.92) * (1.0 + wet * 0.8);
	// Jamais plus fin qu'un demi-pixel : il pâlit au lieu de scintiller.
	float shown = max(w, pixel * 0.5);
	cover = clamp(w / shown, 0.0, 1.0);
	world += side * (UV.x - 0.5) * shown;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(eye + axis * 0.2));
}

void fragment() {
	ALBEDO = mix(root_color, tip_color, smoothstep(0.1, 0.9, up)) * (0.7 + 0.6 * shade)
			* (1.0 - 0.45 * damp_here);
	ROUGHNESS = mix(0.72, 0.4, damp_here);
	SPECULAR = 0.15 + 0.1 * damp_here;
	BACKLIGHT = tip_color * 0.35 * (1.0 - 0.75 * damp_here);
	ALPHA = cover * smoothstep(1.02, 0.55, up);
	ALPHA_HASH_SCALE = 1.0;
}
