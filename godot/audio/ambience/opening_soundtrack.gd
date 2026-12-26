extends Node
## Bande son de la séquence d'ouverture. Enfant d'un nœud qui porte `time` (secondes) : elle le
## suit, sauts compris. Retient l'ambiance de la phase cellule, puis la laisse venir dans l'eau.

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Director := preload("res://audio/sound_director.gd")

const AIR := &"OpeningAir"
const WATER := &"OpeningWater"
## Couche : bus, puis clés [secondes, amplitude].
const LAYERS := {
	"space": [WATER, [[0.3, 0.0], [4.0, 0.2], [13.0, 0.2], [22.0, 0.08], [28.0, 0.0]]],
	"entry":
	[AIR, [[13.0, 0.0], [18.0, 0.07], [24.0, 0.4], [27.5, 0.6], [31.5, 0.12], [34.0, 0.0]]],
	"altitude":
	[
		AIR,
		[
			[22.0, 0.0],
			[27.0, 0.25],
			[30.5, 0.45],
			[36.0, 0.22],
			[41.0, 0.1],
			[46.0, 0.05],
			[48.0, 0.0]
		]
	],
	"surf":
	[AIR, [[29.0, 0.0], [34.0, 0.25], [38.0, 0.6], [42.0, 0.38], [45.5, 0.25], [48.2, 0.0]]],
	"lapping": [AIR, [[34.0, 0.0], [39.0, 0.3], [43.0, 0.55], [46.0, 0.45], [47.6, 0.0]]],
	"under": [WATER, [[45.8, 0.0], [47.4, 0.55], [52.0, 0.45], [57.0, 0.18], [60.0, 0.1]]],
}
## Retouche de chaque couche (dB), par-dessus ses clés : l'entrée dans la goutte reste sous -14 LUFS
## et arrive au niveau de l'eau de la cellule.
const LAYER_DB := {
	"surf": -5.0,  # une crête de vague tirée au sort montait à -10
	"lapping": -4.0,  # suit le ressac
	"under": -6.0,  # tenait 10 dB au-dessus de l'eau qui la remplace
}
## Ouverture du filtre de l'air (Hz) : il se referme quand on passe sous la surface.
const AIR_CUT := [
	[0.0, 900.0],
	[20.0, 2500.0],
	[28.0, 9000.0],
	[38.0, 14000.0],
	[42.5, 6000.0],
	[45.8, 4000.0],
	[47.2, 250.0]
]
## Ambiance cellule : amplitude selon le temps.
const CELL_GATE := [[46.5, 0.0], [50.0, 0.12], [54.5, 0.35], [57.5, 1.0]]
## Secondes, son, volume (dB).
const CUES := [
	[46.4, "plunge", -11.0],
	[51.6, "heart_0", -11.0],
	[53.2, "heart_1", -9.0],
	[54.6, "heart_2", -7.0]
]

var _bank := Bank.new()
var _air: AudioEffectLowPassFilter
var _players := {}
var _gates: Array = []
var _before := -1.0


func _ready() -> void:
	_air = Mix.bus(AIR)
	Mix.bus(WATER)
	var names: Array[String] = []
	names.assign(LAYERS.keys())
	for cue: Array in CUES:
		names.append(cue[1])
	_bank.start(names)
	_hold_cell_ambience.call_deferred()


func _exit_tree() -> void:
	_bank.cancel()
	for gate: Array in _gates:
		var index := AudioServer.get_bus_index(gate[0])
		for i in AudioServer.get_bus_effect_count(index):
			if AudioServer.get_bus_effect(index, i) == gate[1]:
				AudioServer.remove_bus_effect(index, i)
				break


func _process(delta: float) -> void:
	var time: float = get_parent().get("time")
	for layer: String in LAYERS:
		if not _players.has(layer):
			var stream := _bank.fetch(layer)
			if stream == null:
				continue
			_players[layer] = Mix.loop(self, stream, LAYERS[layer][0])
		var goal := _curve(LAYERS[layer][1], time) * db_to_linear(LAYER_DB.get(layer, 0.0))
		Mix.glide(_players[layer], goal, delta)
	_air.cutoff_hz = _curve(AIR_CUT, time)
	for gate: Array in _gates:
		gate[1].volume_db = linear_to_db(maxf(_curve(CELL_GATE, time), 0.0001))
	for cue: Array in CUES:
		# Un saut par-dessus un repère ne le rejoue pas en retard.
		if _before < cue[0] and time >= cue[0] and time - cue[0] < 0.5:
			Mix.shot(self, _bank.fetch(cue[1]), WATER, cue[2])
	_before = time


## La partie a déjà son directeur à côté de l'ouverture ; la scène d'essai n'en a pas.
func _hold_cell_ambience() -> void:
	Buses.ensure()
	for bus: StringName in [Buses.MUSIC, Buses.AMBIENCE]:
		var gate := AudioEffectAmplify.new()
		gate.volume_db = -80.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), gate)
		_gates.append([bus, gate])
	var host := get_parent().get_parent()
	for node in host.get_children():
		if node.get_script() == Director:
			return
	var director := Director.new()
	director.set_depth(0.25)
	add_child(director)


static func _curve(keys: Array, at: float) -> float:
	if at <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if at < keys[i][0]:
			var x := smoothstep(keys[i - 1][0], keys[i][0], at)
			return lerpf(keys[i - 1][1], keys[i][1], x)
	return keys[keys.size() - 1][1]
