shader_type spatial;
render_mode cull_disabled, alpha_to_coverage_and_one;
// Le pelage d'une carcasse entamée (spec 054), posé à la première prise seulement : aucune touffe dans une plaie.
#define SKIN_BITTEN
#include "down_body.gdshaderinc"
