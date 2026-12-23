shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Petites choses immobiles : aucun `TIME` au sommet, aucun `discard` (voir prop_body.gdshaderinc).
#include "prop_body.gdshaderinc"
