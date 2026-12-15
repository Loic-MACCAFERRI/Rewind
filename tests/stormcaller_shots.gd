extends Node
## Screenshots of The Stormcaller: the arena, the Stormcaller, the lightning,
## the shard, being thrown off, the hit, the third climb and the end. Needs a
## window:
##   Godot --path . res://tests/stormcaller_shots.tscn -- <output folder> [fr]

var _out := "user://stormcaller_shots"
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
	GameState.start_level(34)
	await _wait(80)
	var level := tree.current_scene
	var boss: Stormcaller = tree.get_first_node_in_group("boss")
	var p := tree.get_first_node_in_group("player") as Player
	await _shot("s01_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 500
	level.add_child(_cam)
	await _view(Vector3(16, 13, 17), Vector3(0, 3, -3), "s02_overview")
	var at := boss._body.global_position
	await _view(at + boss._body.global_basis.z * 11 + Vector3(2, 0, 0), at + Vector3(0, 0.8, 0), "s03_stormcaller")
	# The lightning: the ring, then the bolt.
	while boss._bolts.is_empty() or boss._bolts[0].left > 0.4:
		await _wait(1)
	_cam.global_position = Vector3(6, 4, 13)
	_cam.look_at(Vector3(0, 1.5, 5))
	_cam.current = true
	await _wait(1)
	await _shot("s04_ring")
	p.teleport(Transform3D(Basis(), Vector3(-3, 0.1, 5)))
	while not boss._bolts.is_empty():
		await _wait(1)
	await _shot("s05_bolt")
	for n in 3:
		boss._volley = 999.0
		while not boss.shard_ready():
			await _wait(1)
		p.teleport(Transform3D(Basis(), Vector3(4, 0.1, 5)))
		await _wait(5)
		await _view(Vector3(13, 10, 14), Vector3(-1, 4, -2), "s06_climb%d" % (n + 1))
		p.teleport(Transform3D(Basis(), boss.shard_spot() + Vector3(0, -0.8, 0)))
		p.rewindable.clear_history()
		_cam.current = false
		while boss._mood != Stormcaller.Mood.HOLD:
			await _wait(1)
		await _wait(25)
		await _shot("s07_thrown%d" % (n + 1))
		await _view(boss.shard_spot() + Vector3(2, 1.5, 12), boss.shard_spot() + Vector3(-1, 0, 0), "s08_hold%d" % (n + 1))
		TimeManager.meter = TimeManager.METER_MAX
		Input.action_press("rewind")
		while boss.hits == n:
			await _wait(1)
		await _wait(2)
		await _shot("s09_hit%d" % (n + 1))
		Input.action_release("rewind")
		_cam.current = false
		await _wait(5)
	while not p.locked:
		await _wait(1)
	for k in 13:
		await _shot("s10_end%02d" % k)
		await _wait(28)
	while not boss.is_finished:
		await _wait(1)
	await _shot("s11_exit")
	GameState.goto_map()
	await _wait(120)
	await _shot("s12_map")
	tree.quit()


func _view(from: Vector3, to: Vector3, shot: String) -> void:
	_cam.global_position = from
	_cam.look_at(to)
	_cam.current = true
	await _wait(3)
	await _shot(shot)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot + ".png"))
