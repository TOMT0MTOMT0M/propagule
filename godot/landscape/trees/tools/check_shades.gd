extends SceneTree
## Headless check: the shadow of the leaves still comes from today's `foliage.gdshader`, leaf textures and `mip_gain`,
## and `Shades.as_read` still says what the engine makes of an array.
## Without a display no texture array can be read back: the check does without them, and its log must be clean.
## godot --headless --path godot --script res://landscape/trees/tools/check_shades.gd

const Species := preload("../species.gd")
const Shades := preload("../tree_shades.gd")
const Skins := preload("../forest_skins.gd")


func _initialize() -> void:
	Species._plants = [null, null]
	Species._bark = [null, null]
	var failed := 0
	for id: String in Species.SPECIES:
		var layer: int = Species.SPECIES[id].leaf[0]
		var skin := Species.skins(id)[1]
		if not Skins.check(skin.shader.code) or not Shades.check(layer, Species.DIR + "textures/leaf_%s_c.webp", skin, layer in Species.CELLS):
			print("SHADES: %s has changed" % id)
			failed += 1
		for variant in Species.variants(id):
			for rng_seed: int in [1, 42]:
				var kept := []
				var mesh := Species.mesh(id, variant, 1, rng_seed, kept)
				for surface in 2:
					if Shades.as_read(kept[surface]) != mesh.surface_get_arrays(surface):
						print("SHADES: %s %d, surface %d is not what the engine reads back" % [id, variant, surface])
						failed += 1
	print("SHADES: %s, %d species, %d failures" % ["PASS" if failed == 0 else "FAIL", Species.SPECIES.size(), failed])
	quit(0 if failed == 0 else 1)
