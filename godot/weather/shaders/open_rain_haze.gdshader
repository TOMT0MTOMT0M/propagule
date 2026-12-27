shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// La pluie au loin, en une passe plein écran : trop fines pour se voir, les gouttes voilent ce qui est
// derrière. Trois rideaux, à 26, 55 et 110 m, plus ou moins serrés d'un endroit à l'autre. Un rideau ne voile que
// ce qui est derrière lui : aucun bord où il toucherait le sol. Ils tiennent au monde et le vent les emporte.
//
// Deux dessins au lieu d'un fondu : d'abord ce que le voile retire (`blend_mul`, `KEEPS`, posé par `open_rain.gd`),
// puis la lumière qu'il ajoute. Un fondu écrit son opacité dans l'alpha de l'image, et FSR2 la lit comme « ce pixel
// bouge, oublie son passé » : sur tout l'écran, la trame des arbres lointains et le grain ne se lissaient plus.
#include "res://weather/shaders/common.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 haze_light = vec3(0.0);
uniform vec3 glare = vec3(0.0);
uniform vec3 toward_sun = vec3(0.0, 1.0, 0.0);
// Chemin du vent (m), et de combien la pluie penche par mètre de chute.
uniform vec2 drift = vec2(0.0);
uniform vec2 lean = vec2(0.0);
// Part de ciel ouvert au-dessus de l'œil : dans un bois, le premier rideau s'efface.
uniform float open_air = 1.0;
// L'alpha écrit est son carré : assez petit pour que rien ne s'en voie.
const float FAINT = 1.0 / 64.0;

float sheet_at(vec2 eye, vec3 way, float reach, float size) {
	vec2 lands = eye + way.xz * reach + lean * way.y * reach - drift;
	return mix(0.35, 1.65, smoothstep(0.34, 0.68, wx_fbm(lands / size)));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float raw = textureLod(depth_map, SCREEN_UV, 0.0).r;
	vec4 far_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	vec3 point = far_view.xyz / far_view.w;
	float behind = length(point);
	vec3 way = (INV_VIEW_MATRIX * vec4(point / behind, 0.0)).xyz;
	vec2 eye = CAMERA_POSITION_WORLD.xz;
	float thick = 0.03 * open_air * sheet_at(eye, way, 26.0, 13.0) * smoothstep(18.0, 40.0, behind);
	thick += 0.05 * sheet_at(eye, way, 55.0, 24.0) * smoothstep(38.0, 85.0, behind);
	thick += 0.07 * sheet_at(eye, way, 110.0, 45.0) * smoothstep(75.0, 170.0, behind);
	// Vers le haut, le nuage est tout près : plus rien ne se détache.
	thick *= 1.0 - smoothstep(0.25, 0.8, way.y);
	float kept = exp(-wx_rain * thick);
#ifdef KEEPS
	ALBEDO = vec3(kept);
#else
	ALBEDO = (haze_light + glare * pow(max(dot(way, toward_sun), 0.0), 6.0)) * (1.0 - kept) / FAINT;
	ALPHA = FAINT;
#endif
}
