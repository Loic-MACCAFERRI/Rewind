extends Node
## Test for the two story cutscenes:
##   the opening (IntroCutscene)
##   - it plays to the end and starts level 1-1, and marks itself as seen
##   - Esc skips it straight to level 1-1
##   - Play on the title screen shows it only the first time
##   - over a whole turn of the crank, the Keeper's wrists stay on their IK
##     targets, its elbows keep a bend (a straight arm means the bar is out of
##     reach, and the elbow snaps when it bends again), its wrists don't
##     twist, its fingers stay out of the bar, and its chest gear turns
##     (tests/keeper_arm_log.tscn prints the same numbers frame by frame)
##   Tick's story (TickStory, inside 1-1, right after the opening)
##   - 1-1 opens with it, with the controls, timer and HUD held
##   - played to the end, or skipped with Esc, it hands the game back whole
##   - it doesn't come back when you play 1-1 again
##   Godot --headless --path . res://tests/intro_test.tscn

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()

	# --- The Keeper at the crank: hands on the handle, chest gear turning ---
	GameState.intro_seen = false
	_start_intro()
	await _frames(20)
	await _check_keeper()

	# --- Plays to the end (sped up 10x) and goes on to 1-1 ---
	GameState.intro_seen = false
	_start_intro()
	Engine.time_scale = 10.0
	var reached := await _wait_for_level(12.0)
	Engine.time_scale = 1.0
	_check("plays to the end and starts 1-1", reached)
	_check("marks itself as seen", GameState.intro_seen)

	# --- Then Tick's story, inside 1-1 ---
	await _frames(3)
	var story := _story()
	var player := tree.get_first_node_in_group("player") as Player
	_check("1-1 opens with Tick's story", story != null)
	var parts := player.animator.find_children("*", "MeshInstance3D", true, false) if player else []
	var stray := 0.0
	for m: MeshInstance3D in parts:
		stray = maxf(stray, (m.global_transform * m.get_aabb().get_center()).distance_to(player.global_position))
	_check("Tick's pieces all lie near him", stray < 2.5, "(%.2f m at most)" % stray)
	_check("the story holds the controls", player != null and player.locked)
	_check("the timer waits for the story", not GameState.timer_running)
	_check("no rewind during the story", not TimeManager.enabled)
	Engine.time_scale = 10.0
	var until := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < until and is_instance_valid(story):
		await tree.process_frame
	Engine.time_scale = 1.0
	_check("the story plays to the end", not is_instance_valid(story))
	await _frames(3)
	_check_handed_over("after the story")

	# --- Esc skips it ---
	GameState.intro_seen = false
	_start_intro()
	await _frames(30)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	_check("Esc skips to 1-1", await _wait_for_level(1.0))
	_check("skipping marks it as seen too", GameState.intro_seen)
	await _frames(3)
	_check("Tick's story still follows a skipped opening", _story() != null)
	await _frames(60)                    # into the story: Tick lies in pieces
	Input.parse_input_event(esc)
	await _frames(5)
	_check("Esc skips Tick's story", _story() == null)
	_check_handed_over("after skipping the story")
	GameState.restart_level()
	await _frames(5)
	_check("restarting 1-1 doesn't replay the story", _in_level_1() and _story() == null)

	# --- The title screen's Play: the intro only on a first launch ---
	var saved_times := GameState.best_times
	GameState.best_times = {}
	GameState.intro_seen = false
	var title: Node = load("res://scenes/menus/title_screen.tscn").instantiate()
	_swap(title)
	await _frames(2)
	title._play(0)
	await _frames(5)
	_check("first Play shows the intro", tree.current_scene is IntroCutscene)
	GameState.intro_seen = true
	title = load("res://scenes/menus/title_screen.tscn").instantiate()
	_swap(title)
	await _frames(2)
	title._play(0)
	await _frames(5)
	_check("after that, Play goes straight to 1-1", _in_level_1())
	GameState.best_times = saved_times

	print("INTRO TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


## Everything the story held must be back: Tick whole and free, his camera,
## the HUD, the timer and a full rewind.
func _check_handed_over(when: String) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		_check(when + ": a player", false)
		return
	_check(when + ": Tick can move", not player.locked)
	_check(when + ": Tick is in one piece", not player.animator.is_exploded())
	_check(when + ": the player's camera is back", player.camera.current)
	_check(when + ": the timer runs", GameState.timer_running)
	_check(when + ": the rewind is on and full", TimeManager.enabled and TimeManager.meter >= TimeManager.METER_MAX - 0.01)
	var hud_shown := true
	for c in get_tree().current_scene.get_children():
		if c is CanvasLayer and not c.visible:
			hud_shown = false
	_check(when + ": the HUD is back", hud_shown)


func _story() -> TickStory:
	var s := get_tree().current_scene
	if s == null:
		return null
	for c in s.get_children():
		if c is TickStory and not c.is_queued_for_deletion():
			return c
	return null


func _start_intro() -> void:
	_swap(load("res://scenes/menus/intro.tscn").instantiate())


## Make `scene` the current scene, freeing the old one (but never this test).
func _swap(scene: Node) -> void:
	var tree := get_tree()
	var old := tree.current_scene
	tree.root.add_child(scene)
	tree.current_scene = scene
	if old and old != self:
		old.queue_free()


func _in_level_1() -> bool:
	var s := get_tree().current_scene
	return s != null and s.scene_file_path == GameState.LEVELS[0].path


## Wait (at most `seconds` of real time) until level 1-1 is running.
func _wait_for_level(seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		if _in_level_1():
			return true
	return false


## Where the bones really are. Skeleton modifiers (the IK, KeeperRig) only
## change the pose for the moment it's drawn, then Godot puts the animated pose
## back; so we read it on `skeleton_updated`, the signal sent right when the
## final pose is ready. A bone's global pose is in the skeleton's space, and
## the skeleton's own transform turns it into world space.
func _check_keeper() -> void:
	var hall: ClockHall = get_tree().current_scene._hall
	var skel := hall.keeper.find_child("Skeleton3D", true, false) as Skeleton3D
	var gear := skel.find_bone("ChestGear")
	var hands := [skel.find_bone("LeftHand"), skel.find_bone("RightHand")]
	var fingers: Array[int] = []
	for b in skel.get_bone_count():
		if skel.get_bone_name(b).contains("Proximal") or skel.get_bone_name(b).contains("Intermediate"):
			fingers.append(b)
	var miss := 0.0         # the furthest a wrist gets from its IK target
	var straightest := 180.0 # the least an elbow is bent (degrees)
	var twist := 0.0        # the most a hand rolls from its forearm (degrees)
	var deepest := 1.0      # the closest any finger gets to the bar's axis
	var turns: Array[Quaternion] = []
	# Twice as fast, so 240 frames cover a whole turn of the crank.
	Engine.time_scale = 2.0
	for f in 240:
		await skel.skeleton_updated
		for i in 2:
			var hand := skel.global_transform * skel.get_bone_global_pose(hands[i])
			var lower := skel.global_transform * skel.get_bone_global_pose(skel.get_bone_parent(hands[i]))
			var upper := skel.global_transform * skel.get_bone_global_pose(skel.get_bone_parent(skel.get_bone_parent(hands[i])))
			miss = maxf(miss, hand.origin.distance_to(hall._wrists[i].global_position))
			straightest = minf(straightest, rad_to_deg(upper.basis.y.angle_to(lower.basis.y)))
			var along := lower.basis.y.normalized()
			twist = maxf(twist, absf(rad_to_deg(lower.basis.z.slide(along).signed_angle_to(hand.basis.z.slide(along), along))))
		# The bar runs from the handle 0.9 m back along the handle's -Z.
		var bar_a := hall._handle.global_position
		var bar_b := hall._handle.to_global(Vector3(0, 0, -0.9))
		for b in fingers:
			var pose := skel.global_transform * skel.get_bone_global_pose(b)
			# Each finger joint, and the fingertip (a segment's length past
			# the last joint, along the bone).
			for p: Vector3 in [pose.origin, pose.origin + pose.basis.y.normalized() * 0.09]:
				var on_bar := Geometry3D.get_closest_point_to_segment(p, bar_a, bar_b)
				deepest = minf(deepest, p.distance_to(on_bar))
		turns.append(skel.get_bone_pose_rotation(gear))
	Engine.time_scale = 1.0
	_check("the Keeper's wrists reach the crank (%.3f m off at worst)" % miss, miss < 0.02)
	_check("the Keeper's elbows stay bent (%.0f degrees at least)" % straightest, straightest > 15.0)
	_check("the Keeper's wrists don't twist (%.0f degrees at most)" % twist, twist < 40.0)
	# The bar is 0.12 m thick (radius); fingers are about 0.02 m thick.
	_check("the Keeper's fingers stay out of the bar (closest %.3f m from its axis)" % deepest, deepest > 0.13)
	_check("the Keeper's chest gear turns", not turns[0].is_equal_approx(turns[-1]))


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
