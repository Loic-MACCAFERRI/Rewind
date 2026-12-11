extends Node
## Screenshots of the world map: each island, a walk and a bridge crossing.
## Needs a window (not --headless):
##   Godot --path . res://tests/map_shots.tscn -- <output folder>

var _out := "user://map_shots"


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
	GameState.save_enabled = false
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	GameState.best_times = {0: 72.4, 1: 95.91, 2: 61.2, 3: 88.05, 4: 120.5, 5: 54.3, 6: 70.0, 7: 81.0, 8: 66.6, 9: 99.9, 10: 58.1, 30: 140.2}
	GameState.unlocked = 13   # play order: includes world 1's boss

	tree.change_scene_to_file("res://scenes/menus/title_screen.tscn")
	await _wait(20)
	tree.current_scene._open_select()
	var map: WorldMap = tree.current_scene.get_child(-1)
	await _wait(60)
	await _shot("m1_start")          # world 3, on 3-2
	map._switch_world(0)
	await _wait(120)
	await _shot("m2_world1")
	map._switch_world(1)
	await _wait(120)
	await _shot("m3_world2")
	map._step(1)
	await _wait(12)
	await _shot("m4_walking")
	await _wait(60)
	map._step(1)                     # 2-5 -> bridge -> 3-1
	await _wait(55)
	await _shot("m5_bridge")
	await _wait(120)
	map._step(1)
	await _wait(80)
	map._step(1)                     # 3-3 is locked: Tick shakes his head
	await _wait(6)
	await _shot("m6_world3_locked")
	map._play()
	await _wait(14)
	await _shot("m7_hop")
	GameState.unlocked = GameState.LEVELS.size()
	for w in [3, 4, 5]:
		map._hop = -1.0
		map._tick.hop = 0.0
		map._switch_world(w)
		await _wait(150)
		await _shot("m8_world%d" % (w + 1))
	tree.quit()


## Wait `frames` sixtieths of a second (real time, since the frame rate isn't capped).
func _wait(frames: int) -> void:
	await get_tree().create_timer(frames / 60.0).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	print("saved ", shot_name)
