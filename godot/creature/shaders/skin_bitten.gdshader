shader_type spatial;
render_mode sss_mode_skin, cull_back;
// La peau d'une carcasse entamée (spec 054) : celle du jeu, plus les bouchées. Pas de `discard`. Posée à la première
// bouchée seulement ; une bête vivante garde `skin.gdshader`.
#define SKIN_BITTEN
#include "skin_body.gdshaderinc"

group_uniforms wound;
// Un peu plus bleues que la viande mesurée (149, 75, 62) : le soleil du jeu est chaud, et sa courbe d'image pousse un rouge
// clair vers le saumon. `flap.gdshader` et le fragment de `wound_spill.gd` en gardent une copie.
uniform vec3 meat_red : source_color = vec3(0.332, 0.128, 0.147);
uniform vec3 meat_dark : source_color = vec3(0.215, 0.068, 0.094);
uniform vec3 fascia : source_color = vec3(0.50, 0.435, 0.445);
uniform vec3 suet : source_color = vec3(0.56, 0.48, 0.43);
uniform vec3 dermis : source_color = vec3(0.50, 0.375, 0.365);
// Un creux arrivé à l'os (couche 2) : plus rien à manger, donc plus de rouge, sauf au bord.
uniform vec3 dry_film : source_color = vec3(0.30, 0.195, 0.190);
uniform vec3 dry_dark : source_color = vec3(0.155, 0.092, 0.088);
uniform vec3 blood_dry : source_color = vec3(0.185, 0.045, 0.055);
uniform vec3 rib_bone : source_color = vec3(0.58, 0.49, 0.435);
// Le poil collé contre la plaie, et le poil souillé plus loin.
uniform vec3 hair_wet : source_color = vec3(0.240, 0.078, 0.088);
uniform vec3 hair_brown : source_color = vec3(0.210, 0.128, 0.112);

void fragment() {
#include "skin_pixel.gdshaderinc"
#include "bite_pixel.gdshaderinc"
#include "open_pixel.gdshaderinc"
}
