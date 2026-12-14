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
					and boss._belt.speed < -Foreman.PHASES[0].belt)
	_check("three hits beat it", boss.is_defeated and boss.hits_left() == 0)
	await _until(func(): return boss.is_finished, 12.0)
	_check("the machine stops: belt and sweepers", boss._belt.speed == 0.0
			and boss._sweepers[0].get("turn_speed") == 0.0)
	_check("then the exit opens", boss.is_finished and goal.visible and goal.monitoring)
	player.teleport(goal.global_transform)
	await _frames(30)
	_check("the exit completes the level", not GameState.timer_running)
	_finish()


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
