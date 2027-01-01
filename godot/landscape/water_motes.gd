extends MultiMeshInstance3D
## Les grains en suspension dans l'eau : ce qui dit qu'on avance, et à quelle vitesse. Tenus dans deux boîtes
## qui se replient autour de l'œil, dans le shader : rien n'est placé ici d'une image à l'autre.
## Page : `docs/systemes/sous-l-eau.md`.

## Côté de la grande boîte (m), la petite en fait la moitié : il divise le pas de recentrage du monde (1 536 m), les grains ne sautent donc pas.
const BOX := 8.0
## Grains dans la boîte, dans l'ordre de `under_water.gd`, `Water` : lac, vasque, mer. L'image en montre à
## peu près un sur dix.
const COUNT: Array[int] = [1500, 1050, 700]
## Leur couleur, pour une clarté d'eau de 1 : limon jaunâtre en eau douce, flocons blancs en mer.
const TINT: Array[Vector3] = [Vector3(1.15, 1.05, 0.72), Vector3(1.15, 1.05, 0.65), Vector3(0.95, 1.05, 1.05)]
## Part de cette couleur prise dans celle de l'eau : ils ne sont pas blancs.
const BATHED := 0.7
## Combien de fois plus clairs que l'eau : de jour, de nuit.
const GLOW := Vector2(8.1, 4.9)
## Part des grains gardée la nuit.
const NIGHT_SHARE := 0.72
## Part gardée par le réglage « bas ».
const LOW_SHARE := 0.5
## Au-delà (m/s), l'œil n'a pas nagé, il a été posé ailleurs : pas de traînée.
const LEAP := 25.0

const CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform;

uniform vec3 color = vec3(0.3);
uniform float level = 0.0; // hauteur de l'eau
uniform vec3 pace = vec3(0.0); // vitesse de l'œil (m/s)
const float BOX = 8.0;
const float NEAR = 0.35; // plus près de l'œil, rien : un grain y ferait une tache
const float SHUTTER = 0.005; // s : ce que dure la pose, donc la longueur d'une traînée
varying flat float shown;
varying flat vec3 tone;
varying flat float soft; // part du flou dans la largeur, de 0 à 1
varying flat vec2 lobes; // où le contour se creuse

vec3 dice(uint n) {
	uvec3 v = uvec3(n, n * 1664525u + 1013904223u, n * 22695477u + 1u);
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> uvec3(16u);
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return vec3(v & uvec3(65535u)) / 65535.0;
}

