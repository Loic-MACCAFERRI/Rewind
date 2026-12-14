extends Node
## Screenshots of The Night Warden: the courtyard, the Warden and its beam,
## Tick hidden behind a pillar, Tick spotted, carrying a crystal, a hit, and
## the defeat. Needs a window:
##   Godot --path . res://tests/warden_shots.tscn -- <output folder>

var _out := "user://warden_shots"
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
	GameState.start_level(32)
	await _wait(40)
	var level := tree.current_scene
	var boss: NightWarden = tree.get_first_node_in_group("boss")
	var player := tree.get_first_node_in_group("player") as Player
	await _shot("w1_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 500
	level.add_child(_cam)
	await _wait(120)
	await _view(Vector3(0, 26, 24), Vector3(0, 0, 0), "w2_overview")
	await _view(Vector3(6, 3, 8), Vector3(0, 6, 0), "w3_warden")
	# Tick in the open, as the beam comes round: spotted.
	_cam.current = false
	boss.calm = true                       # hold the beam still while we place things
	boss._angle = PI / 2.0 - 0.15          # pointing at the entrance side
	boss._aim()
	player.teleport(Transform3D(Basis(), Vector3(2.0, 0.1, 9.5)))
	boss.calm = false
	var t := 0
	while boss.spotted < 0.6 and t < 120:
		boss._angle = PI / 2.0 * 0.0 + atan2(player.global_position.z, player.global_position.x)
		boss._aim()
		await tree.physics_frame
		t += 1
	await _shot("w4_spotted")
	# Carrying a crystal, seen from behind.
	boss.spotted = 0.0
	boss._angle = -PI / 2.0
	boss._aim()
	var k := boss.target() if boss.target() >= 0 else 1
	boss._target = k
	player.teleport(Transform3D(Basis(), boss.crystal_position(k) + Vector3(0, 0.1, 0)))
	await _wait(20)
	await _shot("w5_carrying")
	# The last phase: two beams, from above.
	boss.hits = 2
	await _wait(20)
	_cam.current = true
	await _view(Vector3(-16, 18, 16), Vector3(0, 2, 0), "w6_two_beams")
	# The defeat: deliver the last crystal.
	_cam.current = false
	boss._used = [true, true, false]
	boss._carrying = 2
	boss._set_carrying(2)
	# Just outside its reach first, so the rewind has some frames of Tick
	# carrying the crystal to go back to.
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, 4.0)))
	await _wait(15)
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, 2.6)))
	# The swallow's own half-second shot, early and late.
	await _wait(10)
	await _shot("w7a_swallow")
	await _wait(14)
	await _shot("w7b_swallow")
	await _wait(10)
	_cam.current = true
	_cam.global_position = Vector3(7, 5, 10)
	_cam.look_at(Vector3(0, 5, 0))
	await _wait(30)
	await _shot("w7_swallowed")           # its lantern glows with the stolen light
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	while boss.hits < 3:
		await _wait(1)
	Input.action_release("rewind")
	await _wait(6)
	await _shot("w7_last_hit")
	while not boss.is_finished:
		await _wait(10)
	await _wait(40)
	await _view(Vector3(6, 6, 14), Vector3(0, 2, 0), "w8_defeated")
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
