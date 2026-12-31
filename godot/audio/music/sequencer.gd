extends RefCounted
## L'horloge de la musique. On lui dit quelle scène on voudrait ; elle en change à la prochaine
## barre de mesure (au prochain temps pour le danger, qui ne peut pas attendre). Sert au jeu comme
## au rendu hors ligne des démos : même partition, mêmes transitions.

const Motif := preload("res://audio/music/motif.gd")
const Score := preload("res://audio/music/score.gd")
const Instruments := preload("res://audio/music/instruments.gd")

const URGENT: Array[StringName] = [&"danger", &"charge"]
## Scènes qui font taire ce qui résonne encore : le danger enlève, la mort coupe.
const CUTS: Array[StringName] = [&"danger", &"charge", &"death"]
## Ce que rend `advance` quand rien n'est dû.
const NOTHING := {"notes": [], "cut": false, "switched": -1.0}

var scene: StringName = &"silence"
var wanted: StringName = &"silence"
var tier := 0
var roam := false
## Forte pluie : une phrase sur deux, au grave (`score.heavy`).
var heavy_rain := false

var _beats := 0.0
var _bar_start := 0.0
var _index := -1
var _turn := 0
## Phrases rencontrées sous la pluie depuis l'entrée dans la scène.
var _phrases := 0
var _pending: Array[Dictionary] = []
## Note d'archet -> fois où elle a été jouée : un coup d'archet sur deux est l'autre.
var _strokes := {}


## Avance de `delta` secondes. Rend les notes à lancer maintenant ; `cut` vaut vrai quand il faut
## éteindre ce qui sonne ; `switched` est le temps (en noires) d'un changement de scène, ou -1.
func advance(delta: float) -> Dictionary:
	var before := _beats
	_beats += delta / Motif.BEAT
	var cut := false
	var switched := -1.0
	# Les temps se comptent depuis la barre en cours, pas depuis le démarrage de l'horloge.
	var next_beat := _bar_start + floorf(before - _bar_start) + 1.0
	var bar_end := _bar_start + Motif.BAR_BEATS
	if wanted != scene:
		var urgent := wanted in URGENT or scene == &"silence"
		var change := next_beat if urgent else bar_end
		if _index < 0 or _beats >= change:
			cut = wanted in CUTS
			# Le danger écarté, tout revient d'un coup : les quatre notes à la harpe.
			var relief := scene in [&"danger", &"charge"] and wanted not in CUTS
			switched = _beats if _index < 0 else change
			_enter(wanted, switched)
			if relief:
				for note: Dictionary in Motif.phrase("harp", 0.0, -10.0):
					note.beat += _bar_start
					_pending.append(note)
	if _index < 0 or _beats >= _bar_start + Motif.BAR_BEATS:
		if _index >= 0:
			_bar_start += Motif.BAR_BEATS
		_index += 1
		var cycle: int = Score.CYCLES[scene]
		if cycle > 0 and _index >= cycle:
			_index = 0
			_turn += 1
		_queue_bar()
	if _pending.is_empty() and not cut and switched < 0.0:
		return NOTHING
	var due: Array[Dictionary] = []
	for i in range(_pending.size() - 1, -1, -1):
		if _pending[i].beat <= _beats:
			due.append(_pending[i])
			_pending.remove_at(i)
	return {"notes": due, "cut": cut, "switched": switched}


func _enter(next: StringName, at: float) -> void:
	scene = next
	_bar_start = at
	_index = 0
	_turn = 0
	_phrases = 0
	_pending.clear()
	_queue_bar()


func _queue_bar() -> void:
	var notes := Score.bar(scene, _index, _turn, tier, roam)
	if heavy_rain and scene in Score.THINNED:
		notes = Score.heavy(notes)
		if not notes.is_empty():
			_phrases += 1
			if _phrases % 2 == 0:
				return
	for note: Dictionary in notes:
		note.beat += _bar_start
		if scene in Score.RETURNING:
			_alternate(note)
		_pending.append(note)


## La première fois, toujours le premier coup d'archet : le second est calculé après lui.
func _alternate(note: Dictionary) -> void:
	var name := Instruments.name_of(note.inst, note.midi, note.beats)
	if name not in Instruments.SECOND_STROKES:
		return
	var played: int = _strokes.get(name, 0)
	_strokes[name] = played + 1
	if played % 2 == 1:
		note.inst = "bow2"
