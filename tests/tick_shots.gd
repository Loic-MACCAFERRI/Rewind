extends Node
## Puts Tick through every animation state in the test room and saves a
## screenshot of each, plus a few measured numbers. Needs a window:
##   Godot --path . res://tests/tick_shots.tscn -- <output folder>

const TEST_ROOM := preload("res://levels/test_room.tscn")

var _out := "user://tick_shots"
var player: Player


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	add_child(TEST_ROOM.instantiate())
	await _frames(10)
	player = get_tree().get_first_node_in_group("player")
	var anim := player.animator
	player.third_person_distance = 2.4
	player.teleport(Transform3D(Basis(), Vector3(0, 0, 6)))
	player.cam_yaw.rotation.y = PI          # look at Tick's face
	player.cam_pitch.rotation.x = deg_to_rad(-8)
	await _frames(90)
	await _shot("01_idle_front")

	# Run to the camera's right: Tick turns sideways, we see the stride.
	Input.action_press("move_right")
	await _frames(24)
	await _shot("02_run_side")
	Input.action_press("jump")
	await _frames(6)
	await _shot("03_jump_up")
	var min_sq := 9.0
	var max_sq := 0.0
	for i in 60:
		await _frames(1)
		min_sq = minf(min_sq, anim._squash)
		max_sq = maxf(max_sq, anim._squash)
		if i == 30:
			await _shot("04_fall")
	Input.action_release("jump")
	Input.action_release("move_right")
	print("squash range during jump+landing: %.2f .. %.2f" % [min_sq, max_sq])
	await _frames(40)

	# Low meter: orange blink.
	player.cam_yaw.rotation.y = player.body_pivot.rotation.y + PI
	TimeManager.meter = TimeManager.METER_MAX * 0.15
	await _frames(20)
	await _shot("05_low_meter")

	# Rewind: brighter glow, hands spin backwards.
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("move_forward")
	await _frames(40)
	Input.action_release("move_forward")
	Input.action_press("rewind")
	await _frames(20)
	await _shot("06_rewinding")
	Input.action_release("rewind")
	await _frames(30)

	# Death: parts fly apart. Then a rewind reassembles them.
	player.cam_yaw.rotation.y = player.body_pivot.rotation.y + PI
	await _frames(60)
	player.die()
	await _frames(35)
	await _shot("07_death")
	Input.action_press("rewind")
	await _frames(8)
	await _shot("08_reassembling")
	await _frames(25)
	Input.action_release("rewind")
	await _frames(10)
	await _shot("09_reassembled")
	print("alive again: ", not player.dead)

	# First person: only the right arm, wrist gauge in view.
	player.toggle_view()
	player.cam_pitch.rotation.x = deg_to_rad(-12)
	await _frames(40)
	await _shot("10_first_person")
	Input.action_press("move_forward")
	await _frames(20)
	Input.action_press("rewind")
	await _frames(15)
	await _shot("11_first_person_rewind")
	Input.action_release("rewind")
	Input.action_release("move_forward")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	print("saved ", shot_name)
