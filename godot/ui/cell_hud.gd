extends Control
## HUD de la phase cellule. Lit un état, ne calcule aucune règle.
## Il s'efface après quelques secondes sans changement, sauf si l'énergie est basse.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const TierLens := preload("res://ui/tier_lens.gd")
const VesicleGauge := preload("res://ui/vesicle_gauge.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const VesicleSlot := preload("res://ui/vesicle_slot.gd")
const LENS := 136.0
const GAP := 12.0
const NECK := 2.0
const TUBE := 48.0
const IDLE_SECONDS := 4.0
const BUD_SECONDS := 2.6
const LOW_ENERGY := 0.2
## Un changement plus petit ne réveille pas le HUD : l'énergie s'use en continu.
const NOTICEABLE := 0.04

var _body := GlassBody.new()
var _lens := TierLens.new(LENS)
var _energy := VesicleGauge.new("Énergie")
var _bud := VesicleLabel.new("Palier VIII", 22, 48.0)
var _slots: Array[VesicleSlot] = []
var _seen := {}
var _idle := 0.0
var _tween: Tween
var _bud_tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(LENS + NECK + 3.0 * VesicleSlot.SIDE + 2.0 * GAP, LENS)
	add_child(_body)
	_body.tune({"merge": 28.0, "bevel": 28.0, "bend": 60.0, "blur": 1.0})
	_bud.hide()
	add_child(_bud)
	_body.follow(_bud)
	add_child(_lens)
	_body.follow(_lens)
	var left := LENS + NECK
	for kind: StringName in [&"beater", &"retort", &"garner"]:
		var slot := VesicleSlot.new(kind)
		slot.position = Vector2(left + _slots.size() * (VesicleSlot.SIDE + GAP), 0.0)
		add_child(slot)
		slot.join(_body)
		_slots.append(slot)
	add_child(_energy)
	_energy.position = Vector2(left, LENS - TUBE)
	_energy.size = Vector2(size.x - left, TUBE)
	_body.follow(_energy)
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(ink)
	Membrane.ink(self, ink)


## Clés : `tier` (int), `growth` et `energy` (0 à 1), `charges` (trois valeurs
## de 0 à 1, ou -1 : sans objet).
func show_state(state: Dictionary) -> void:
	var charges: Array = state["charges"]
	_lens.show_state(state["tier"], state["growth"])
	for i in _slots.size():
		_slots[i].set_charge(charges[i])
	if _seen.is_empty() or _changed(state):
		if not _seen.is_empty() and state["tier"] > _seen["tier"]:
			_sprout(state["tier"])
		_energy.set_value(state["energy"])
		_seen = state.duplicate(true)
		wake()


func wake() -> void:
	_idle = 0.0
	if not visible or modulate.a < 1.0:
		_fade(1.0, 0.2)


func _process(delta: float) -> void:
	if _seen.is_empty() or _seen["energy"] < LOW_ENERGY:
		return
	var before := _idle
	_idle += delta
	if before < IDLE_SECONDS and _idle >= IDLE_SECONDS:
		_fade(0.0, 0.25)


func _changed(state: Dictionary) -> bool:
	return (
		state["tier"] != _seen["tier"]
		or absf(state["energy"] - _seen["energy"]) >= NOTICEABLE
		or absf(state["growth"] - _seen["growth"]) >= NOTICEABLE
	)


func _fade(to: float, duration: float) -> void:
	if _tween != null:
		_tween.kill()
	show()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", to, Membrane.seconds(duration))
	if to == 0.0:
		_tween.tween_callback(hide)


## Au changement de palier, une vésicule bourgeonne de la lentille, puis y rentre.
func _sprout(tier: int) -> void:
	if _bud_tween != null:
		_bud_tween.kill()
	_bud.text = "Palier %s" % TierLens.numeral(tier)
	_bud.size = _bud.custom_minimum_size
	var away := Vector2(0.0, -_bud.size.y - GAP)
	var inside := Vector2(0.0, LENS * 0.3)
	_bud.position = inside
	_bud.show()
	_bud.self_modulate.a = 0.0
	_bud_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_bud_tween.tween_property(_bud, "position", away, Membrane.seconds(0.25))
	_bud_tween.parallel().tween_property(_bud, "self_modulate:a", 1.0, Membrane.seconds(0.25))
	_bud_tween.tween_interval(BUD_SECONDS)
	_bud_tween.tween_property(_bud, "position", inside, Membrane.seconds(0.25))
	# Le mot s'efface avant de repasser sur le chiffre.
	_bud_tween.parallel().tween_property(_bud, "self_modulate:a", 0.0, Membrane.seconds(0.1))
	_bud_tween.tween_callback(_bud.hide)
