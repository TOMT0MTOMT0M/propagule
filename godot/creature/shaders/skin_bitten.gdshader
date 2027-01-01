shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau d'une carcasse entamée (spec 054) : celle du jeu, plus les bouchées. Pas de `discard`. Posée à la première
// bouchée seulement ; une bête vivante garde `skin.gdshader`.
#define SKIN_BITTEN
#include "skin_body.gdshaderinc"

group_uniforms wound;
uniform vec3 meat_red : source_color = vec3(0.47, 0.125, 0.105);
uniform vec3 meat_dark : source_color = vec3(0.235, 0.050, 0.055);
uniform vec3 fascia : source_color = vec3(0.70, 0.52, 0.47);
uniform vec3 suet : source_color = vec3(0.76, 0.63, 0.50);
uniform vec3 dermis : source_color = vec3(0.66, 0.47, 0.42);
uniform vec3 blood_dry : source_color = vec3(0.20, 0.035, 0.03);

void fragment() {
#include "skin_pixel.gdshaderinc"
#include "bite_pixel.gdshaderinc"
}
