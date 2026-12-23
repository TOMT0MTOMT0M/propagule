shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Feuilles mortes : immobiles, trouées (voir prop_body.gdshaderinc).
#define PROP_LEAF
#include "prop_body.gdshaderinc"
