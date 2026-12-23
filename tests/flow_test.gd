extends Node
## Game-flow smoke test: jump distance, level complete, checkpoint respawn.
##   Godot --headless --path . res://tests/flow_test.tscn

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	# Run on the next frame so we can change scenes freely.
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	# Keep this test node alive across scene changes: hand "current scene"
	# to a dummy node, which change_scene_to_file() will free instead of us.
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# --- jump distance (full-speed running jump, holding Space) ---
	GameState.start_level(0)
	await _frames(10)
	var player: Player = tree.get_first_node_in_group("player")
	player.teleport(Transform3D(Basis(), Vector3(0, 0, 1)))
	Input.action_press("move_forward")
	await _frames(25)
	var takeoff := player.global_position
	Input.action_press("jump")
	await _frames(3)
	var air_frames := 0
	var peak := 0.0
	while not player.is_on_floor() and air_frames < 200:
		peak = maxf(peak, player.global_position.y - takeoff.y)
		air_frames += 1
		await _frames(1)
	Input.action_release("jump")
	Input.action_release("move_forward")
	var dist := Vector2(player.global_position.x - takeoff.x, player.global_position.z - takeoff.z).length()
	print("INFO  running jump: %.2f m long, %.2f m high, %.2f s" % [dist, peak, (air_frames + 3) / 60.0])
	_check("jump covers 4.5 m gaps", dist > 4.5)
	_check("jump reaches 2 m ledges", peak > 2.0)

	# --- level complete ---
	var goal: GoalPortal = tree.root.find_children("*", "GoalPortal", true, false)[0]
	var completed := [false]
	GameState.level_completed.connect(func(_t, _b, _n): completed[0] = true, CONNECT_ONE_SHOT)
	var base := goal.get_node_or_null("BaseBody") as StaticBody3D
	_check("the exit's base is solid", base != null and base.collision_layer == 1)
	player.teleport(goal.global_transform)
	await _frames(10)
	_check("touching portal completes level", completed[0])
	_check("timer stopped", not GameState.timer_running)
	_check("the exit animation holds Tick", player.locked and not player.is_physics_processing())
	_check("no complete screen during the exit animation", not tree.paused)
	await _frames(90)
	_check("Tick has gone through the ring", player.body_pivot.scale.x < 0.1)
	await _frames(40)
	_check("game paused on complete screen", tree.paused)

	# --- checkpoint respawn ---
	GameState.start_level(1)
	await _frames(10)
	player = tree.get_first_node_in_group("player")
	var cp: Checkpoint = null
	for c in tree.get_nodes_in_group("checkpoint"):
		if c.index == 1:
			cp = c
	player.teleport(cp.global_transform)
	await _frames(5)
	_check("checkpoint activated", GameState.checkpoint_index == 1)
	var t_before := GameState.run_time
	var cp_pos := cp.global_position   # cp itself is freed by the reload
	player.die()
	await _frames(int((TimeManager.DEATH_WAIT + 0.5) * 60))
	player = tree.get_first_node_in_group("player")
	_check("respawned at checkpoint", player.global_position.distance_to(cp_pos) < 0.5,
			"dist %.2f" % player.global_position.distance_to(cp_pos))
	_check("timer kept running", GameState.run_time > t_before)
	_check("alive after respawn", not player.dead and not TimeManager.is_frozen)

	# --- R = back to the last checkpoint, U = restart the level ---
	player.teleport(Transform3D(Basis(), cp_pos + Vector3(0, 0, -6)))
	await _frames(5)
	t_before = GameState.run_time
	_press("respawn")
	await _frames(10)
	player = tree.get_first_node_in_group("player")
	_check("R goes back to the checkpoint", player.global_position.distance_to(cp_pos) < 0.5
			and GameState.checkpoint_index == 1 and GameState.run_time >= t_before,
			"dist %.2f cp %d" % [player.global_position.distance_to(cp_pos), GameState.checkpoint_index])
	_press("restart")
	await _frames(10)
	player = tree.get_first_node_in_group("player")
	_check("U restarts the level", GameState.checkpoint_index < 0 and GameState.run_time < 1.0
			and player.global_position.distance_to(cp_pos) > 2.0,
			"cp %d time %.2f" % [GameState.checkpoint_index, GameState.run_time])

	# --- Settings > Clear save: needs two presses ---
	GameState.best_times = {0: 50.0, 1: 60.0}
	GameState.unlocked = 3
	var page := SettingsMenu.new()
	tree.root.add_child(page)
	await _frames(2)
	page._on_clear_pressed()
	_check("first press only asks again", GameState.best_times.size() == 2 and page._clear_armed)
	page._on_clear_pressed()
	_check("second press clears progress", GameState.best_times.is_empty() and GameState.unlocked == 1)
	page.queue_free()

	# --- Play order: the boss (listed last) is played after 1-5 ---
	var boss := 30
	_check("order: boss is a boss", GameState.is_boss(boss) and GameState.world_of(boss) == 0)
	_check("order: 1-5 leads to the boss, the boss to 2-1",
			GameState.next_of(4) == boss and GameState.next_of(boss) == 5 and GameState.prev_of(5) == boss)
	_check("order: boss label", GameState.level_label(boss) == "World 1 boss" and GameState.short_label(boss) == "1-B")
	# A save whose player had finished the game before its last boss existed.
	GameState.unlocked = GameState.position_of(29) + 1
	GameState.open_after_last_beaten()
	_check("order: the Echo is locked until 6-5 is beaten", not GameState.is_unlocked(35))
	GameState.best_times[29] = 60.0
	GameState.open_after_last_beaten()
	_check("order: 6-5 beaten before the Echo was added: it's open", GameState.is_unlocked(35))
	GameState.best_times.clear()
	GameState.unlocked = 5            # 1-1 .. 1-5 open
	_check("order: boss locked until 1-5 is beaten", not GameState.is_unlocked(boss))
	GameState.unlocked = 6
	_check("order: then the boss opens, 2-1 still locked", GameState.is_unlocked(boss) and not GameState.is_unlocked(5))
	GameState.clear_save()

	# --- Debug save editor ---
	var dbg := DebugMenu.new()
	tree.root.add_child(dbg)
	await _frames(2)
	dbg._set_done(3, true)
	_check("editor: ticking Done completes and unlocks the next", GameState.best_times.has(3) and GameState.unlocked >= 5)
	dbg._set_time(2, "1:10.5")
	_check("editor: typed time is read", is_equal_approx(GameState.best_times.get(2, 0.0), 70.5))
	dbg._set_time(2, "banana")
	_check("editor: bad time ignored", is_equal_approx(GameState.best_times.get(2, 0.0), 70.5))
	dbg._set_unlocked(2)
	_check("editor: unlocked count set", GameState.unlocked == 2)
	dbg._complete_all()
	_check("editor: complete all", GameState.best_times.size() == GameState.LEVELS.size())
	# Every cutscene in the game: the opening's two, each level's, both endings.
	var stories := 2
	for level in GameState.LEVELS:
		stories += int(level.has("story")) + int(level.has("ending"))
	dbg._unlock_cutscenes()
	_check("editor: every cutscene is on the Cutscenes page", CutsceneList.seen().size() == stories,
			"%d of %d" % [CutsceneList.seen().size(), stories])
	GameState.shards = {3: true}
	dbg._reset()
	_check("editor: reset", GameState.best_times.is_empty() and GameState.unlocked == 1
			and GameState.shards.is_empty() and CutsceneList.seen().is_empty())
	dbg.queue_free()

	print("FLOW TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


## Send a real key-press event through the input system, as a keyboard would.
func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
