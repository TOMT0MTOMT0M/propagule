extends CanvasLayer
## Étalonnage selon l'heure et défauts de l'objectif, sur la 3D seule (la couche est sous l'interface).
## L'heure est lue sur le soleil et le ciel : la règle et `day_light.gd` n'ont rien à dire ici.

const Optics := preload("optics.gd")

## Forces pleines ; au-delà, l'effet se remarque.
## Bords : un demi-diaphragme de moins au coin. Grain : d'un point au suivant, sur les tons moyens.
const VIGNETTE := 0.15
const GRAIN := 0.05
## Rend le contraste que les bords assombris et le halo prennent à l'image.
const PUNCH := 1.03
## Sous l'eau, l'image est déjà sombre aux bords : moitié moins, et pas de contraste en plus.
const VIGNETTE_SUNK := 0.10
## Écart du rouge et du bleu au coin de l'image, en hauteurs d'image : 1 pixel chacun en 1080p, 2 en tout.
const FRINGE := 0.0009
## Clarté du plus fort des reflets d'objectif.
const FLARE := 0.16

var tint := true
var vignette := true
var grain := true
var fringe := true
var motion_blur := true
var flare := true
## L'œil est sous l'eau.
var sunk := false
## Lectures le long d'une traînée.
var taps := 9
## Milieu du corps du joueur (xyz) et sa taille (w) : il reste net.
var subject := Vector4.ZERO
## Couverture du ciel, de 0 à 1, dite par la météo.
var cloud := 0.0
## Vers le soleil du ciel, posé par la lumière du monde ouvert : la lampe y devient lune la nuit, et l'heure
## ne se lit plus sur elle. Nul ailleurs.
var sky_sun := Vector3.ZERO

var _sun: DirectionalLight3D
var _dome: ShaderMaterial
var _air: Environment
var _camera: Camera3D
var _optics: Optics
var _paint := ShaderMaterial.new()


func setup(
	sun: DirectionalLight3D,
	dome: ShaderMaterial,
	air: Environment,
	camera: Camera3D,
	optics: Optics
) -> void:
	_sun = sun
	_dome = dome
	_air = air
	_camera = camera
	_optics = optics
	_paint.set_shader_parameter("sun_seen", _optics.sun)
	_optics.viewport = camera.get_viewport().get_viewport_rid()
	_paint.set_shader_parameter("path", _optics.path)
	layer = -10
	_paint.shader = load("res://landscape/shaders/grade.gdshader")
	var sheet := ColorRect.new()
	sheet.material = _paint
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)


## À appeler après un changement de réglage.
func refresh() -> void:
	_optics.blur = motion_blur
	_optics.flare = flare
	_optics.refresh()
	_paint.set_shader_parameter("taps", taps if motion_blur else 0)


## Vers le soleil dont dépend l'étalonnage.
func sun_way() -> Vector3:
	return _sun.global_basis.z if sky_sun == Vector3.ZERO else sky_sun


func _process(delta: float) -> void:
	if _sun == null:
		return
	# Même cachée, la passe suit la carte des chemins : l'ancienne va être rendue à la carte graphique.
	if _optics.taken != _optics.version:
		_paint.set_shader_parameter("path", _optics.path)
		_optics.taken = _optics.version
	var toward := sun_way()
	var night_value: Variant = _dome.get_shader_parameter("night")
	var day := 1.0 - (float(night_value) if night_value != null else 0.0)
	var high := rad_to_deg(asin(clampf(toward.y, -1.0, 1.0)))
	var low := (1.0 - smoothstep(4.0, 16.0, high)) * day
	# Le soleil du matin est à l'est (x > 0), celui du soir à l'ouest (azimuts de `day_light.gd`).
	var morning := 1.0 if toward.x > 0.0 else 0.0
	var clear := 1.0 - cloud
	var gold := low * clear * (1.0 - morning)
	var fresh := low * clear * morning
	# Halo de brume du côté du soleil : plus large quand il est bas.
	_air.fog_sun_scatter = (0.02 + 0.11 * low) * clear * day
	# Un peu plus de pied le jour ; la nuit garde la courbe par défaut, qui se lit mieux.
	_air.tonemap_agx_contrast = lerpf(1.25, 1.31, day)
	# Une scène qui met le paysage de côté (autre caméra) garde son image.
	visible = (tint or vignette or grain or fringe or motion_blur or flare) and _camera.is_current()
	if not visible:
		return
	_optics.delta = delta
	_optics.near = _camera.near
	_optics.far = _camera.far
	_optics.subject = Vector4(subject.x, subject.y, subject.z, subject.w * 0.62)
	_aim_at_sun(clear * day)
	var shadows := Color.WHITE
	var lights := Color.WHITE
	var lift := 0.0
	var richness := 1.0
	if tint:
		shadows = shadows.lerp(Color(0.95, 0.98, 1.07), gold)
		lights = lights.lerp(Color(1.025, 0.985, 0.91), gold)
		shadows = shadows.lerp(Color(0.95, 1.00, 1.06), fresh)
		lights = lights.lerp(Color(1.01, 1.00, 0.98), fresh)
		shadows = shadows.lerp(Color(0.97, 0.99, 1.03), cloud * day)
		# Le jour, le sol se lit jusque dans l'ombre : le noir, lui, reste noir.
		lift = 0.45 * low + 0.15 * cloud * day + 0.18 * (1.0 - low) * clear * day
		richness = 1.0 + (0.14 * clear + 0.05 * gold) * day
	_paint.set_shader_parameter("shadow_tint", Vector3(shadows.r, shadows.g, shadows.b))
	_paint.set_shader_parameter("light_tint", Vector3(lights.r, lights.g, lights.b))
	_paint.set_shader_parameter("lift", lift)
	_paint.set_shader_parameter("richness", richness)
	_paint.set_shader_parameter("vignette", (VIGNETTE_SUNK if sunk else VIGNETTE) if vignette else 0.0)
	_paint.set_shader_parameter("punch", PUNCH if vignette and not sunk else 1.0)
	_paint.set_shader_parameter("fringe", FRINGE if fringe else 0.0)
	# La nuit, le grain se verrait : moitié.
	_paint.set_shader_parameter("grain", GRAIN * (0.5 + 0.5 * day) if grain else 0.0)


## Place du soleil dans l'image et force de ses reflets ; rien hors du champ, sous l'eau, la nuit.
func _aim_at_sun(power: float) -> void:
	# Le disque dessiné par le ciel, pas la lampe : la nuit, elle devient lune.
	var toward: Vector3 = _dome.get_shader_parameter("sun_dir")
	var ahead := toward.dot(-_camera.global_basis.z)
	var strength := FLARE * power * power if flare and not sunk and ahead > 0.05 and toward.y > -0.02 else 0.0
	if strength > 0.0:
		var size := _camera.get_viewport().get_visible_rect().size
		var at := _camera.unproject_position(_camera.global_position + toward * 1000.0) / size
		_optics.sun_at = at
		_paint.set_shader_parameter("sun_at", at)
	else:
		_optics.sun_at = Vector2(-1.0, -1.0)
	_paint.set_shader_parameter("flare", strength)
