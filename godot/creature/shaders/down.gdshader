shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Duvet d'une créature qui bouge : même brin que `hair.gdshader`, mais pondéré par le squelette.
// Le ruban arrive sans largeur ; NORMAL porte la direction du brin, déjà tournée par les os.

uniform vec3 root_color : source_color = vec3(0.10, 0.07, 0.05);
uniform vec3 tip_color : source_color = vec3(0.55, 0.42, 0.28);
uniform float width = 0.0016; // mètres
varying float up;
varying float cover;
varying float tone;

void vertex() {
	up = UV.y;
	tone = UV2.x;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 axis = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 eye = CAMERA_POSITION_WORLD - world;
	float pixel = abs(length(eye) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	eye = normalize(eye);
	vec3 side = normalize(cross(axis, eye) + vec3(1e-5));
	float w = width * (1.0 - up * 0.85);
	// Jamais plus fin qu'un demi-pixel : il pâlit au lieu de scintiller.
	float shown = max(w, pixel * 0.55);
	cover = clamp(w / shown, 0.0, 1.0);
	world += side * (UV.x - 0.5) * shown;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(eye + axis * 0.2));
}

void fragment() {
	ALBEDO = mix(root_color, tip_color, smoothstep(0.1, 0.9, up)) * (0.6 + 0.8 * tone);
	ROUGHNESS = 0.75;
	SPECULAR = 0.15;
	BACKLIGHT = tip_color * 0.35;
	ALPHA = cover * smoothstep(1.02, 0.75, up);
	ALPHA_HASH_SCALE = 1.0;
}
