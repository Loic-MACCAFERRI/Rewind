extends Node
## Test for The Foreman (World 4's boss, scripts/bosses/foreman.gd):
##   - it's in the game as World 4's last level (after 4-5, before 5-1),
##     with a boss bar of 3 and its exit hidden
##   - a crate waits on the belt, which carries crates away from the anvil
##   - the hammer's slam kills Tick on the anvil (and a rewind undoes it)
##   - a crate on the anvil is crushed flat, which is no hit; rewinding while
##     the hammer is still down makes it spring back: a hit, never undone
##   - too late (the hammer lifts), the crate is gold and gone, a new one comes
##   - hits bring gold sweepers, which keep turning while you rewind
##   - three hits: the machine stops and the exit opens
##   - a crate pushed against a rail is replaced
##   - the whole fight can be won with the keys alone (_play_fight): everything
##     above puts the crate on the anvil by hand, so only this shows that Tick
##     can push it up the belt, past the sweepers, in every phase
##   Godot --headless --path . res://tests/foreman_test.tscn

var _fails := 0
const FOREMAN := 33         ## its index in GameState.LEVELS
const SAFE := Vector3(-10, 0.1, 8.5)   ## out of reach of the hammer and the sweepers


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()             # keeps this test alive across scene changes
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	_check("it's a boss in World 4", GameState.is_boss(FOREMAN) and GameState.world_of(FOREMAN) == 3)
	_check("played after 4-5 and before 5-1", GameState.next_of(19) == FOREMAN and GameState.next_of(FOREMAN) == 20)
	GameState.start_level(FOREMAN)
	await _frames(10)
	var boss: Foreman = tree.get_first_node_in_group("boss")
	var player := tree.get_first_node_in_group("player") as Player
	_check("the Foreman is there", boss != null and player != null)
	if boss == null:
		_finish()
		return
	var goal := boss.get_node(boss.goal) as Area3D
	_check("three hits to go, exit hidden", boss.hits_left() == 3 and not goal.visible)
	var bar_found := false
	for n in tree.root.find_children("*", "CanvasLayer", true, false):
		if n.get("_boss_bar") != null:
			bar_found = true
	_check("HUD shows a boss bar", bar_found)

	# --- Crates ---
	player.teleport(Transform3D(Basis(), SAFE))
	for i in 120:
		if boss.crate() != null:
			break
		await _frames(1)
	var c := boss.crate()
	_check("a crate waits at the end of the belt, in the world's look", c != null
			and (c.get_node("Mesh") as MeshInstance3D).material_override is ShaderMaterial)
	await _wait(1.6)
	_check("the belt carries it away from the anvil", c.global_position.z > Foreman.CHUTE.z + 1.0
			and c.global_position.y > -0.3, "at %s" % c.global_position)

	# --- The slam kills Tick on the anvil, a rewind undoes it ---
	await _until(func(): return boss._state == Foreman.Hammer.WINDUP, 10.0)
	player.teleport(Transform3D(Basis(), boss.to_global(Foreman.ANVIL) + Vector3(0.5, 0.1, 0.5)))
	await _until(func(): return player.dead, 3.0)
	_check("the hammer crushes Tick on the anvil", player.dead)
	await _rewind_until(func(): return not player.dead, 40)
	_check("a rewind undoes it", not player.dead)
	player.teleport(Transform3D(Basis(), SAFE))
	await _until(func(): return boss._state == Foreman.Hammer.REST, 5.0)

	# --- Hit 1: crush, then rewind ---
	await _crush(boss)
	c = boss._crushed
	_check("the slam crushes the crate on the anvil", c != null and is_equal_approx(c.squash, Foreman.CRUSHED),
			"squash %.2f" % (c.squash if c else -1.0))
	_check("crushing it is no hit", boss.hits == 0)
	await _wait(0.3)
	await _rewind_until(func(): return boss.hits == 1, 60)
	_check("rewinding while the hammer is down: the crate springs back, a hit", boss.hits == 1
			and not is_instance_valid(c))
	_check("the hammer cracks", boss._cracks.size() > 0)
	_check("a gold sweeper starts up", boss._sweepers.size() == 1)
	await _rewind_until(func(): return false, 30)
	_check("rewinding further doesn't undo the hit", boss.hits == 1)

	# --- Gold sweepers ignore the rewind ---
	player.teleport(Transform3D(Basis(), SAFE))
	await _frames(10)
	var sweeper := boss._sweepers[0]
	var t0: float = sweeper.get("t")
	await _rewind_until(func(): return false, 30)
	var t1: float = sweeper.get("t")
	_check("the gold sweeper keeps turning while you rewind", t1 > t0 + 0.3, "t %.2f -> %.2f" % [t0, t1])

	# --- Too late: the crate turns to gold ---
	await _until(func(): return boss._state == Foreman.Hammer.REST and boss.crate() != null, 10.0)
	await _crush(boss)
	c = boss._crushed
	_check("crushed again", c != null)
	await _until(func(): return boss._state == Foreman.Hammer.LIFT, 3.0)
	await _frames(3)
	_check("not rewound in time: the crate is gold and gone, no hit", not is_instance_valid(c) and boss.hits == 1)
	await _until(func(): return boss.crate() != null, 4.0)
	_check("a new crate comes down the chute, in the same look", boss.crate() != null
			and (boss.crate().get_node("Mesh") as MeshInstance3D).material_override is ShaderMaterial)

	# --- Hits 2 and 3 ---
	for n in 2:
		player.teleport(Transform3D(Basis(), SAFE))
		await _until(func(): return boss._state == Foreman.Hammer.REST and boss.crate() != null, 10.0)
		await _crush(boss)
		await _wait(0.2)
		await _rewind_until(func(): return boss.hits == n + 2, 60)
		_check("hit %d" % (n + 2), boss.hits == n + 2)
		if n == 0:
			_check("phase 3: two gold sweepers, a faster belt", boss._sweepers.size() == 2
					and boss._belt.speed > Foreman.PHASES[0].belt)
	_check("three hits beat it", boss.is_defeated and boss.hits_left() == 0)
	# Stand right where it's going to land, to see that Tick gets out of the way.
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, -1.5)))
	await _until(func(): return player.locked, 6.0)
	_check("the fall is a shot of its own: Tick locked, another camera", player.locked
			and not player.camera.current)
	await _frames(5)
	_check("Tick is clear of where it lands", player.global_position.z > Foreman.LANDING_Z)
	await _rewind_until(func(): return TimeManager.is_rewinding, 20)
	_check("no rewinding during the fall", not TimeManager.is_rewinding)
	await _until(func(): return boss.is_finished, 12.0)
	var face := (boss._body.get_child(0) as Node3D).to_global(Vector3(0, 9.6, Foreman.BODY_Z))
	_check("the Foreman lies on its face", face.y < 2.5 and face.z > -2.0, "head at %s" % face)
	_check("then Tick is free again, alive, with his own camera", not player.locked
			and not player.dead and player.camera.current and TimeManager.enabled)
	_check("the machine stops: the belt, and the sweepers are gone", boss._belt.speed == 0.0
			and boss._sweepers.is_empty())
	_check("then the exit opens", boss.is_finished and goal.visible and goal.monitoring)
	player.teleport(goal.global_transform)
	await _frames(30)
	_check("the exit completes the level", not GameState.timer_running)
	await _play_fight()
	_finish()


