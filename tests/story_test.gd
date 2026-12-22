extends Node
## Test for the level cutscenes (LevelCutscene): every level that has one
## (a "story" in GameState.LEVELS): each boss's introduction, and the arrival
## in each world after the first, and a memory partway through Worlds 1 to 6.
##   - the level opens with its cutscene the first time, with the controls,
##     the timer, the HUD and the rewind held
##   - the boss stays calm meanwhile: it hurts nobody (and the Regulator
##     breaks no tiles), and the fight starts when it ends
##   - played to the end, or skipped with Esc, it hands the game back whole,
##     and remembers it was seen
##   - it doesn't come back when the level is started again
##   - an arrival: the level's own sky and sun are back afterwards, the hour
##     gate is gone, and Tick can be seen
##   Godot --headless --path . res://tests/story_test.tscn

const REGULATOR_LEVEL := 30

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = true    # this test is about them
	_run.call_deferred()


func _run() -> void:
	# Keep this test node alive across scene changes: hand "current scene"
	# to a dummy node, which change_scene_to_file() will free instead of us.
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy

	var with_story := []
	for i in GameState.LEVELS.size():
		if GameState.LEVELS[i].has("story"):
			with_story.append(i)
	_check("every boss has an introduction, Worlds 2 to 6 an arrival, Worlds 1 to 6 a memory",
			with_story.size() == 18, "(%d)" % with_story.size())
	# Only some of them, to run the test in several games at once.
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		with_story = with_story.filter(func(i): return only.has(str(i)))
	for index in with_story:
		var label: String = GameState.LEVELS[index].name
		var is_boss: bool = GameState.LEVELS[index].get("boss", false)

		# --- Played to the end (sped up) ---
		GameState.stories_seen = {}
		GameState.start_level(index)
		await _frames(5)
		var story := _story()
		var player := get_tree().get_first_node_in_group("player") as Player
		_check(label + ": opens with its cutscene", story != null)
		_check(label + ": the cutscene holds the controls", player != null and player.locked)
		_check(label + ": the timer waits", not GameState.timer_running)
		_check(label + ": no rewind meanwhile", not TimeManager.enabled)
		var boss := get_tree().get_first_node_in_group("boss")
		if is_boss:
			_check(label + ": the boss is calm", boss != null and boss.calm)
		if index == REGULATOR_LEVEL:
			_check(label + ": no tile broken as it starts", _broken_tiles() == 0, "(%d)" % _broken_tiles())
		var sky := _sky_state()
		Engine.time_scale = 10.0
		var until := Time.get_ticks_msec() + 15000
		while Time.get_ticks_msec() < until and is_instance_valid(story):
			await get_tree().process_frame
			if boss and boss.calm and _broken_tiles() > 0:
				break
		var broken := _broken_tiles()   # at once: the fight starts with the hand-over
		Engine.time_scale = 1.0
		if index == REGULATOR_LEVEL:
			_check(label + ": no tile broken during the cutscene", broken == 0, "(%d)" % broken)
		_check(label + ": plays to the end", not is_instance_valid(story))
		await _frames(3)
		_check_handed_over(label + ", after it")
		_check(label + ": remembered as seen", GameState.story_for(index) == "")
		_check(label + ": Tick came through it unhurt", player != null and not player.dead)
		if is_boss:
			_check(label + ": the fight is on", boss != null and not boss.calm)
			_check(label + ": and nobody's been hit yet", boss != null and boss.hits_left() == boss.MAX_HITS)
		else:
			_check_restored(label, sky)

		# --- Not again ---
		GameState.restart_level()
		await _frames(5)
		_check(label + ": doesn't replay on a restart", _story() == null)

		# --- Esc skips it ---
		GameState.stories_seen = {}
		GameState.start_level(index)
		await _frames(5)
		sky = _sky_state()
		await _frames(90)
		var esc := InputEventAction.new()
		esc.action = "ui_cancel"
		esc.pressed = true
		Input.parse_input_event(esc)
		await _frames(5)
		_check(label + ": Esc skips it", _story() == null)
		_check_handed_over(label + ", after skipping")
		_check(label + ": skipping remembers it too", GameState.story_for(index) == "")
		if not is_boss:
			_check_restored(label + " (skipped)", sky)
		else:
			boss = get_tree().get_first_node_in_group("boss")
			_check(label + ": skipping starts the fight", boss != null and not boss.calm)

	print("STORY TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## The sky and sun as the level's file has them (the cutscene changes them
## as soon as the level starts, so read them from a copy of the scene).
func _sky_state() -> Dictionary:
	var s: Node = load(get_tree().current_scene.scene_file_path).instantiate()
	s.queue_free()
	var env := s.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := s.get_node_or_null("Sun") as DirectionalLight3D
	return {"env_path": env.environment.resource_path if env else "",
		"sun": sun.transform if sun else Transform3D()}


func _check_restored(label: String, before: Dictionary) -> void:
	var s := get_tree().current_scene
	var env := s.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := s.get_node_or_null("Sun") as DirectionalLight3D
	_check(label + ": the level's own sky is back", env != null and env.environment.resource_path == before.env_path)
	_check(label + ": the sun is back where it was", sun != null and _close(sun.transform, before.sun),
			"(%s vs %s)" % [sun.transform if sun else null, before.sun])
	var gates := 0
	for g in s.find_children("*", "GoalPortal", true, false):
		if not (g as Area3D).monitoring and not g.is_queued_for_deletion():
			gates += 1
	_check(label + ": the hour gate is gone", gates == 0, "(%d left)" % gates)
	var player := get_tree().get_first_node_in_group("player") as Player
	_check(label + ": Tick can be seen", player != null and player.body_pivot.visible)


## Everything the cutscene held must be back.
func _check_handed_over(when: String) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		_check(when + ": a player", false)
		return
	_check(when + ": Tick can move", not player.locked and player.auto_walk == Vector3.ZERO)
	_check(when + ": the player's camera is back", player.camera.current)
	_check(when + ": the timer runs", GameState.timer_running)
	_check(when + ": the rewind is on and full", TimeManager.enabled and TimeManager.meter >= TimeManager.METER_MAX - 0.01)
	var hud_shown := true
	for c in get_tree().current_scene.get_children():
		if c is CanvasLayer and not c.visible:
			hud_shown = false
	_check(when + ": the HUD is back", hud_shown)


func _story() -> LevelCutscene:
	var s := get_tree().current_scene
	if s == null:
		return null
	for c in s.get_children():
		if c is LevelCutscene and not c.is_queued_for_deletion():
			return c
	return null


## Two transforms equal to 0.001 (the scene file keeps 4 decimals, and Godot
## tidies a rotation up a little as it loads it).
func _close(a: Transform3D, b: Transform3D) -> bool:
	for i in 3:
		if a.basis[i].distance_to(b.basis[i]) > 0.001:
			return false
	return a.origin.distance_to(b.origin) < 0.001


func _broken_tiles() -> int:
	var n := 0
	for t in get_tree().get_nodes_in_group("crumbling"):
		if t.state != CrumblingPlatform.State.SOLID:
			n += 1
	return n


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
