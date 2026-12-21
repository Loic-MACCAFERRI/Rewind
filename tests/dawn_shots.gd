extends Node
## Screenshots of the end of the game: the Keeper of Dawn's fight (World 7),
## the fake ending after the Echo, and the true ending. Needs a window:
##   Godot --path . res://tests/dawn_shots.tscn -- <output folder> [en|fr] [fight|fake|true] [seconds,seconds,...]
## (The last argument: moments of the ending to shoot, instead of the usual ones.)

const KEEPER := 36

var _out := "user://dawn_shots"
var _only := ""
var _cam: Camera3D


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1 and args[1] != "en":
		TranslationServer.set_locale(args[1])
	if args.size() > 2:
		_only = args[2]
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	if _only in ["", "fight"]:
		await _fight()
	if _only in ["", "fake"]:
		await _ending("fake", [1.0, 4.0, 9.0, 17.0, 21.5, 24.5, 27.5, 31.0, 38.0, 40.6, 41.2])
	if _only in ["", "true"]:
		await _ending("true", [2.0, 4.2, 5.5, 7.5, 10.0, 12.5, 14.5, 16.5, 22.0, 28.0, 35.5, 37.5, 41.0, 46.0, 52.0, 60.0, 80.0])
	get_tree().quit()


func _fight() -> void:
	var tree := get_tree()
	GameState.start_level(KEEPER)
	await _wait(60)
	var level := tree.current_scene
	var boss: KeeperOfDawn = tree.get_first_node_in_group("boss")
	var p := tree.get_first_node_in_group("player") as Player
	await _shot("k01_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 800
	level.add_child(_cam)
	await _view(Vector3(12, 11, 15), Vector3(0, 0, 0), "k02_overview")
	await _view(Vector3(3, 2.5, 6), Vector3(0, 2.6, 0), "k03_keeper")
	var key := boss.active_key()
	await _view(key.global_position + Vector3(3.5, 2.5, 3.5), key.global_position + Vector3(0, 1, 0), "k04_key")
	_cam.current = false
	# Half-wind the first key, then let a hand drag Tick back.
	p.teleport(Transform3D(Basis(), key.global_position + Vector3(0, 0.05, 0)))
	await _wait(70)
	await _shot("k05_winding")
	await _view(Vector3(-2, 7, 9), key.global_position, "k06_winding_above")
	_cam.current = false
	for n in 2:
		boss._hit(boss.active_key())
		await _wait(35)
		await _view(Vector3(12, 11, 15), Vector3(0, 0, 0), "k07_phase%d" % (n + 2))
		_cam.current = false
	await _wait(200)
	await _view(Vector3(12, 11, 15), Vector3(0, 0, 0), "k08_waves")
	_cam.current = false
	boss._hit(boss.active_key())
	await _wait(60)
	await _shot("k09_dawn_a")
	await _wait(240)
	await _shot("k10_dawn_b")
	await _wait(400)
	await _shot("k11_dawn_c")
	await _wait(300)
	await _shot("k12_exit")


func _ending(kind: String, times: Array) -> void:
	GameState.play_ending(kind)
	if OS.get_cmdline_user_args().size() > 3:
		times = Array(OS.get_cmdline_user_args()[3].split_floats(","))
	var t0 := Time.get_ticks_msec()
	for i in times.size():
		while (Time.get_ticks_msec() - t0) / 1000.0 < float(times[i]):
			await get_tree().process_frame
		await _shot("%s_%02d" % [kind, i + 1])


func _view(at: Vector3, look: Vector3, shot: String) -> void:
	_cam.current = true
	_cam.global_position = at
	_cam.look_at(look)
	await _shot(shot)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot + ".png"))
