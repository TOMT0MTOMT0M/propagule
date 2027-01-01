extends Node
## Empties the engine's queue of background work before the game closes.
##
## Godot 4.8 can sleep for ever on quit when low priority tasks, mostly pipeline compilations, still wait in the
## WorkerThreadPool (godotengine/godot#126038). Seen on a cold shader cache. Remove this file once the pinned version
## carries the fix (#126674).


func _exit_tree() -> void:
	# The root leaves after every other node: nothing in the game adds work behind this.
	get_tree().root.tree_exiting.connect(_drain, CONNECT_ONE_SHOT)


## The queue is served in order: once an empty low priority task has run, nothing waits before it any more.
func _drain() -> void:
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func() -> void: pass, false, "exit drain"))
