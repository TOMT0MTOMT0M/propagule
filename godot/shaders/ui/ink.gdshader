// Encre de l'interface : sombre sur fond clair, claire sur fond sombre.
// Lit le même point de la même copie d'écran que `glass.gdshader` : verre et texte
// basculent ensemble, une colonie à la fois.
shader_type canvas_item;
render_mode unshaded;

#define GLASS_LEVEL 2

#if GLASS_LEVEL > 0
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#endif
uniform vec2 probe = vec2(0.5); // centre de la colonie, en coordonnées d'écran
uniform float solidity = 0.0;
uniform float dark = 0.0;
// Choix gardé en mémoire par `ink_memory.gd` : 1 encre claire, 0 encre sombre, -1 pas de mémoire.
uniform float held = -1.0;

// Les mêmes que dans `glass.gdshader`. Bascule nette : entre les deux encres, un gris ne se lit sur
// aucun verre. Placée là où les fonds du jeu sont rares, entre le sol et le ciel.
const float TURN = 0.50;
const float HOLLOW = 0.06;

void fragment() {
	float night = dark;
#if GLASS_LEVEL > 0
	float luma = dot(textureLod(screen, probe, 7.0).rgb, vec3(0.2126, 0.7152, 0.0722));
	float turned = held < 0.0 ? step(luma, TURN) : held;
	night = max(night, turned * step(solidity, 0.5));
	float under = dot(textureLod(screen, probe, 5.0).rgb, vec3(0.2126, 0.7152, 0.0722));
	night = max(night, step(under, HOLLOW) * step(solidity, 0.9));
#endif
	// Seule l'encre bascule ; une couleur vive (la barre d'énergie) reste ce qu'elle est.
	night *= 1.0 - step(0.5, COLOR.r);
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.995, 0.98), night);
}
