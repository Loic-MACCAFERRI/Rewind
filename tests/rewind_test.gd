extends Node
## Automated smoke test for the rewind system. Run it from the command line:
##   Godot --headless --path . res://tests/rewind_test.tscn
## It loads the test room, simulates input, and prints PASS/FAIL lines.

const TEST_ROOM := preload("res://levels/test_room.tscn")

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	var level := TEST_ROOM.instantiate()
	add_child(level)
	await _frames(10)
	var player: Player = get_tree().get_first_node_in_group("player")

	# 1. Player moves, then rewinds back to where they started.
	var p0 := player.global_position
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	var p1 := player.global_position
	_check("player moved forward", p1.distance_to(p0) > 3.0, "moved %.2f" % p1.distance_to(p0))
	var yaw_before := player.cam_yaw.rotation.y
	player.cam_yaw.rotation.y += 1.0    # simulate mouse look DURING the rewind
	Input.action_press("rewind")
	await _frames(62)
	Input.action_release("rewind")
	await _frames(1)
	var p2 := player.global_position
	_check("player rewound to start", p2.distance_to(p0) < 0.5, "dist %.2f" % p2.distance_to(p0))
	_check("camera look not rewound", is_equal_approx(player.cam_yaw.rotation.y, yaw_before + 1.0))
	_check("meter drained", TimeManager.meter < TimeManager.METER_MAX - 0.9, "meter %.2f" % TimeManager.meter)
	_check("rewind stopped", not TimeManager.is_rewinding)

	# 2. Blue box rewinds, gold box doesn't.
	var boxes := get_tree().get_nodes_in_group("presses_plates").filter(func(n): return n is PushableBox)
	var blue: PushableBox
	var gold: PushableBox
	for b in boxes:
		if b.rewindable.time_immune:
			gold = b
		else:
			blue = b
	var blue0 := blue.global_position
	var gold0 := gold.global_position
	for i in 30:
		blue.global_position.z -= 0.05
		gold.global_position.z -= 0.05
		await _frames(1)
	await _wait_meter()
	Input.action_press("rewind")
	await _frames(32)
	Input.action_release("rewind")
	await _frames(1)
	_check("blue box rewound", blue.global_position.distance_to(blue0) < 0.1,
			"dist %.2f" % blue.global_position.distance_to(blue0))
	_check("gold box stayed", gold.global_position.distance_to(gold0) > 1.3,
			"dist %.2f" % gold.global_position.distance_to(gold0))

	# 3. Crumbling platform falls, rewind rebuilds it.
	await _frames(TimeManager.MAX_FRAMES)  # let history fill up again
	var crumble: CrumblingPlatform = get_tree().root.find_children("*", "CrumblingPlatform", true, false)[0]
	player.teleport(Transform3D(Basis(), crumble.global_position + Vector3(0, 0.3, 0)))
	await _frames(70)
	_check("crumble fell", crumble.state == CrumblingPlatform.State.FALLEN, "state %d" % crumble.state)
	await _wait_meter()
	Input.action_press("rewind")
	await _frames(80)
	Input.action_release("rewind")
	await _frames(1)
	_check("crumble rebuilt", crumble.state == CrumblingPlatform.State.SOLID,
			"state %d frames=%d" % [crumble.state, TimeManager.frames_available])

	# 4. Death freezes the world; rewinding revives.
	player.teleport(Transform3D(Basis(), Vector3(0, 0, 6)))
	await _frames(30)
	await _wait_meter()
	player.die()
	await _frames(5)
	_check("death freezes world", TimeManager.is_frozen and player.dead)
	Input.action_press("rewind")
	await _frames(3)
	Input.action_release("rewind")
	_check("rewind revives", not player.dead and not TimeManager.is_frozen)
	_check("robot parts reassembled", not player.animator._exploded and not player.animator._nodes[0].top_level)
	await _frames(1)
	_check("rewind stops on release, even after a revive", not TimeManager.is_rewinding,
			"rewinding=%s frames=%d meter=%.2f" % [TimeManager.is_rewinding,
			TimeManager.frames_available, TimeManager.meter])

	# 5. Running out kicks you out of the rewind and locks it for a second.
	Input.action_press("move_forward")
	await _frames(120)                       # build up history
	Input.action_release("move_forward")
	TimeManager.meter = 0.5                  # only half a second of fuel left
	Input.action_press("rewind")
	await _frames(40)                        # 30 frames empty the meter
	_check("forced out when meter empties", not TimeManager.is_rewinding and TimeManager.is_locked(),
			"rewinding=%s cooldown=%.2f" % [TimeManager.is_rewinding, TimeManager.cooldown])
	var sneaked := 0
	for i in 90:                             # keep holding for 1.5 s: must stay out
		await _frames(1)
		if TimeManager.is_rewinding:
			sneaked += 1
	_check("holding the key does not re-enter", sneaked == 0, "rewound %d frames" % sneaked)
	Input.action_release("rewind")
	await _frames(2)
	_check("unlocked after cooldown and release", not TimeManager.is_locked())
	Input.action_press("rewind")
	await _frames(3)
	_check("can rewind again", TimeManager.is_rewinding)
	Input.action_release("rewind")
	await _frames(2)

	# 6. Shift let go, with a late "still held" repeat arriving after the release
	# in the same frame, as Godot does on Windows (see autoload/shift_guard.gd).
	TimeManager.meter = TimeManager.METER_MAX
	await get_tree().process_frame
	_shift(true)
	await _frames(5)
	_check("Shift rewinds", TimeManager.is_rewinding)
	await get_tree().process_frame
	_shift(false)
	_shift(true, true)
	await _frames(5)
	_check("a late repeat of Shift doesn't keep the rewind going", not TimeManager.is_rewinding)
	_shift(true)                             # a real new press still works
	await _frames(5)
	_check("Shift rewinds again after that", TimeManager.is_rewinding)
	await get_tree().process_frame
	_shift(false)
	await _frames(5)
	_check("and stops when let go", not TimeManager.is_rewinding)

	print("REWIND TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


## A Shift key event, as Windows sends it (`echo`: a repeat while it's held).
func _shift(pressed: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SHIFT
	e.physical_keycode = KEY_SHIFT
	e.pressed = pressed
	e.echo = echo
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _wait_meter() -> void:
	# Cheat for testing: refill the meter instead of waiting.
	TimeManager.meter = TimeManager.METER_MAX
