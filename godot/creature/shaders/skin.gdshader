shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau d'une créature, en jeu : ni `discard` ni réglage de construction (voir skin_body.gdshaderinc).
#include "skin_body.gdshaderinc"

void fragment() {
#include "skin_pixel.gdshaderinc"
}
