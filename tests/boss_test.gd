extends Node
## Test for The Regulator (World 1 boss, level_31):
##   - the exit is hidden, the HUD shows a boss bar, boss music plays
##   - the pendulum smashes floor tiles and kills you
##   - rewinding does NOT turn the pendulum back (bosses are time-immune)
##   - a box on a plate is spat out by the gear (no hit), and rewinding flies
##     it back in: that's a hit, and rewinding further does not undo it
##   - a rewind without a spit is no hit
##   - three hits: the boss stops, the floor is rebuilt, the exit appears
##   Godot --headless --path . res://tests/boss_test.tscn

var _fails := 0
var _level: Node
var player: Player


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	TimeManager.meter = TimeManager.METER_MAX
	_level = load("res://levels/level_31.tscn").instantiate()
	add_child(_level)
	await _frames(10)
	player = _level.find_children("*", "Player", true, false)[0]
	var boss: Regulator = _level.find_children("*", "Regulator", true, false)[0]
	var goal: GoalPortal = _level.find_children("*", "GoalPortal", true, false)[0]
	var tiles := _level.find_children("*", "CrumblingPlatform", true, false)

	_check("exit hidden at the start", not goal.visible and not goal.monitoring)
	_check("three hits to go", boss.hits_left() == 3)
	_check("a whole gear train is built", boss._train.gear_count() > 40, "%d gears" % boss._train.gear_count())
	var bar_found := false
	for c in _level.get_children():
		if c.get("_boss_bar") != null:
			bar_found = true
	_check("HUD shows a boss bar", bar_found)
	await _frames(90)
	_check("boss music plays", Sfx._music_player.stream == Sfx._boss_music and Sfx._boss_music != null)

	# --- The pendulum breaks the floor ---
	await _frames(240)
	var fallen := 0
	for t in tiles:
		if t.state == CrumblingPlatform.State.FALLEN:
			fallen += 1
	_check("pendulum smashes tiles", fallen > 0, "%d fallen" % fallen)
	var walked_on_safe := true
	player.teleport(Transform3D(Basis(), Vector3(9.9, 0.1, -2)))   # a corner tile, far from the lane
	await _frames(30)
	walked_on_safe = player.is_on_floor() and not player.dead
	_check("tiles don't crumble under your feet", walked_on_safe)

	# --- You can't get up onto the rim ---
	var space := player.get_world_3d().direct_space_state
	var c := boss.global_position
	var side := PhysicsRayQueryParameters3D.create(c + Vector3(-10.0, 1.2, 4), c + Vector3(-14.0, 1.2, 4), player.collision_mask)
	var hit := space.intersect_ray(side)
	_check("moving onto the rim is blocked", not hit.is_empty() and hit.position.x > c.x - 11.4,
			str(hit.get("position", "nothing")))
	var cam := PhysicsRayQueryParameters3D.create(c + Vector3(-10.0, 1.2, 4), c + Vector3(-14.0, 1.2, 4), 5)
	_check("the camera ignores that barrier", space.intersect_ray(cam).is_empty())
	# Really try: run at the rim and jump.
	player.teleport(Transform3D(Basis(), c + Vector3(-9.5, 0.1, 9)))
	await _frames(5)
	Input.action_press("move_left")
	for i in 50:
		if i == 10:
			Input.action_press("jump")
		await _frames(1)
	Input.action_release("jump")
	Input.action_release("move_left")
	await _frames(20)
	_check("jumping at the rim doesn't get you on it", player.global_position.y < 0.4
			and player.global_position.x > c.x - 11.3, "at %s" % player.global_position)

	# --- It kills, and a rewind doesn't turn it back ---
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, -12)))     # the centre: every swing passes here
	var died := false
	for i in 300:
		await _frames(1)
		if player.dead:
			died = true
			break
	_check("pendulum kills", died)
	var swing_at_death := boss._swing
	Input.action_press("rewind")
	await _frames(40)
	Input.action_release("rewind")
	await _frames(1)
	_check("rewind doesn't turn the pendulum back", boss._swing > swing_at_death and not player.dead,
			"swing %.2f -> %.2f" % [swing_at_death, boss._swing])
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, 7)))
	await _frames(10)

	# --- Boxes on plates: spat out, then rewound back in ---
	var boxes := _level.find_children("*", "PushableBox", true, false)
	for k in 3:
		var plate := _level.find_child("Plate%d" % (k + 1), true, false) as Node3D
		var box := boxes[k] as PushableBox
		box.global_position = plate.global_position + Vector3(0, 0.05, 0)
		box.rewindable.clear_history()       # it was teleported: no history before that
		await _frames(15)
		if k == 0:
			# Rewinding while the gear only bites (no spit yet) does nothing.
			TimeManager.meter = TimeManager.METER_MAX
			Input.action_press("rewind")
			await _frames(6)
			Input.action_release("rewind")
			await _frames(3)
			_check("a rewind before the spit is no hit", boss.hits == 0)
			box.global_position = plate.global_position + Vector3(0, 0.05, 0)
		var flew := false
		for f in 90:
			await _frames(1)
			if box.is_flying():
				flew = true
				break
		for f in 90:
			await _frames(1)
			if not box.is_flying():
				break
		var away := Vector2(box.global_position.x - plate.global_position.x,
				box.global_position.z - plate.global_position.z).length()
		_check("the gear spits box %d out, into the arena" % (k + 1), flew and boss.hits == k and away > 3.0
				and box.global_position.y > -0.5 and box.global_position.y < 0.5,
				"%.1f m away, at %s, hits %d" % [away, box.global_position, boss.hits])
		TimeManager.meter = TimeManager.METER_MAX
		Input.action_press("rewind")
		for f in 90:
			await _frames(1)
			if boss.hits == k + 1:
				break
		Input.action_release("rewind")
		await _frames(3)
		_check("rewinding it back onto plate %d is a hit" % (k + 1), boss.hits == k + 1 and not is_instance_valid(box),
				"hits %d" % boss.hits)
		_check("its gear branch is jammed", boss._train._branch_drive.has(k))
		if k == 0:
			Input.action_press("rewind")
			await _frames(30)
			Input.action_release("rewind")
			await _frames(5)
			_check("rewind doesn't undo a hit", boss.hits == 1)

	# --- Defeat ---
	await _frames(5)
	_check("boss defeated", boss.is_defeated)
	_check("exit still hidden while the animation plays", not goal.monitoring)
	for f in 900:
		if boss.is_finished:
			break
		await _frames(1)
	_check("defeat animation finishes", boss.is_finished)
	var solid := true
	for t in tiles:
		if t.state != CrumblingPlatform.State.SOLID:
			solid = false
	_check("floor rebuilt", solid)
	_check("exit appears", goal.visible and goal.monitoring)
	await _frames(30)
	_check("music back to calm", Sfx._music_player.stream == Sfx._calm_music)
	player.teleport(goal.global_transform)
	await _frames(30)
	_check("exit completes the level", not GameState.timer_running)

	print("BOSS TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
