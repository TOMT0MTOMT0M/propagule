shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau d'une carcasse entamée (spec 054) : celle du jeu, plus les bouchées. Pas de `discard`. Posée à la première
// bouchée seulement ; une bête vivante garde `skin.gdshader`.
#define SKIN_BITTEN
#include "skin_body.gdshaderinc"

group_uniforms wound;
uniform vec3 meat_red : source_color = vec3(0.38, 0.115, 0.090);
uniform vec3 meat_dark : source_color = vec3(0.265, 0.050, 0.042);
uniform vec3 fascia : source_color = vec3(0.56, 0.37, 0.32);
uniform vec3 suet : source_color = vec3(0.60, 0.455, 0.35);
uniform vec3 dermis : source_color = vec3(0.55, 0.36, 0.31);
uniform vec3 blood_dry : source_color = vec3(0.20, 0.035, 0.03);

void fragment() {
#include "skin_pixel.gdshaderinc"
#include "bite_pixel.gdshaderinc"
}