## A bot that plays the fight from the start with key presses only: no
## teleports, no refilled meter. It walks round the crate, pushes it up the
## belt, jumps the sweepers, backs off the anvil and rewinds under the hammer.
func _play_fight() -> void:
	GameState.start_level(FOREMAN)
	await _frames(30)
	var boss: Foreman = get_tree().get_first_node_in_group("boss")
	var p := get_tree().get_first_node_in_group("player") as Player
	# First, a lost crate: pushed into the front rail's corner.
	var lost := boss.crate()
	lost.global_position = Vector3(5, 0.05, 9.3)
	await _wait(Foreman.STUCK_TIME + 1.5)
	_check("a crate stuck against the rail is replaced", not is_instance_valid(lost) and boss.crate() != null)
	var deaths := 0
	var was_dead := false
	var hit_times := []
	var time := 0.0
	var rewind_for := 0.0
	while time < 240.0 and not boss.is_defeated:
		await _frames(1)
		time += 1.0 / 60.0
		if boss.hits > hit_times.size():
			hit_times.append(snappedf(time, 0.1))
			rewind_for = 0.0
		if p.dead and not was_dead:
			deaths += 1
			rewind_for = 1.2
		was_dead = p.dead
		# Crushed: rewind, after a human's reaction time.
		if is_instance_valid(boss._crushed) and boss._state == Foreman.Hammer.HOLD \
				and boss._timer < Foreman.HOLD_TIME - 0.4:
			rewind_for = 0.1
		rewind_for -= 1.0 / 60.0
		_key("rewind", rewind_for > 0.0)
		var go := _bot_goal(boss, p) - p.global_position
		_key("move_left", go.x < -0.12)
		_key("move_right", go.x > 0.12)
		_key("move_forward", go.z < -0.12)
		_key("move_back", go.z > 0.12)
		_key("jump", _bar_coming(boss, p) or (Input.is_action_pressed("jump") and p.velocity.y > 0.0))
	for a in ["rewind", "move_left", "move_right", "move_forward", "move_back", "jump"]:
		Input.action_release(a)
	_check("the whole fight can be won with the keys alone", boss.is_defeated,
			"hits at %s s, %d deaths" % [hit_times, deaths])


