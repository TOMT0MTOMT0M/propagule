shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau d'une carcasse entamée (spec 054) : celle du jeu, plus les bouchées. Pas de `discard`. Posée à la première
// bouchée seulement ; une bête vivante garde `skin.gdshader`.
#define SKIN_BITTEN
#include "skin_body.gdshaderinc"

group_uniforms wound;
uniform vec3 meat_red : source_color = vec3(0.415, 0.145, 0.115);
uniform vec3 meat_dark : source_color = vec3(0.265, 0.060, 0.049);
uniform vec3 fascia : source_color = vec3(0.58, 0.45, 0.41);
uniform vec3 suet : source_color = vec3(0.62, 0.51, 0.42);
uniform vec3 dermis : source_color = vec3(0.50, 0.35, 0.31);
// Un creux arrivé à l'os (couche 2) : plus rien à manger, donc plus de rouge, sauf au bord.
uniform vec3 dry_film : source_color = vec3(0.30, 0.222, 0.178);
uniform vec3 dry_dark : source_color = vec3(0.120, 0.074, 0.058);
uniform vec3 blood_dry : source_color = vec3(0.20, 0.035, 0.03);

void fragment() {
#include "skin_pixel.gdshaderinc"
#include "bite_pixel.gdshaderinc"
#include "open_pixel.gdshaderinc"
}
