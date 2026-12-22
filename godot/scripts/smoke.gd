extends Node3D
## Scène de fumée : prouve que le projet démarre et que le pont Rust est chargé.
## `scripts/smoke.sh` exige la ligne « SMOKE: PASS » et aucun message d'erreur.


func _ready() -> void:
	if not ClassDB.class_exists("PropaguleBridge"):
		print("SMOKE: FAIL bridge class missing")
		get_tree().quit(1)
		return
	var bridge: Object = ClassDB.instantiate("PropaguleBridge")
	var version: String = bridge.call("bridge_version")
	if version.is_empty():
		print("SMOKE: FAIL empty bridge version")
		get_tree().quit(1)
		return
	print("SMOKE: bridge ", version)
	print("SMOKE: PASS")
	get_tree().quit(0)
