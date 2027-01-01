shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau d'une carcasse entamée (spec 054) : celle du jeu, plus les bouchées. Pas de `discard`. Posée à la première
// bouchée seulement ; une bête vivante garde `skin.gdshader`.
#define SKIN_BITTEN
#include "skin_body.gdshaderinc"

group_uniforms wound;
// Un peu plus bleues que la viande mesurée (149, 75, 62) : le soleil du jeu est chaud, et sa courbe d'image pousse un rouge
// clair vers le saumon. `flap.gdshader` et le fragment de `wound_spill.gd` en gardent une copie.
uniform vec3 meat_red : source_color = vec3(0.308, 0.122, 0.131);
uniform vec3 meat_dark : source_color = vec3(0.202, 0.066, 0.080);
uniform vec3 fascia : source_color = vec3(0.42, 0.345, 0.345);
uniform vec3 suet : source_color = vec3(0.46, 0.380, 0.335);
uniform vec3 dermis : source_color = vec3(0.42, 0.300, 0.280);
// Un creux arrivé à l'os (couche 2) : plus rien à manger, donc plus de rouge, sauf au bord.
uniform vec3 dry_film : source_color = vec3(0.30, 0.195, 0.190);
uniform vec3 dry_dark : source_color = vec3(0.155, 0.092, 0.088);
uniform vec3 blood_dry : source_color = vec3(0.185, 0.045, 0.055);
uniform vec3 rib_bone : source_color = vec3(0.51, 0.410, 0.355); // terne : l'os se trouve, il ne saute pas aux yeux

void fragment() {
#include "skin_pixel.gdshaderinc"
#include "bite_pixel.gdshaderinc"
#include "open_pixel.gdshaderinc"
}
