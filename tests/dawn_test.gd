extends Node
## Test for the end of the game: the Keeper of Dawn (World 7's boss,
## scripts/bosses/keeper.gd), the forced rewind it uses, and the endings:
##   - the Keeper is World 7's only level, played after the Echo; that world
##     stays hidden until it's open
##   - finishing the Echo the first time plays the fake ending, not the
##     "Level complete" screen; the Keeper plays the true one (once each)
##   - TimeManager.pull_back: a forced rewind, with no key and no meter
##   - standing on the glowing key winds it; a rewind (your own, or a hand's)
##     unwinds it; a wound key stays wound
##   - a hand touching Tick drags him back; jumping over it doesn't
##   - the whole fight can be won with the keys alone (_play_fight)
##   - the end: a shot of its own, then the exit; the sky file is left alone
##   - both endings run to the next scene, and can be skipped
##   Godot --headless --path . res://tests/dawn_test.tscn [-- trace]

const ECHO := 35
const KEEPER := 36

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()             # keeps this test alive across scene changes
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# --- In the game ---
	_check("a boss, alone in World 7", GameState.is_boss(KEEPER) and GameState.world_of(KEEPER) == 6
			and GameState.world_levels(6) == [KEEPER])
	_check("played after the Echo, the very last level", GameState.next_of(ECHO) == KEEPER and GameState.next_of(KEEPER) == -1)
	var saved_unlocked := GameState.unlocked
	var saved_best := GameState.best_times.duplicate()
	var saved_seen := GameState.stories_seen.duplicate()
	GameState.unlocked = GameState.position_of(ECHO) + 1
	_check("World 7 is hidden while the Keeper is locked", GameState.visible_worlds() == 6
			and GameState.shown_level_count() == 36, "%d worlds, %d levels" % [GameState.visible_worlds(), GameState.shown_level_count()])
	GameState.unlocked = GameState.position_of(KEEPER) + 1
	_check("and shown once it's open", GameState.visible_worlds() == 7 and GameState.shown_level_count() == 37)

	# --- Which ending plays ---
	GameState.play_stories = true
	GameState.stories_seen = {}
	_check("the Echo ends with the fake ending, the Keeper with the true one",
			GameState.ending_after(ECHO) == "fake" and GameState.ending_after(KEEPER) == "true"
			and GameState.ending_after(29) == "")
	GameState.stories_seen = {"ending_fake": true}
	_check("each ending plays once", GameState.ending_after(ECHO) == "" and GameState.ending_after(KEEPER) == "true")
	GameState.stories_seen = saved_seen
	GameState.play_stories = false

	await _rules()
	await _play_fight()
	await _endings()

	GameState.unlocked = saved_unlocked
	GameState.best_times = saved_best
	GameState.stories_seen = saved_seen
	_finish()


