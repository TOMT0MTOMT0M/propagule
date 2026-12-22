shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Poil de duvet : un ruban effilé, courbé, jamais plus fin qu'un demi-pixel à l'écran.

uniform vec3 root_color : source_color = vec3(0.10, 0.07, 0.05);
uniform vec3 tip_color : source_color = vec3(0.55, 0.42, 0.28);
uniform float width = 0.002; // unités de scène
varying float up;
varying float cover;

void vertex() {
	up = UV.y;
	float bend = up * up;
	vec3 local = vec3(0.0, up, bend * 0.55);
	vec3 world = (MODEL_MATRIX * vec4(local, 1.0)).xyz;
	vec3 axis = normalize(mat3(MODEL_MATRIX) * vec3(0.0, 1.0, bend * 1.1));
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
	vec3 side = normalize(cross(axis, eye));
	float dist = length(CAMERA_POSITION_WORLD - world);
	float pixel = dist * 2.0 / (PROJECTION_MATRIX[1][1] * -VIEWPORT_SIZE.y);
	pixel = abs(pixel);
	float w = width * (1.0 - up * 0.85);
	float shown = max(w, pixel * 0.55);
	cover = clamp(w / shown, 0.0, 1.0);
	world += side * (UV.x - 0.5) * shown;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(eye + axis * 0.2));
	COLOR.rgb = vec3(INSTANCE_CUSTOM.r);
}

void fragment() {
	ALBEDO = mix(root_color, tip_color, smoothstep(0.1, 0.9, up)) * (0.6 + 0.8 * COLOR.r);
	ROUGHNESS = 0.75;
	SPECULAR = 0.15;
	BACKLIGHT = tip_color * 0.35;
	ALPHA = cover * smoothstep(1.02, 0.75, up);
	ALPHA_HASH_SCALE = 1.0;
}
