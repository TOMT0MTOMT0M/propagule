extends Control
## La goutte d'annonce : une vésicule de verre qui naît au bord droit, hors des 60 % centraux,
## contient le dessin de la chose gagnée, puis se retire. Aucun clic demandé.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const Medal := preload("res://ui/strate/medal.gd")
const WIDE := 330.0
const HOLD := 5.0
const MARGIN := 34.0

var _column := VBoxContainer.new()
var _body := GlassBody.new()
var _medal := Medal.new()
var _head := VesicleLabel.new("", 20, 40.0, &"Detail")
var _name := VesicleLabel.new("", 26, 52.0, &"Value")
var _reward := Label.new()
var _tween: Tween
var _busy := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", 4)
	_column.custom_minimum_size.x = WIDE
	_column.add_child(_body)
	_body.tune({"merge": 26.0, "bevel": 26.0, "bend": 46.0, "milk": 0.22})
	var drop := Control.new()
	drop.custom_minimum_size = Vector2(150.0, 150.0)
	drop.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(drop)
	drop.add_child(_medal)
	_medal.position = Vector2(15.0, 15.0)
	_medal.size = Vector2(120.0, 120.0)
	_body.follow(drop)
	var card := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 18)
	_column.add_child(card)
	_body.follow(card, 44.0, 5.0)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	card.add_child(lines)
	for label: Label in [_head, _name]:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size = Vector2(0.0, 30.0)
		lines.add_child(label)
	_reward.theme_type_variation = &"Small"
	_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward.custom_minimum_size.x = WIDE - 40.0
	lines.add_child(_reward)
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(ink)
	Membrane.ink(_column, ink)
	_medal.material = null
	hide()


func busy() -> bool:
	return _busy


func say(deposit: Dictionary, room: Vector2) -> void:
	_busy = true
	_head.text = "Dépôt dans la Strate"
	_name.text = deposit["name"]
	_reward.text = deposit["reward"]
	_medal.show_deposit(deposit["id"], true)
	show()
	_column.reset_size()
	var spot := Vector2(room.x - WIDE - MARGIN, room.y * 0.22)
	_column.pivot_offset = Vector2(WIDE, 80.0)
	_column.position = spot + Vector2(WIDE * 0.6, 0.0)
	_column.scale = Vector2.ONE * 0.2
	modulate.a = 0.0
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel()
	var time := Membrane.seconds(0.7)
	_tween.tween_property(self, "modulate:a", 1.0, time * 0.5)
	_tween.tween_property(_column, "position", spot, time).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	_tween.tween_property(_column, "scale", Vector2.ONE, time).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	_tween.chain().tween_interval(HOLD)
	_tween.chain().tween_property(self, "modulate:a", 0.0, Membrane.seconds(0.6))
	_tween.chain().tween_callback(_done)


## Un menu ou un danger passe devant : la goutte s'efface aussitôt.
func dismiss() -> void:
	if _busy:
		if _tween != null:
			_tween.kill()
		_done()


func _done() -> void:
	_busy = false
	hide()