func _rules() -> void:
	var tree := get_tree()
	var sky_before: Color = (load("res://environment/world_7_env.tres") as Environment).sky.sky_material.sky_top_color
	GameState.start_level(KEEPER)
	await _frames(10)
	var boss: KeeperOfDawn = tree.get_first_node_in_group("boss")
	var p := tree.get_first_node_in_group("player") as Player
	_check("the Keeper's clock is there", boss != null and p != null)
	if boss == null:
		return
	var goal := boss.get_node(boss.goal) as Area3D
	_check("three keys to wind, exit hidden, the first key glowing",
			boss.hits_left() == 3 and not goal.visible and boss.keys[0].awake and not boss.keys[1].awake)
	_freeze_hands(boss)

	# --- The forced rewind ---
	# (On the far side from the frozen hand, so it can't catch him.)
	p.teleport(Transform3D(Basis(), Vector3(3, 0.05, -3)))
	await _frames(5)
	Input.action_press("move_left")
	await _frames(90)
	Input.action_release("move_left")
	await _frames(5)
	var was := p.global_position
	var meter := TimeManager.meter
	TimeManager.pull_back(60)
	await _frames(1)
	_check("pull_back rewinds without the key", TimeManager.is_rewinding and TimeManager.is_pulled())
	await _frames(62)
	_check("...for as long as asked, then stops", not TimeManager.is_rewinding and TimeManager.pull_frames == 0)
	_check("Tick went back the way he came", p.global_position.x > was.x + 1.0, "%.2f -> %.2f" % [was.x, p.global_position.x])
	_check("and it used no meter", TimeManager.meter >= meter - 0.01, "%.2f -> %.2f" % [meter, TimeManager.meter])

	# --- Winding ---
	var key := boss.active_key()
	p.teleport(Transform3D(Basis(), key.global_position + Vector3(0, 0.05, 0)))
	await _wait(1.0)
	var wound := key.progress
	_check("standing on the plate winds the key", wound > 0.3 and wound < 0.5, "%.2f" % wound)
	p.teleport(Transform3D(Basis(), Vector3(0, 0.05, 6)))
	await _wait(0.5)
	_check("stepping off keeps what's wound", is_equal_approx(key.progress, wound))
	p.teleport(Transform3D(Basis(), key.global_position + Vector3(0, 0.05, 0)))
	await _wait(1.0)                   # longer than the rewind below: it mustn't take him off the plate
	var before := key.progress
	await _rewind(40)
	_check("rewinding unwinds it", key.progress < before - 0.1, "%.2f -> %.2f" % [before, key.progress])

	# --- A hand ---
	await _wait(0.6)
	before = key.progress
	var pulls := boss.pulls
	_aim_hand(boss, 0, key.global_position, 12.0)
	await _until(func(): return boss.pulls > pulls, 2.0)
	_check("a hand sweeping into Tick drags him back", boss.pulls == pulls + 1)
	await _frames(3)                   # the pull starts on the next frame
	await _until(func(): return not TimeManager.is_rewinding, 3.0)
	_check("...and unwinds the key with him", key.progress < before - 0.2, "%.2f -> %.2f" % [before, key.progress])
	_freeze_hands(boss)
	# Now jump just as it passes: it goes under him. (Somewhere off the key:
	# the pull took him back off it.)
	var spot := boss.to_global(Vector3(-3.0, 0.05, -5.0))
	p.teleport(Transform3D(Basis(), spot))
	await _wait(1.2)                   # past the moment of safety
	pulls = boss.pulls
	_aim_hand(boss, 0, spot, 30.0)
	var jumped := false
	for i in 120:
		await _frames(1)
		var gap := _hand_gap(boss, 0, p.global_position)
		if not jumped and gap < 0.45 and gap > 0.0 and p.is_on_floor():
			Input.action_press("jump")
			jumped = true
	Input.action_release("jump")
	_check("jumping over a hand is safe", jumped and boss.pulls == pulls, "pulls %d -> %d" % [pulls, boss.pulls])
	_freeze_hands(boss)

	# --- A wound key stays wound ---
	p.teleport(Transform3D(Basis(), key.global_position + Vector3(0, 0.05, 0)))
	await _wait(1.0)
	key.progress = 0.97
	await _wait(0.5)
	_check("a fully wound key is a hit, and the next key glows",
			boss.hits_left() == 2 and key.locked and boss.keys[1].awake)
	await _rewind(40)
	_check("rewinding can't unwind a wound key", key.progress == 1.0)
	await _wait(0.5)
	_check("the next phase has two hands", boss.hands.size() == 2)
	_check("the level's own sky file is untouched",
			(load("res://environment/world_7_env.tres") as Environment).sky.sky_material.sky_top_color.is_equal_approx(sky_before))