void vertex() {
	vec3 place = dice(uint(INSTANCE_ID));
	vec3 kind = dice(uint(INSTANCE_ID) + 7919u);
	vec3 drift = (kind - 0.5) * vec3(0.05, 0.02, 0.05) - vec3(0.0, 0.006, 0.0);
	vec3 sway = sin(TIME * (0.3 + kind * 0.5) + place.yzx * TAU) * 0.03;
	vec3 eye = CAMERA_POSITION_WORLD;
	// Un sur trois tient dans une boîte de moitié : assez de grains proches, sans en semer partout.
	float box = INSTANCE_ID % 3 == 0 ? 0.5 * BOX : BOX;
	vec3 off = mod(place * box + drift * TIME + sway - eye + 0.5 * box, box) - 0.5 * box;
	float far = length(off);
	shown = smoothstep(NEAR, NEAR + 0.25, far) * smoothstep(0.5 * box, 0.35 * box, far);
	shown *= smoothstep(level - 0.02, level - 0.10, eye.y + off.y);
	vec3 at = (VIEW_MATRIX * vec4(eye + off, 1.0)).xyz;
	// Rien de proche devant le corps, au milieu de l'image.
	float aside = length(at.xy / max(-at.z, 0.01) + vec2(0.0, 0.08));
	shown *= max(smoothstep(0.10, 0.30, aside), smoothstep(1.4, 2.6, far));
	// De 1,6 à 5 mm de rayon, moitié plus gros à moins de 1,5 m ; un sur trente est un flocon mou, plus gros et plus pâle.
	float flake = step(0.967, fract(place.x * 57.0));
	float size = mix(0.0016, 0.0052, kind.y * kind.y) * (1.0 + 1.6 * flake);
	size *= mix(1.45, 1.0, smoothstep(1.5, 3.0, far));
	// Jamais plus fin qu'un pixel calculé : il clignoterait. Il s'éteint d'autant.
	float pixel = max(-at.z, 0.01) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	// À moins de 2 m, l'œil ne fait plus le point : une tache molle, d'autant plus large qu'elle est proche.
	float blur = 0.010 * max(1.0 - 0.5 * far, 0.0);
	size *= 1.25; // ce que le contour rogne
	float wide = max(size + blur, 0.8 * pixel);
	soft = blur / wide;
	shown *= pow(min(size / (wide - blur), 1.0), 1.3) * (1.0 - 0.6 * flake);
	// Plus il couvre de pixels, plus il pâlit : la même lumière, étalée.
	shown *= pow(min(5.0 * pixel / wide, 1.0), 0.9);
	// L'œil qui passe les étire, comme sur une photo prise en nageant.
	vec3 trail = mat3(VIEW_MATRIX) * -pace * SHUTTER;
	vec3 ahead = normalize(at);
	trail -= ahead * dot(trail, ahead);
	trail *= 0.5 * min(1.0, 0.02 / max(length(trail), 1e-6));
	// Chacun a son allongement et son angle ; la traînée s'y ajoute.
	float turn = kind.x * TAU;
	vec3 right = normalize(cross(ahead, vec3(0.0, 1.0, 0.0)));
	vec3 own = (right * cos(turn) + cross(right, ahead) * sin(turn)) * wide * (0.1 + 0.9 * kind.z);
	vec3 stretch = trail + (dot(own, trail) < 0.0 ? -own : own);
	vec3 along = normalize(stretch);
	vec3 across = cross(along, ahead);
	float long_ = wide + length(stretch);
	shown *= sqrt(wide / long_);
	lobes = place.yz * TAU;
	if (shown < 0.01 || at.z > -0.05) {
		long_ = 0.0;
		wide = 0.0;
	}
	VERTEX = at + along * VERTEX.x * long_ + across * VERTEX.y * wide;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// Un sur six reste à l'ombre : une paille sombre.
	tone = color * (kind.z < 0.16 ? 0.15 : mix(0.55, 1.25, fract(place.z * 43.0)));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float round_ = atan(p.y, p.x + 1e-5);
	float edge = length(p) * (1.3 + 0.18 * sin(2.0 * round_ + lobes.x) + 0.12 * sin(3.0 * round_ + lobes.y));
	ALBEDO = tone;
	ALPHA = 0.9 * shown * pow(max(1.0 - edge * edge, 0.0), 0.6 + 1.4 * soft);
}
"""

## Pendant le passage de la surface, c'est `dive_veil.gd` qui voile, d'après la profondeur de chaque pixel : un grain
## qui n'écrit pas la sienne prenait le voile du fond, et disparaissait. Il l'écrit donc, et son bord mou devient un
## semis de points pleins, que la reconstruction de l'image lisse.
const SOFT_EDGE := "ALPHA = 0.9 * shown * pow(max(1.0 - edge * edge, 0.0), 0.6 + 1.4 * soft);"
const SOWN_EDGE := """float kept = 0.9 * shown * pow(max(1.0 - edge * edge, 0.0), 0.6 + 1.4 * soft);
	if (kept < 0.02 + 0.9 * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	ALPHA = 1.0;"""

var _matter := ShaderMaterial.new()
var _plain := Shader.new()
## La variante qui écrit sa profondeur ; `under_water.gd` la prépare au chargement.
var sown := Shader.new()
var _eye := Vector3.ZERO


func _init() -> void:
	_plain.code = CODE
	sown.code = CODE.replace("depth_draw_never", "depth_draw_always").replace(SOFT_EDGE, SOWN_EDGE)
	_matter.shader = _plain
	# Après la nappe vue d'en dessous, qui sinon les recouvrirait.
	_matter.render_priority = 1
	material_override = _matter
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.instance_count = COUNT.max()
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Le shader les pose autour de l'œil : où que soit ce nœud, on les voit.
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	visible = false


## Vrai : l'œil passe la surface, et le voile vient de `dive_veil.gd`.
func sow(split: bool) -> void:
	var wanted := sown if split else _plain
	if _matter.shader != wanted:
		_matter.shader = wanted


## Une image sous l'eau. `water` : la couleur de l'eau, lumière comprise (linéaire) ; `low` : réglage « bas ».
func fill(eye: Vector3, level: float, kind: int, water: Vector3, night: float, low: bool, delta: float) -> void:
	var pace := (eye - _eye) / maxf(delta, 0.001)
	if not visible or pace.length() > LEAP:
		pace = Vector3.ZERO
	_eye = eye
	visible = true
	var count := int(COUNT[kind] * (LOW_SHARE if low else 1.0) * lerpf(1.0, NIGHT_SHARE, night))
	if multimesh.visible_instance_count != count:
		multimesh.visible_instance_count = count
	var bright := water.dot(Vector3(0.2126, 0.7152, 0.0722))
	var hue := (Vector3.ONE * bright).lerp(water, BATHED)
	_matter.set_shader_parameter("color", TINT[kind] * hue * lerpf(GLOW.x, GLOW.y, night))
	_matter.set_shader_parameter("level", level)
	_matter.set_shader_parameter("pace", pace)
