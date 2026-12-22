# gdlint: disable=max-public-methods
extends RefCounted
## Établi : la forme en cours, la sélection, les gestes et leur historique.
## Un geste part toujours d'une copie (`_base`) : le refaire à chaque image ne dérive pas.

signal changed
signal gesture_ended
signal refused(reason: String)

const CellForm := preload("res://kyste/cell_form.gd")
const HISTORY := 100
## Ce sans quoi une cellule ne peut pas vivre : le dernier ne se retire pas.
const VITAL: Array[StringName] = [&"beater", &"retort", &"ember"]

var form: CellForm = CellForm.starter()
var symmetric := true
var selected := -1

var _undo: Array[CellForm] = []
var _redo: Array[CellForm] = []
## Forme au début du geste, pour l'historique.
var _before: CellForm
## Forme sans l'organite manipulé (ni son reflet).
var _base: CellForm
var _item := {}
var _paired := false


func is_busy() -> bool:
	return _before != null


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	_travel(_undo, _redo)


func redo() -> void:
	_travel(_redo, _undo)


func select(index: int) -> void:
	if index != selected:
		end_gesture()
		selected = index


func cycle(step: int) -> void:
	# Une place de plus : « rien », c'est-à-dire le contour.
	select(posmod(selected + 1 + step, form.organelles.size() + 1) - 1)


func selected_item() -> Dictionary:
	return form.organelles[selected] if selected >= 0 else {}


func can_remove() -> bool:
	return selected >= 0 and _can_lose(selected)


func begin_contour() -> void:
	end_gesture()
	_before = form.copy()


## `amount` : déplacement du bord depuis le début du geste, en rayons.
func pull_contour(bearing: float, amount: float) -> void:
	var next := _before.copy()
	next.pull(bearing, amount, symmetric)
	_accept(next)


## Pour la molette et la manette : on part de la forme du moment.
func nudge_contour(bearing: float, amount: float) -> void:
	if not is_busy():
		begin_contour()
	var next := form.copy()
	next.pull(bearing, amount, symmetric)
	_accept(next)


func begin_new(kind: StringName) -> void:
	end_gesture()
	_before = form.copy()
	_base = form.copy()
	_item = CellForm.make(kind, 0.0, 0.5)
	_paired = symmetric
	selected = -1


func begin_organelle() -> void:
	var index := selected
	end_gesture()
	selected = index
	_before = form.copy()
	_item = form.organelles[index].duplicate()
	var twin := form.twin_of(index) if symmetric else -1
	_paired = twin >= 0
	_base = _without(form, index, twin)


## Amène l'organite à cet endroit de la cellule, ou à la place valide la plus proche.
func move_to(at: Vector2) -> bool:
	var bearing := at.angle()
	var item := _item.duplicate()
	item["bearing"] = bearing
	if not CellForm.KINDS[item["kind"]]["rim"]:
		var reach := _base.radius_at(bearing)
		var deepest := maxf(1.0 - float(item["size"]) / reach, 0.0)
		item["depth"] = clampf(at.length() / reach, 0.0, deepest)
		if float(item["depth"]) < 0.04:
			item["depth"] = 0.0
			item["bearing"] = 0.0
	return _place(item)


## `angle` dans le repère de la cellule ; la taille est ramenée à ce qui tient.
func reshape(angle: float, size: float) -> void:
	var item := _item.duplicate()
	item["lean"] = angle_difference(item["bearing"], angle)
	if CellForm.KINDS[item["kind"]]["rim"]:
		item["lean"] = clampf(item["lean"], -CellForm.MAX_LEAN, CellForm.MAX_LEAN)
	var wanted := clampf(size, CellForm.MIN_SIZE, CellForm.MAX_SIZE)
	while wanted >= CellForm.MIN_SIZE:
		item["size"] = wanted
		if _place(item, false):
			_item = item
			return
		wanted -= 0.01


## Retire l'organite manipulé tant que le geste le tient hors de la coque.
func lift() -> bool:
	if selected >= 0 and not _can_lose(selected):
		return false
	form = _base.copy()
	selected = -1
	changed.emit()
	return true


func remove_selected() -> void:
	if selected < 0:
		return
	if not _can_lose(selected):
		refused.emit("Sans lui, la cellule ne peut pas vivre")
		return
	begin_organelle()
	lift()
	end_gesture()


## Pose sans viser : le premier endroit utile pour ce genre.
func add(kind: StringName) -> void:
	begin_new(kind)
	var bearings := {&"beater": 125.0, &"garner": 115.0, &"retort": 60.0, &"taster": 25.0}
	bearings.merge({&"fringe": 80.0, &"creel": 0.0})
	var at := Vector2.from_angle(deg_to_rad(bearings[kind]))
	if not CellForm.KINDS[kind]["rim"]:
		at *= 0.55
	if not move_to(at):
		refuse_placement()
	end_gesture()


func refuse_placement() -> void:
	var full := form.organelles.size() >= CellForm.MAX_ORGANELLES
	var poor := form.cost() + CellForm.cost_of(_item) > CellForm.BUDGET
	var reason := "Pas assez d'énergie" if poor else "Plus de place dans la cellule"
	refused.emit("Trop d'organites" if full else reason)


func end_gesture() -> void:
	if _before == null:
		return
	form.normalize()
	if not form.refit(symmetric):
		form = _before.copy()
		selected = mini(selected, form.organelles.size() - 1)
	if selected >= form.organelles.size():
		selected = -1
	if not form.equals(_before):
		_undo.append(_before)
		if _undo.size() > HISTORY:
			_undo.pop_front()
		_redo.clear()
	_before = null
	_base = null
	changed.emit()
	gesture_ended.emit()


func affordable() -> Dictionary:
	var left := CellForm.BUDGET - form.cost()
	var room := form.organelles.size() < CellForm.MAX_ORGANELLES
	var found := {}
	for kind: StringName in CellForm.KINDS:
		found[kind] = room and left >= CellForm.KINDS[kind]["cost"]
	return found


func _place(item: Dictionary, may_slide := true) -> bool:
	for paired: bool in [true, false] if _paired else [false]:
		var placed: Array[Dictionary]
		if may_slide:
			placed = _base.settle(item, _base.organelles, paired)
		else:
			placed = _base.place(item, _base.organelles, paired)
		if placed.is_empty():
			continue
		var next := _base.copy()
		next.organelles.append_array(placed)
		if next.organelles.size() > CellForm.MAX_ORGANELLES or next.cost() > CellForm.BUDGET:
			continue
		form = next
		selected = _base.organelles.size()
		if may_slide:
			_item = placed[0].duplicate()
			_item["lean"] = item["lean"]
		changed.emit()
		return true
	return false


func _accept(next: CellForm) -> void:
	if next.refit(symmetric) and next.cost() <= CellForm.BUDGET:
		form = next
		selected = -1
		changed.emit()


func _can_lose(index: int) -> bool:
	var kind: StringName = form.organelles[index]["kind"]
	if not VITAL.has(kind):
		return true
	var lost := 2 if symmetric and form.twin_of(index) >= 0 else 1
	return form.count(kind) > lost


func _without(from: CellForm, index: int, twin: int) -> CellForm:
	var next := from.copy()
	for i: int in [maxi(index, twin), mini(index, twin)]:
		if i >= 0:
			next.organelles.remove_at(i)
	return next


func _travel(from: Array[CellForm], to: Array[CellForm]) -> void:
	end_gesture()
	if from.is_empty():
		return
	to.append(form)
	form = from.pop_back()
	selected = -1
	changed.emit()
	gesture_ended.emit()