## How the bot (and a player) beats it: go to the glowing key and stay on its
## plate; jump whenever a hand or a wave is about to reach you.
func _play_fight() -> void:
	GameState.start_level(KEEPER)
	await _frames(30)
	var boss: KeeperOfDawn = get_tree().get_first_node_in_group("boss")
	var p := get_tree().get_first_node_in_group("player") as Player
	var goal := boss.get_node(boss.goal) as Area3D
	var hit_times := []
	var time := 0.0
	var trace := "trace" in OS.get_cmdline_user_args()
	while time < 150.0 and not boss.is_defeated and not p.dead:
		await _frames(1)
		time += 1.0 / 60.0
		if boss.hits > hit_times.size():
			hit_times.append(snappedf(time, 0.1))
		var key := boss.active_key()
		if key == null:
			break
		# Walk to the middle of the key's plate (straight, round the hub if needed).
		var go := key.global_position - p.global_position
		go.y = 0.0
		var flat := Vector2(p.global_position.x, p.global_position.z)
		if flat.length() < KeeperOfDawn.HUB_RADIUS + 1.2:
			go += Vector3(flat.x, 0, flat.y).normalized() * 3.0   # keep off the hub
		go = (go * 2.0).limit_length(1.0) if go.length() > 0.25 else Vector3.ZERO
		_steer("move_right", go.x)
		_steer("move_left", -go.x)
		_steer("move_back", go.z)
		_steer("move_forward", -go.z)
		# Jump when something is about to reach him (and not while he's being
		# dragged back: the keys do nothing then).
		var danger := false
		for i in boss.hands.size():
			var gap := _hand_gap(boss, i, p.global_position)
			danger = danger or (gap > 0.0 and gap < 0.5)
		for w in boss._waves:
			var d := Vector2(p.global_position.x, p.global_position.z).length() - float(w.r)
			danger = danger or (d > 0.0 and d < 1.3)
		if danger and p.is_on_floor() and not TimeManager.is_rewinding:
			Input.action_press("jump")
		elif Input.is_action_pressed("jump") and not danger:
			Input.action_release("jump")
		if trace and Engine.get_physics_frames() % 20 == 0:
			print("TR %.2f %s key %d %.2f pulls %d" % [time, p.global_position.snappedf(0.1), boss.hits, key.progress, boss.pulls])
	for a in ["move_left", "move_right", "move_forward", "move_back", "jump"]:
		Input.action_release(a)
	_check("the whole fight can be won with the keys alone", boss.is_defeated,
			"keys wound at %s s, dragged back %d times, dead %s" % [hit_times, boss.pulls, p.dead])
	if not boss.is_defeated:
		return
	await _until(func(): return p.locked, 3.0)
	_check("the end is a shot of its own", p.locked and not p.camera.current)
	await _until(func(): return boss.is_finished, 25.0)
	_check("then Tick is free again, with his own camera", not p.locked and not p.dead
			and p.camera.current and TimeManager.enabled)
	_check("the exit is open and the sun is up", goal.visible and goal.monitoring and boss._day > 0.99)
	_check("the Keeper isn't gold any more", boss._mesh == null or boss._mesh.material_overlay == null)
	p.teleport(goal.global_transform)
	await _frames(30)
	_check("the exit completes the level", not GameState.timer_running)


