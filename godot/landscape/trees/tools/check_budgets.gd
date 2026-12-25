extends SceneTree
## Headless check: triangle budgets and determinism of every species, variant and rank over five seeds.
## godot --headless --path godot --script res://landscape/trees/tools/check_budgets.gd

const Species := preload("../species.gd")
const SEEDS := [0, 1, 42, 9001, 123456789]


func _initialize() -> void:
	var failed := 0
	var checked := 0
	for id: String in Species.SPECIES:
		var shrub: bool = Species.SPECIES[id].get("shrub", false)
		var limit := [2200, 300] if shrub else [14000, 1400]
		var most := [0, 0]
		var heights: Array = []
		for v in Species.variants(id):
			for s: int in SEEDS:
				var boxes: Array = []
				for rank in 2:
					var mesh := Species.mesh(id, v, rank, s)
					var again := Species.mesh(id, v, rank, s)
					var tris := 0
					for k in mesh.get_surface_count():
						var arrays := mesh.surface_get_arrays(k)
						tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
						if arrays[Mesh.ARRAY_VERTEX] != again.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
							print("TREES: not deterministic ", id, " v", v, " seed ", s, " rank ", rank)
							failed += 1
					most[rank] = maxi(most[rank], tris)
					boxes.append(mesh.get_aabb())
					checked += 1
					if mesh.get_surface_count() != 2 or tris > limit[rank] or tris < 20:
						print("TREES: bad mesh ", id, " v", v, " seed ", s, " rank ", rank, " tris ", tris)
						failed += 1
				var near: AABB = boxes[0]
				var far: AABB = boxes[1]
				heights.append(far.end.y / near.end.y)
		var low: float = heights.min()
		var high: float = heights.max()
		print("TREES: %-9s rank0 <= %d  rank1 <= %d  height rank1/rank0 %.3f..%.3f" % [id, most[0], most[1], low, high])
	print("TREES: %s, %d meshes, %d failures" % ["PASS" if failed == 0 else "FAIL", checked, failed])
	quit(0 if failed == 0 else 1)
