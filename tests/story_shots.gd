extends Node
## Plays one level cutscene from the start, for recording with Movie Maker
## (frames at a fixed rate, so timing is exact whatever the machine does):
##   Godot --path . res://tests/story_shots.tscn --write-movie <dir>/f.png
##         --fixed-fps 4 --quit-after 240 -- <level index>
## 30 = the Regulator's introduction, 5 = the arrival at High Noon (2-1).
## Never touches the save file.


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = true
	GameState.stories_seen = {}
	var args := OS.get_cmdline_user_args()
	var index := int(args[0]) if args.size() > 0 else 30
	# Keep this node alive across the scene change (see flow_test.gd).
	var dummy := Node.new()
	get_tree().root.add_child.call_deferred(dummy)
	await get_tree().process_frame
	get_tree().current_scene = dummy
	GameState.start_level(index)
