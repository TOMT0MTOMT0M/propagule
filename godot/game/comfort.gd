extends Node
## Secousses et éclairs réduits : passe après tout le monde et calme ce que la rive vient de
## dessiner. La cellule, elle, lit ses réglages dans `game_world.gd`.

const Settings := preload("res://ui/settings.gd")

var _game: Node


func _init(game: Node) -> void:
	_game = game
	process_priority = 100


func _process(_delta: float) -> void:
	var shore: Node = _game.get("_shore")
	if shore == null:
		return
	var land: Variant = shore.get("land")
	var weather: Variant = land.get("weather") if land != null else null
	if Settings.value("calm_shake"):
		shore.set("_shake", 0.0)
		if weather != null and weather.get("shake") != null:
			weather.set("shake", 0.0)
	if Settings.value("calm_flash"):
		RenderingServer.global_shader_parameter_set(&"wx_flash", 0.0)
		var sky: Variant = weather.get("sky") if weather != null else null
		if sky != null and sky.get("director") != null:
			sky.get("director").set("flash", 0.0)
