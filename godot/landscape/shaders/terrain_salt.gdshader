// Le sol des lieux à croûte de sel (`crust` de `place.gd`).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define SALT_CRUST
#include "terrain_body.gdshaderinc"
