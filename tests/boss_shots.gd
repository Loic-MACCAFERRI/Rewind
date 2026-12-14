extends Node
## Screenshots of The Regulator: its gear machine, a jam, and the defeat
## animation frame by frame. Needs a window:
##   Godot --path . res://tests/boss_shots.tscn -- <output folder>

var _out := "user://boss_shots"
var _cam: Camera3D


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false   # no level cutscenes: levels start straight away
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
	GameState.start_level(30)
	await _wait(150)
	var level := tree.current_scene
	var boss: Regulator = tree.get_first_node_in_group("boss")
	await _shot("b1_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 500
	level.add_child(_cam)
	await _view(Vector3(0, 14, 9), Vector3(0, 8, -30), "b2_machine")
	await _view(Vector3(14, 6, 9), Vector3(-6, 18, -30), "b2_hall")
	await _view(Vector3(-6, 10, -10), Vector3(-9, 6, -24), "b3_wall_gears")
	await _view(Vector3(-8, 5, -3), Vector3(-12.45, 0.6, -14), "b4_rim_gears")
	# A jam: box onto the left plate, the gear spits it out, a rewind flies it
	# back in. Then a few moments of the red running back.
	var box := level.find_children("*", "PushableBox", true, false)[0] as PushableBox
	box.global_position = (level.find_child("Plate1", true, false) as Node3D).global_position
	box.rewindable.clear_history()
	_cam.global_position = Vector3(-4, 9, 2)
	_cam.look_at(Vector3(-12, 3, -22))
	while not box.is_flying():
		await _wait(1)
	await _wait(14)
	await _shot("b5_spit")
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	while boss.hits == 0:
		await _wait(1)
	Input.action_release("rewind")
	await _wait(20)
	await _shot("b5_jam")
	await _wait(60)
	await _shot("b6_jammed")
	# Close up on where the stopped gear grinds against the turning crown.
	_unpause(level)
	_cam.global_position = Vector3(-2.5, 8.5, -29.5)
	_cam.look_at(Vector3(-6.4, 10.2, -35.7))
	await _wait(10)
	await _shot("b6_grinding")
	# The defeat, seen from above the entrance.
	tree.get_first_node_in_group("player").global_position = Vector3(0, 0.1, 7)
	_cam.global_position = Vector3(0, 16, 8)
	_cam.look_at(Vector3(0, 3, -14))
	_unpause(level)
	boss._defeat()
	for t in [0.4, 1.4, 1.9, 2.4, 3.2, 4.4]:
		await _wait_until(t)
		await _shot("b7_defeat_%.1f" % t)
	tree.quit()


var _t0 := -1.0
func _wait_until(t: float) -> void:
	if _t0 < 0.0:
		_t0 = Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - _t0 < t:
		await get_tree().process_frame


func _view(from: Vector3, at: Vector3, shot_name: String) -> void:
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true
	await _wait(8)
	await _shot(shot_name)


## Wait `frames` sixtieths of a second (real time, since the frame rate isn't capped).
func _wait(frames: int) -> void:
	await get_tree().create_timer(frames / 60.0).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


## If the window lost focus or got a stray key, the pause menu may be open:
## close it, so the shots show the game.
func _unpause(level: Node) -> void:
	for ui in level.find_children("*", "CanvasLayer", false, false):
		if ui.get("_pause"):
			ui._resume()
	get_tree().paused = false