## Where the bot wants to stand now.
func _bot_goal(boss: Foreman, p: Player) -> Vector3:
	var c := boss.crate()
	var me := p.global_position
	if c == null:
		return Vector3(3, 0, 7.5)                   # wait for the next one near the chute
	var at := c.global_position
	if at.z < Foreman.ANVIL.z + 1.2:
		return Vector3(0, 0, -1.8)                  # it's on the anvil: keep off
	if me.z < at.z + 0.95:                          # not behind it yet: go round
		var side := at.x + (1.6 if me.x >= at.x else -1.6)
		return Vector3(side, 0, me.z if absf(me.x - at.x) < 1.2 else at.z + 1.4)
	if absf(me.x - at.x) > 0.3:
		return Vector3(at.x, 0, at.z + 1.4)         # line up behind it
	return Vector3(at.x, 0, at.z - 2.0)             # push


## Is a sweeper's bar about to reach the player?
func _bar_coming(boss: Foreman, p: Player) -> bool:
	for s in boss._sweepers:
		var d := p.global_position - s.global_position
		d.y = 0.0
		if d.length() > 7.3:
			continue
		var speed := deg_to_rad(s.get("turn_speed"))
		var bar: float = (s.get_node("Arm") as Node3D).global_rotation.y
		var gap := fposmod((atan2(-d.z, d.x) - bar) * signf(speed), TAU)
		var early := 0.7 / d.length()               # the bar's and Tick's half widths
		if (gap - early) / absf(speed) < 0.15 and gap > early * 0.5:
			return true
	return false


func _key(action: String, down: bool) -> void:
	if down and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not down and Input.is_action_pressed(action):
		Input.action_release(action)


## Put the crate in play on the anvil and wait for the hammer to crush it.
func _crush(boss: Foreman) -> void:
	var c := boss.crate()
	if c == null:
		return
	c.global_position = boss.to_global(Foreman.ANVIL) + Vector3(0, 0.05, 0.6)
	c.velocity = Vector3.ZERO
	c.rewindable.clear_history()      # it was teleported: no history before that
	await _until(func(): return boss._state == Foreman.Hammer.HOLD, 10.0)


func _finish() -> void:
	print("FOREMAN TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## Hold the rewind key until `done` returns true, or `frames` frames have passed.
func _rewind_until(done: Callable, frames: int) -> void:
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	for i in frames:
		await _frames(1)
		if done.call():
			break
	Input.action_release("rewind")
	await _frames(3)


## Wait (game time) until `done` returns true, at most `seconds`.
func _until(done: Callable, seconds: float) -> void:
	for i in int(seconds * 60):
		if done.call():
			return
		await _frames(1)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await _frames(int(seconds * 60))
