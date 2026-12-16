extends Node
## Screenshots of The Echo: the arena, the Echo, a shade, the light, each phase
## and the dawn. Needs a window:
##   Godot --path . res://tests/echo_shots.tscn -- <output folder> [fr]

var _out := "user://echo_shots"
var _cam: Camera3D


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		TranslationServer.set_locale(args[1])
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	GameState.start_level(35)
	await _wait(60)
	var level := tree.current_scene
	var boss: Echo = tree.get_first_node_in_group("boss")
	var p := tree.get_first_node_in_group("player") as Player
	await _shot("e01_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 500
	level.add_child(_cam)
	await _view(Vector3(11, 12, 15), Vector3(0, 0, 0), "e02_overview")
	_cam.current = false
	# Run in a wide circle: the Echo appears and follows.
	for leg in [["move_left", 40], ["move_forward", 70], ["move_right", 60], ["move_back", 35]]:
		Input.action_press(leg[0])
		await _wait(leg[1])
		Input.action_release(leg[0])
	await _shot("e03_echo_player_view")
	var g := boss.ghosts[0]
	await _view(g.global_position + Vector3(1.4, 1.5, 2.6), g.global_position + Vector3(0, 0.7, 0), "e04_echo")
	await _view(Vector3(9, 8, 12), Vector3(0, 0, 1), "e05_trail")
	TimeManager.meter = 3.0
	Input.action_press("rewind")
	await _wait(50)
	Input.action_release("rewind")
	await _wait(20)
	await _view(Vector3(9, 8, 12), Vector3(0, 0, 1), "e06_shade")
	_cam.current = false
	for n in 3:
		await _wait(20)
		await _shot("e07_phase%d" % (n + 1))
		await _view(Vector3(9, 8, 13), Vector3(0, 0, 0), "e08_phase%d" % (n + 1))
		# Put Tick's past on the rings by hand, and the light on.
		p.teleport(Transform3D(Basis(), boss.phase().button + Vector3(1.6, 0.05, 1.5)))
		boss._calm = 0.0
		boss._awake = true
		boss._track.clear()
		var m := EchoGhost.moment_of(p)
		for i in 320:
			var past := m.duplicate()
			past.at = boss.phase().rings[0 if i < 110 or boss.phase().rings.size() == 1 else 1]
			boss._track.append(past)
		boss.light = Echo.Light.FUSE
		boss._light_t = 0.3
		await _wait(24)
		await _shot("e09_light%d" % (n + 1))
		while boss.hits == n:
			await _wait(1)
		_cam.current = false
	while not p.locked:
		await _wait(1)
	for k in 14:
		await _shot("e10_end%02d" % k)
		await _wait(34)
	while not boss.is_finished:
		await _wait(1)
	await _shot("e11_exit")
	GameState.goto_map()
	await _wait(120)
	await _shot("e12_map")
	tree.quit()


func _view(from: Vector3, to: Vector3, shot: String) -> void:
	_cam.global_position = from
	_cam.look_at(to)
	_cam.current = true
	await _wait(2)
	await _shot(shot)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot + ".png"))
