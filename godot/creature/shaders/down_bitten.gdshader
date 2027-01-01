shader_type spatial;
render_mode cull_disabled, alpha_to_coverage_and_one;
// Le pelage d'une carcasse entamée (spec 054), posé à la première prise seulement : aucune touffe dans une plaie,
// ni au ras de son bord (`BITE_DOWN`) : la peau y peint les mèches collées.
#define SKIN_BITTEN
#define BITE_DOWN
#include "down_body.gdshaderinc"
