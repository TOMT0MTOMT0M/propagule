extends SceneTree
## Tire autant d'identifiants `uid://` que demandé, avec le générateur de Godot. Lancé par scripts/uid.sh.


func _init() -> void:
	var count := int(OS.get_cmdline_user_args()[0])
	for i in count:
		print("UID ", ResourceUID.id_to_text(ResourceUID.create_id()))
	print("UIDS: PASS ", count)
	quit()
