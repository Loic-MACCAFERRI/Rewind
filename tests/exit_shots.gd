extends Node
## Walks Tick into level 1-1's exit, for recording the exit animation with
## Movie Maker (exact timing):
##   Godot --path . res://tests/exit_shots.tscn --write-movie <dir>/f.png
##         --fixed-fps 10 --quit-after 40 -- [level index]
## Never touches the save file.


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	var args := OS.get_cmdline_user_args()
	var index := int(args[0]) if args.size() > 0 else 0
	var dummy := Node.new()          # keeps this node alive across the scene change
	get_tree().root.add_child.call_deferred(dummy)
	await get_tree().process_frame
	get_tree().current_scene = dummy
	GameState.start_level(index)
	await get_tree().process_frame
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player") as Player
	var goal := get_tree().current_scene.find_children("*", "GoalPortal", true, false)[0] as Node3D
	# 4 m in front of the ring, walking in.
	player.teleport(Transform3D(Basis(), goal.global_position + Vector3(0, 0.2, 4.0)))
	player.locked = true
	player.auto_walk = Vector3.FORWARD * 0.6