## Both endings: each one runs on its own to what comes next (the Keeper's
## fight, the map), and Esc skips (in the true ending's credits, first to the
## scene after them).
func _endings() -> void:
	var tree := get_tree()
	GameState.play_ending("fake")
	await _frames(10)
	var scene := tree.current_scene as EndingScene
	_check("the fake ending opens", scene != null and scene.fake)
	await _until(func(): return GameState.current_level == KEEPER and tree.current_scene is Level, 70.0)
	_check("and runs into the Keeper's fight", GameState.current_level == KEEPER and tree.current_scene is Level,
			str(tree.current_scene))
	_check("it's remembered as seen", GameState.stories_seen.has("ending_fake"))

	# Skipping it: the first Esc only jumps to the jam, so nobody misses the
	# twist by accident; the second one goes to the fight.
	var skip := InputEventAction.new()
	skip.action = "ui_cancel"
	skip.pressed = true
	GameState.play_ending("fake")
	await _wait(2.0)
	scene = tree.current_scene as EndingScene
	Input.parse_input_event(skip)
	await _wait(1.0)
	_check("the first Esc jumps to the jam", tree.current_scene == scene and scene != null and scene._jammed)
	Input.parse_input_event(skip)
	await _until(func(): return GameState.current_level == KEEPER and tree.current_scene is Level, 4.0)
	_check("the second goes to the fight", GameState.current_level == KEEPER and tree.current_scene is Level)

	GameState.play_ending("true")
	await _frames(10)
	scene = tree.current_scene as EndingScene
	_check("the true ending opens", scene != null and not scene.fake)
	# The montage and the rest, played fast, up to the credits.
	_check("the freed bosses aren't gold any more", scene._world._visits.values().all(func(v):
		return v.root.find_children("*", "MeshInstance3D", true, false).all(func(m):
			return m.material_override != ClockRestarts.GOLD_MAT)))
	var hand: float = scene._boss.hands[0].rotation.y
	Engine.time_scale = 5.0
	await _wait(12.0)               # (frames, each 5 times as long: about a minute)
	Engine.time_scale = 1.0
	_check("the clock's hand went forward", scene._boss.hands[0].rotation.y < hand - deg_to_rad(30.0))
	_check("still the ending, its sky back", tree.current_scene == scene and scene._cam.environment == null and scene._top.visible)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Engine.time_scale = 5.0
	await _until(func(): return scene._rolling, 40.0)
	Engine.time_scale = 1.0
	# During the credits, a press doesn't leave: it jumps to the scene after
	# them (the next morning), so nobody misses it.
	_check("the credits are rolling", scene._rolling and not scene._after_now)
	Input.parse_input_event(esc)
	await _wait(2.5)
	_check("Esc in the credits jumps to the scene after them", tree.current_scene == scene
			and scene._after_now and not scene._roll.visible)
	_check("there, Tick and the Keeper stand at the edge", scene._top_tick.position.z < -7.0
			and scene._boss.keeper.position.z < -6.0)
	Input.parse_input_event(esc)
	await _frames(20)
	_check("a second Esc skips it, to the map", not (tree.current_scene is EndingScene) and GameState.stories_seen.has("ending_true"),
			str(tree.current_scene))
	esc.pressed = false
	Input.parse_input_event(esc)
	await _frames(5)


# ---------------------------------------------------------------- helpers

## Stop every hand, pointing away from the keys.
func _freeze_hands(boss: KeeperOfDawn) -> void:
	for i in boss.hands.size():
		boss._hand_speed[i] = 0.0
		boss.hands[i].rotation.y = deg_to_rad(150.0 + 20.0 * i)


## Point hand `i` a little before `at` (in its direction of travel), and turn
## it at `speed` degrees per second (backwards, as the Keeper does).
func _aim_hand(boss: KeeperOfDawn, i: int, at: Vector3, speed: float) -> void:
	var local := boss.to_local(at)
	var target := atan2(-local.x, -local.z)            # the angle a hand has when it points at `at`
	boss.hands[i].rotation.y = target - deg_to_rad(speed * 0.5)
	boss._hand_speed[i] = speed


## Seconds before hand `i` reaches `pos` (negative: it has passed, or it
## doesn't turn), counting only if `pos` is within its length.
func _hand_gap(boss: KeeperOfDawn, i: int, pos: Vector3) -> float:
	var local := boss.to_local(pos)
	var dist := Vector2(local.x, local.z).length()
	if dist > boss._hand_length[i] + 0.6 or dist < KeeperOfDawn.HUB_RADIUS:
		return -1.0
	var speed := boss._hand_speed[i]
	if speed == 0.0:
		return -1.0
	var target := atan2(-local.x, -local.z)
	var ahead := wrapf((target - boss.hands[i].rotation.y) * signf(speed), 0.0, TAU)
	# Count from when the hand's edge (plus Tick's width) reaches him.
	var edge := (KeeperOfDawn.HAND_WIDTH * 0.5 + KeeperOfDawn.TICK_RADIUS + 0.15) / maxf(dist, 0.5)
	return (ahead - edge) / deg_to_rad(absf(speed))


func _steer(action: String, f: float) -> void:
	if f > 0.05:
		Input.action_press(action, f)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _finish() -> void:
	print("DAWN TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


func _rewind(frames: int) -> void:
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	await _frames(frames)
	Input.action_release("rewind")
	await _frames(3)


func _until(cond: Callable, seconds: float) -> void:
	var left := int(seconds * 60)
	while left > 0 and not cond.call():
		await _frames(1)
		left -= 1


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await _frames(int(seconds * 60))
