extends RefCounted
## Lois du son de la Trame, sans aucun nœud : quels sons partent et à quel volume vivent les couches
## continues. Le nœud (`trame_sound.gd`) et l'export hors ligne (`trame_proof.gd`) les partagent.

const Voices := preload("res://audio/trame/trame_voices.gd")

## Niveau de chaque couche continue à pleine activité (dB). Au pas de la Trame, muscles et peau
## passent 2 à 5 LU sous les os (les os sont des sons brefs, plus bas dans ce fichier).
const LAYER_DB := {
	&"grain": -25.0,  # sous les os, inchangé
	&"muscles": -8.0,  # frottement, à peine relevé : il était presque en place
	&"skin": -3.3,  # souffle étouffé par son filtre : il lui faut plus de gain
}
## Vitesse d'avancement (progression par seconde) qui donne le plein niveau.
const FULL_SPEED := 0.55
const SPEED_TAU := 0.08
const ATTACK_TAU := 0.09
const RELEASE_TAU := 0.16
const SKIN_OPEN_HZ := 1900.0
const SKIN_SHUT_HZ := 170.0
const BREATH_SILENCE_S := 0.5
## Écart minimal entre deux os entendus : l'animation en pose jusqu'à 14 en un dixième de seconde.
## Ceux qui tombent dans l'intervalle sont tus (une file les décalerait de l'image).
const BONE_GAP_S := 0.028
## Longueurs d'os (m) qui donnent la note la plus aiguë et la plus grave.
const SHORT_BONE := 0.03
const LONG_BONE := 1.2
## Écart latéral (m) qui place un os tout à fait sur le côté.
const PAN_REACH := 1.5

## Sons brefs à lancer : [clé, dB, hauteur]. Vidé par l'appelant.
var cues: Array = []
var gains := {&"grain": 0.0, &"muscles": 0.0, &"skin": 0.0}
var skin_hz := SKIN_OPEN_HZ
var rng := RandomNumberGenerator.new()

var _stage := &""
var _progress := 0.0
var _seen := 0.0
var _speed := 0.0
var _breath_left := -1.0
var _last_take := {}
var _clock := 0.0
var _last_bone := -1.0
## Vrai entre l'entrée d'une étape et sa première progression.
var _fresh := false


func _init() -> void:
	rng.randomize()


func stage_started(stage_name: StringName) -> void:
	_stage = stage_name
	_progress = 0.0
	_seen = 0.0
	_speed = 0.0
	_fresh = true
	_breath_left = BREATH_SILENCE_S if stage_name == &"breath" else -1.0


func stage(stage_name: StringName, progress: float) -> void:
	var value := clampf(progress, 0.0, 1.0)
	if stage_name != _stage:  # reprise ou recul vers une autre étape : pas de saut de vitesse
		stage_started(stage_name)
	# On entre parfois par la fin (recul) : partir de là, sans saut de vitesse.
	if _fresh:
		_fresh = false
		_seen = value
	_progress = value


func stage_finished(stage_name: StringName) -> void:
	if stage_name == _stage and stage_name != &"breath":
		_stage = &""


func bone_set(length_m: float, position: Vector3) -> void:
	if _last_bone >= 0.0 and _clock - _last_bone < BONE_GAP_S:
		return
	_last_bone = _clock
	var span := log(maxf(length_m, 0.001) / SHORT_BONE) / log(LONG_BONE / SHORT_BONE)
	var note := roundi((1.0 - clampf(span, 0.0, 1.0)) * (Voices.BONE_STEPS.size() - 1))
	var pan := roundi((clampf(position.x / PAN_REACH, -1.0, 1.0) + 1.0) * 2.0)
	var take := _take("bone%d" % note, Voices.BONE_TAKES)
	_cue("bone_%d_%d_%d" % [note, pan, take], -13.0, 2.0, 0.006)


func part_set(kind: StringName) -> void:
	if kind != &"mouth" and kind != &"eye":
		return
	var db := -13.0 if kind == &"mouth" else -16.0
	_cue("part_%s_%d" % [kind, _take(kind, Voices.TAKES)], db, 1.0, 0.03)


func gesture(kind: StringName, cost: float) -> void:
	if not Voices.GESTURES.has(kind):
		return
	var tier := clampi(int(clampf(cost, 0.0, 1.0) * 3.0), 0, 2)
	var take := _take(kind, Voices.TAKES)
	_cue("gesture_%s_%d_%d" % [kind, tier, take], -13.0 + tier, 1.2, 0.006)


func refuse() -> void:
	_cue("refuse_%d" % _take("refuse", Voices.TAKES), -10.0, 0.8, 0.015)


func open() -> void:
	_cue("open_%d" % _take("open", Voices.TAKES), -14.0, 1.0, 0.03)


func close() -> void:
	_cue("close_%d" % _take("close", Voices.TAKES), -15.0, 1.0, 0.03)


## Avance d'une image. Rend vrai une seule fois, quand la première inspiration doit partir.
func update(delta: float) -> bool:
	if delta <= 0.0:
		return false
	_clock += delta
	var raw := (_progress - _seen) / delta
	_seen = _progress
	_speed += (raw - _speed) * (1.0 - exp(-delta / SPEED_TAU))
	var active := pow(clampf(_speed / FULL_SPEED, 0.0, 1.0), 0.6)
	var targets := {&"grain": 0.0, &"muscles": 0.0, &"skin": 0.0}
	match _stage:
		&"bones":
			targets[&"grain"] = active
		&"muscles":
			targets[&"muscles"] = active
		&"skin":
			targets[&"skin"] = active * (1.0 - 0.95 * _progress * _progress)
			var goal := SKIN_OPEN_HZ * pow(SKIN_SHUT_HZ / SKIN_OPEN_HZ, _progress)
			skin_hz += (goal - skin_hz) * (1.0 - exp(-delta / ATTACK_TAU))
	for layer in Voices.LAYERS:
		var tau := ATTACK_TAU if targets[layer] > gains[layer] else RELEASE_TAU
		gains[layer] += (targets[layer] - gains[layer]) * (1.0 - exp(-delta / tau))
	if _breath_left < 0.0:
		return false
	_breath_left -= delta
	if _breath_left > 0.0:
		return false
	_breath_left = -1.0
	return true


## Une prise différente de la précédente.
func _take(family: String, count: int) -> int:
	var last: int = _last_take.get(family, -1)
	var take := rng.randi_range(0, count - 1)
	if take == last:
		take = (take + 1) % count
	_last_take[family] = take
	return take


func _cue(key: String, db: float, db_spread: float, pitch_spread: float) -> void:
	var pitch := 1.0 + rng.randf_range(-pitch_spread, pitch_spread)
	cues.append([key, db + rng.randf_range(-db_spread, db_spread), pitch])
