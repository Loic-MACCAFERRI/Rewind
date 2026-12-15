extends Node
## Test for game controller support (Settings._add_pad_controls):
##   - every action has its controller buttons and sticks
##   - pressing a pad button switches the on-screen keys to the pad's names
##     ("hold RT"), and a key press switches them back ("hold Shift")
##   - in a level: the left stick walks, A jumps, the right stick turns the
##     camera, RT rewinds
## The controller is pretend: InputEventJoypad... events sent with
## Input.parse_input_event, as if a real one had been pressed.
##   Godot --headless --path . res://tests/pad_test.tscn

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	# Keep this test node alive across scene changes: hand "current scene"
	# to a dummy node, which change_scene_to_file() will free instead of us.
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# --- The actions know the controller ---
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "rewind",
			"sneak", "toggle_view", "respawn", "pause", "look_left", "look_right", "look_up", "look_down"]:
		var has_pad := false
		for e in InputMap.action_get_events(action):
			has_pad = has_pad or e is InputEventJoypadButton or e is InputEventJoypadMotion
		_check("%s works on a controller" % action, has_pad)

	# --- A level, to play with the pad ---
	GameState.start_level(1)
	var player: Player = null
	var until := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until:
		await tree.process_frame
		player = tree.get_first_node_in_group("player") as Player
		if player and not player.locked and player.is_on_floor():
			break
	_check("a level starts with Tick on the ground", player != null and player.is_on_floor())
	if player == null:
		_finish()
		return
	await _frames(10)

	# --- The keys shown follow the device in use ---
	_key(KEY_W)
	await _frames(2)                 # sent input is handled on the next frame
	_check("keyboard first: rewind shows Shift", UIStyle.key_for("rewind") == "Shift", UIStyle.key_for("rewind"))
	_button(JOY_BUTTON_X, true)
	_button(JOY_BUTTON_X, false)
	await _frames(2)
	_check("a pad button switches to the controller", Settings.using_pad)
	_check("rewind shows RT", UIStyle.key_for("rewind") == "RT", UIStyle.key_for("rewind"))
	_check("jump shows A", UIStyle.key_for("jump") == "A")
	_check("moving shows the left stick", UIStyle.move_keys() == "Left stick")
	_check("the HUD shows hold RT", _hud_has("hold RT"))
	_key(KEY_W)
	await _frames(2)
	_check("a key switches back to the keyboard", not Settings.using_pad)
	_check("the HUD shows hold Shift again", _hud_has("hold Shift"))

	# --- Left stick walks ---
	var start := player.global_position
	_stick(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(30)
	_stick(JOY_AXIS_LEFT_Y, 0.0)
	var walked := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	_check("the left stick walks", walked > 1.0, "%.2f m" % walked)
	await _frames(20)

	# --- A jumps ---
	_button(JOY_BUTTON_A, true)
	var rose := false
	for i in 20:
		await tree.physics_frame
		rose = rose or player.velocity.y > 1.0
	_button(JOY_BUTTON_A, false)
	_check("A jumps", rose)
	await _frames(60)

	# --- Right stick turns the camera ---
	var yaw := player.cam_yaw.rotation.y
	var pitch := player.cam_pitch.rotation.x
	_stick(JOY_AXIS_RIGHT_X, 1.0)
	_stick(JOY_AXIS_RIGHT_Y, 1.0)
	await _frames(20)
	_stick(JOY_AXIS_RIGHT_X, 0.0)
	_stick(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(2)
	_check("the right stick turns the camera", absf(player.cam_yaw.rotation.y - yaw) > 0.2,
			"%.2f rad" % (player.cam_yaw.rotation.y - yaw))
	_check("and tilts it", not is_equal_approx(player.cam_pitch.rotation.x, pitch))
	var still := player.cam_yaw.rotation.y
	await _frames(10)
	_check("let go, it stops", is_equal_approx(player.cam_yaw.rotation.y, still))

	# --- RT rewinds ---
	_stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var rewound := false
	for i in 30:
		await tree.process_frame
		rewound = rewound or TimeManager.is_rewinding
	_stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check("RT rewinds", rewound)
	await _frames(10)
	_check("let go of RT, it stops rewinding", not TimeManager.is_rewinding)

	_finish()


func _finish() -> void:
	print("PAD TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


# A pretend controller (device 0) and keyboard.
func _button(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


func _stick(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)


## Is this text on a keycap of the HUD?
func _hud_has(text: String) -> bool:
	for k in get_tree().root.find_children("*", "UIKeycap", true, false):
		for l in k.find_children("*", "Label", true, false):
			if (l as Label).text == text:
				return true
	return false


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
