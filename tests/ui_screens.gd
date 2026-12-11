extends Node
## Captures a screenshot of every menu screen, for checking the UI by eye.
## Needs a window (not --headless):
##   Godot --path . res://tests/ui_screens.tscn -- <output folder>

var _out := "user://screens"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# Fake some progress so the level select shows every card state.
	GameState.save_enabled = false
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	GameState.best_times = {0: 72.4, 1: 95.91, 2: 61.2, 3: 88.05, 4: 120.5, 30: 140.2, 5: 54.3}
	GameState.unlocked = 8   # counted in play order: world 1, its boss, 2-1, 2-2

	tree.change_scene_to_file("res://scenes/menus/title_screen.tscn")
	await _wait(40)
	await _shot("1_title")

	# The world map (more map shots: tests/map_shots.tscn).
	tree.current_scene._open_select()
	await _wait(60)
	await _shot("2_world_map")

	tree.current_scene.get_child(-1)._close()
	tree.current_scene._open_debug()
	await _wait(20)
	await _shot("7_save_editor")
	tree.current_scene.get_child(-1)._close()
	tree.current_scene._open_settings()
	await _wait(20)
	await _shot("4_settings")

	GameState.start_level(2)
	await _wait(90)
	await _shot("5_hud")
	var ui = tree.current_scene.find_children("*", "CanvasLayer", false, false)[0]
	ui._open_pause()
	await _wait(20)
	await _shot("3_pause")
	ui._resume()

	# Emit the signal directly so the test never writes to the real save file.
	GameState.level_completed.emit(47.62, 44.10, false)
	await _wait(70)
	await _shot("6_complete")

	# A boss fight: the boss bar at the top, one hit already taken.
	GameState.start_level(30)
	await _wait(200)
	var boss = tree.get_first_node_in_group("boss")
	var box := tree.current_scene.find_children("*", "PushableBox", true, false)[0] as Node3D
	box.global_position = (tree.current_scene.find_child("Plate1", true, false) as Node3D).global_position
	await _wait(40)
	await _shot("8_boss_hud")
	tree.quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(shot_name + ".png"))
	print("saved ", shot_name)
