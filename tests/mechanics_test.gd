extends Node
## Test for the worlds 4-6 mechanics, each in the level that introduces it:
## conveyors (player and boxes), sweepers, bounce pads, phase blocks and clock
## switches, and how each one behaves when you rewind. Also debug fly mode.
##   Godot --headless --path . res://tests/mechanics_test.tscn

var _fails := 0
var _level: Node
var player: Player


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	# --- Conveyor carries the player ---
	await _load("res://levels/level_16.tscn")
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, -6)))
	await _frames(40)
	var z0 := player.global_position.z
	await _frames(30)
	_check("belt carries you along", player.global_position.z < z0 - 1.2,
			"moved %.2f" % (z0 - player.global_position.z))
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, -28)))
	await _frames(40)
	_check("sideways belt pushes left", player.global_position.x < -1.0, "x %.2f" % player.global_position.x)

	# --- Conveyors carry boxes onto plates ---
	await _load("res://levels/level_18.tscn")
	var boxes := _level.find_children("*", "PushableBox", true, false)
	(boxes[0] as Node3D).global_position = Vector3(-3, 0.6, -9)
	(boxes[1] as Node3D).global_position = Vector3(-0.8, 0.6, -31)
	await _frames(300)
	var plate1: PressurePlate = _level.find_child("Plate1", true, false)
	var plate2: PressurePlate = _level.find_child("Plate2", true, false)
	_check("belt delivers box to plate", plate1.is_pressed, "box at %s" % (boxes[0] as Node3D).global_position)
	_check("sideways belt delivers box", plate2.is_pressed, "box at %s" % (boxes[1] as Node3D).global_position)

	# --- Sweeper kills, rewind turns it back ---
	await _load("res://levels/level_17.tscn")
	var spinner: Spinner = _level.find_children("*", "Spinner", true, false)[0]
	player.teleport(Transform3D(Basis(), Vector3(-2.0, 0.1, -11)))   # the bar arrives after ~2 s
	var died := false
	for i in 300:
		await _frames(1)
		if player.dead:
			died = true
			break
	_check("sweeper bar kills", died)
	var t_dead := spinner.t
	Input.action_press("rewind")
	await _frames(40)
	Input.action_release("rewind")
	await _frames(1)
	_check("rewind turns the sweeper back", spinner.t < t_dead - 0.5 and not player.dead,
			"t %.2f -> %.2f" % [t_dead, spinner.t])

	# --- Gold sweeper keeps turning while you rewind ---
	await _load("res://levels/level_20.tscn")
	var gold: Spinner = _level.find_children("*", "Spinner", true, false).filter(
			func(s): return s.rewindable.time_immune)[0]
	await _frames(60)
	var g0 := gold.t
	Input.action_press("rewind")
	await _frames(30)
	Input.action_release("rewind")
	_check("gold sweeper ignores rewind", gold.t > g0 + 0.4, "t %.2f -> %.2f" % [g0, gold.t])

	# --- Bounce pad ---
	await _load("res://levels/level_21.tscn")
	player.teleport(Transform3D(Basis(), Vector3(0, 0.6, -9)))
	var peak := 0.0
	for i in 90:
		await _frames(1)
		peak = maxf(peak, player.global_position.y)
	_check("bounce pad throws you ~5 m up", peak > 4.3, "peak %.2f" % peak)

	# --- Phase block vanishes, rewind brings it back ---
	await _load("res://levels/level_22.tscn")
	var block: PhaseBlock = _level.find_children("*", "PhaseBlock", true, false)[0]
	block.t = 0.0
	player.teleport(Transform3D(Basis(), block.global_position + Vector3(0, 0.4, 0)))
	await _frames(170)      # on for 2.5 s
	_check("phase block vanished", not block.solid)
	await _frames(30)
	_check("player fell through", player.global_position.y < -1.0, "y %.2f" % player.global_position.y)
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	await _frames(60)
	Input.action_release("rewind")
	await _frames(2)
	_check("rewind brings the block back", block.solid and player.global_position.y > -0.3,
			"solid %s y %.2f" % [block.solid, player.global_position.y])

	# --- Clock switch opens its door for a while ---
	await _load("res://levels/level_26.tscn")
	var sw: TimedSwitch = _level.find_child("Switch1", true, false)
	var door: Door = _level.find_child("Door1", true, false)
	player.teleport(Transform3D(Basis(), sw.global_position + Vector3(0, 0.2, 0)))
	await _frames(20)
	player.teleport(Transform3D(Basis(), Vector3(-3, 0.1, -6)))
	await _frames(60)
	_check("switch counts down after you step off", sw.is_pressed and sw.remaining < 3.5 and sw.remaining > 2.0,
			"remaining %.2f" % sw.remaining)
	_check("door opens", door.open_amount > 0.9)
	await _frames(240)
	_check("switch runs out", not sw.is_pressed)
	await _frames(60)
	_check("door closes again", door.open_amount < 0.1)

	# --- Debug fly mode (F4): flies, passes through walls, can't die, isn't saved ---
	await _load("res://levels/level_17.tscn")
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, -3)))
	await _frames(10)
	player.set_flying(true, false)
	_check("fly mode: walls don't stop you", player.collision_mask == 0)
	var y0 := player.global_position.y
	Input.action_press("jump")
	await _frames(40)
	Input.action_release("jump")
	_check("fly mode: Space flies up", player.global_position.y > y0 + 3.0, "rose %.2f" % (player.global_position.y - y0))
	await _frames(20)
	var y1 := player.global_position.y
	await _frames(30)
	_check("fly mode: no gravity", absf(player.global_position.y - y1) < 0.05, "drift %.3f" % (player.global_position.y - y1))
	var ctrl := InputEventKey.new()
	ctrl.physical_keycode = KEY_CTRL
	ctrl.pressed = true
	Input.parse_input_event(ctrl)
	await _frames(60)
	_check("fly mode: Ctrl flies down through the floor", player.global_position.y < -1.0, "y %.2f" % player.global_position.y)
	ctrl.pressed = false
	Input.parse_input_event(ctrl)
	player.teleport(Transform3D(Basis(), Vector3(0, GameState.kill_y - 5.0, -3)))
	await _frames(10)
	player.die()
	await _frames(2)
	_check("fly mode: nothing kills you", not player.dead)
	player.teleport(Transform3D(Basis(), Vector3(0, 3.0, -3)))
	player.set_flying(false, false)
	_check("fly mode off: walls are solid again", player.collision_mask != 0)
	await _frames(30)
	_check("fly mode off: you fall again", player.global_position.y < 2.0, "y %.2f" % player.global_position.y)
	var had_best := GameState.best_times.has(GameState.current_level)
	GameState.complete_level()
	_check("a flown run saves no best time", GameState.current_level >= 0 and GameState.flew_this_run
			and GameState.best_times.has(GameState.current_level) == had_best)
	GameState.debug_fly = false

	print("MECHANICS TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


func _load(path: String) -> void:
	if _level:
		_level.queue_free()
		await _frames(2)
	TimeManager.meter = TimeManager.METER_MAX
	_level = load(path).instantiate()
	add_child(_level)
	await _frames(10)
	player = _level.find_children("*", "Player", true, false)[0]


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
