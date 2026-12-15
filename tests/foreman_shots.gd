extends Node
## Screenshots of The Foreman: the foundry, the Foreman and its hammer, a
## crate on the belt, the wind-up, a crushed crate, the hit, the sweepers and
## the defeat. Needs a window:
##   Godot --path . res://tests/foreman_shots.tscn -- <output folder>

var _out := "user://foreman_shots"
var _cam: Camera3D


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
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
	GameState.start_level(33)
	await _wait(60)
	var level := tree.current_scene
	var boss: Foreman = tree.get_first_node_in_group("boss")
	var player := tree.get_first_node_in_group("player") as Player
	await _shot("f1_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 500
	level.add_child(_cam)
	await _view(Vector3(14, 16, 16), Vector3(0, 2, -3), "f2_overview")
	await _view(Vector3(5, 4, 3), Vector3(0, 6, -9), "f3_foreman")
	# A crate on the anvil, the hammer winding up over it.
	player.teleport(Transform3D(Basis(), Vector3(3.5, 0.1, -1.0)))
	var c := boss.crate()
	while c == null:
		await _wait(5)
		c = boss.crate()
	c.global_position = boss.to_global(Foreman.ANVIL) + Vector3(0, 0.05, 0.6)
	c.rewindable.clear_history()
	while boss._state != Foreman.Hammer.WINDUP:
		await _wait(1)
	await _wait(40)
	_cam.global_position = Vector3(7, 3.5, 2)
	_cam.look_at(Vector3(0, 2.5, -4.7))
	_cam.current = true
	await _wait(2)
	await _shot("f4_windup")
	while boss._state != Foreman.Hammer.HOLD:
		await _wait(1)
	await _wait(4)
	await _shot("f5_crushed")
	_cam.current = false
	await _wait(2)
	await _shot("f5b_crushed_player_view")
	_cam.current = true
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	while boss.hits == 0:
		await _wait(1)
	Input.action_release("rewind")
	await _wait(3)
	await _shot("f6_hit")
	await _wait(60)
	await _view(Vector3(7, 3.5, 2), Vector3(0, 4, -4.7), "f6b_cracked")
	# The last phase: two gold sweepers (Tick out of their way).
	player.teleport(Transform3D(Basis(), Vector3(-10, 0.1, 8.5)))
	await _wait(10)     # let physics catch up with the teleport first
	boss.hits = 2
	boss._apply_phase()
	await _wait(40)
	await _view(Vector3(-14, 14, 14), Vector3(0, 0, 0), "f7_sweepers")
	# The defeat.
	boss._defeat()
	while not player.locked:          # the fall has its own camera
		await _wait(1)
	for k in 9:
		await _shot("f8_fall_%d" % k)
		await _wait(20)
	while not boss.is_finished:
		await _wait(10)
	await _wait(30)
	await _view(Vector3(8, 7, 12), Vector3(-3, 2, -2), "f9_defeated")
	tree.quit()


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
