shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau pendant sa construction (`creature/build/body_build.gd`) : elle gagne le corps, puis le motif.
#define SKIN_BUILD
#include "skin_body.gdshaderinc"

void fragment() {
#include "skin_pixel.gdshaderinc"
}
