extends Node
## Mémoire de l'encre : claire ou sombre, avec une marge, pour que le HUD ne clignote pas quand le
## fond bouge. Un shader n'a pas de mémoire : seul, il bascule à chaque passage de son seuil.
##
## Cinq fois par seconde, un carré de l'image finie, à côté du verre, est copié sur la carte
## graphique puis relu sans attendre. Sans carte (`--headless`, rendu « compatibilité »), rien n'est
## relu : `night` reste à -1 et le shader décide seul, au même seuil `MIDDLE`.

## 1 : encre claire ; 0 : encre sombre.
signal turned(night: float)

## Clarté du fond : dessous, l'encre devient claire ; au-dessus, sombre ; entre les deux, rien.
const LOW := 0.44
const HIGH := 0.56
## Le premier choix : `TURN` de `ink.gdshader` et de `glass.gdshader`.
const MIDDLE := 0.50
## Une bascule se confirme sur tant de lectures de suite : un éclat de vague ne compte pas.
const SURE := 2
const EVERY := 0.2
## Côté du carré relu, et pas des pixels comptés (px).
const SIDE := 64
const STRIDE := 4

var night := -1.0

var _spot := Vector2.INF
var _since := EVERY
var _doubts := 0
var _waiting := false
var _broken := false
## Le petit carré à nous, sur la carte graphique.
var _rd: RenderingDevice
var _patch := RID()


## Ce que devient `was` devant un fond de clarté `luma` ; -1 : pas encore choisi.
static func turn(was: float, luma: float) -> float:
	if was < 0.0:
		return 1.0 if luma <= MIDDLE else 0.0
	if luma <= LOW:
		return 1.0
	return 0.0 if luma >= HIGH else was


## `spot` : le milieu du carré à relire, en pixels de la fenêtre.
func aim(spot: Vector2) -> void:
	_spot = spot


## Une lecture du fond.
func see(luma: float) -> void:
	_waiting = false
	var next := turn(night, luma)
	if next == night:
		_doubts = 0
		return
	_doubts += 1
	if night >= 0.0 and _doubts < SURE:
		return
	_doubts = 0
	night = next
	turned.emit(night)


func _process(delta: float) -> void:
	_since += delta
	if _since < EVERY or _waiting or _broken or not _spot.is_finite():
		return
	_since = 0.0
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_broken = true
		return
	_waiting = true
	var screen := RenderingServer.viewport_get_texture(get_viewport().get_viewport_rid())
	RenderingServer.call_on_render_thread(_take.bind(screen, Vector2i(_spot)))


func _take(screen: RID, spot: Vector2i) -> void:
	var from := RenderingServer.texture_get_rd_texture(screen)
	if not from.is_valid():
		_give_up()
		return
	var format := _rd.texture_get_format(from)
	if format.format != RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM:
		_give_up()
		return
	if mini(format.width, format.height) < SIDE:
		_waiting = false
		return
	if not _patch.is_valid():
		var small := RDTextureFormat.new()
		small.format = format.format
		small.width = SIDE
		small.height = SIDE
		small.usage_bits = (
			RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		)
		_patch = _rd.texture_create(small, RDTextureView.new())
	var room := Vector2i(format.width, format.height) - Vector2i(SIDE, SIDE)
	var at := (spot - Vector2i(SIDE, SIDE) / 2).clamp(Vector2i.ZERO, room)
	var corner := Vector3(at.x, at.y, 0.0)
	var size := Vector3(SIDE, SIDE, 1.0)
	var failed := _rd.texture_copy(from, _patch, corner, Vector3.ZERO, size, 0, 0, 0, 0)
	if failed == OK:
		# La réponse arrive quelques images plus tard, peut-être après la fin de ce nœud.
		failed = _rd.texture_get_data_async(_patch, 0, _land.bind(weakref(self)))
	if failed != OK:
		_give_up()


## Le verre reste lisible sans mémoire : une panne ne se répète pas à chaque lecture.
func _give_up() -> void:
	_broken = true
	_waiting = false


static func _land(pixels: PackedByteArray, held: WeakRef) -> void:
	var memory: Object = held.get_ref()
	if memory != null:
		memory.see.call_deferred(brightness(pixels))


## Clarté moyenne de pixels RVBA, un sur `STRIDE` dans chaque sens, comme la lit le shader.
static func brightness(pixels: PackedByteArray) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, SIDE, STRIDE):
		for x in range(0, SIDE, STRIDE):
			var i := (y * SIDE + x) * 4
			if i + 2 >= pixels.size():
				continue
			total += 0.2126 * pixels[i] + 0.7152 * pixels[i + 1] + 0.0722 * pixels[i + 2]
			count += 1
	return total / maxf(count, 1.0) / 255.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _patch.is_valid():
		RenderingServer.call_on_render_thread(_rd.free_rid.bind(_patch))
