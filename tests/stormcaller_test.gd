extends Node
## Test for The Stormcaller (World 5's boss, scripts/bosses/stormcaller.gd):
##   - it's in the game as World 5's last level (after 5-5, before 6-1), with a
##     boss bar of 3 and its exit hidden
##   - lightning kills Tick inside its ring, not outside it and not high up,
##     and a rewind undoes it
##   - touching the shard: the Stormcaller dives in and throws Tick off the sky
##   - too late: it leaves with the shard, no hit, and the shard comes back
##   - rewinding drags Tick back through it: a hit, also after falling to his
##     death, and never undone
##   - three hits: it lets go of the shards and the exit opens
##   - the whole fight can be won with the keys alone (_play_fight): the checks
##     above put Tick at the shard by hand, so only this shows that each climb
##     can really be climbed
##   Godot --headless --path . res://tests/stormcaller_test.tscn

const STORMCALLER := 34      ## its index in GameState.LEVELS

var _fails := 0
var _step := 0               ## the bot's next stop on the climb (see _stops)


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	seed(5)                          # the same lightning every time
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()             # keeps this test alive across scene changes
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	_check("it's a boss in World 5", GameState.is_boss(STORMCALLER) and GameState.world_of(STORMCALLER) == 4)
	_check("played after 5-5 and before 6-1", GameState.next_of(24) == STORMCALLER and GameState.next_of(STORMCALLER) == 25)
	GameState.start_level(STORMCALLER)
	await _frames(10)
	var boss: Stormcaller = tree.get_first_node_in_group("boss")
	var p := tree.get_first_node_in_group("player") as Player
	_check("the Stormcaller is there", boss != null and p != null)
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
	_check("a rewind can reach back over the dive and the hold",
			Stormcaller.DIVE_TIME + Stormcaller.HOLD_TIME < TimeManager.METER_MAX)

	# --- Lightning ---
	await _until(func(): return boss._bolts.size() > 0, 8.0)
	_check("a ring on the ground warns of the lightning, where Tick stands", boss._bolts.size() > 0
			and (boss._bolts[0].at as Vector3).distance_to(p.global_position) < 0.5)
	await _until(func(): return p.dead, 3.0)
	_check("standing in the ring kills", p.dead)
	await _rewind_until(func(): return not p.dead, 40)
	_check("a rewind undoes it", not p.dead)
	boss._clear_bolts()
	boss._strike(p.global_position + Vector3(Stormcaller.BOLT_RADIUS + 0.2, 0, 0), p)
	_check("just outside the ring is safe", not p.dead)
	boss._volley = 999.0                 # no more lightning for these checks

	# --- The shard, and being too late ---
	await _until(func(): return boss.shard_ready(), 5.0)
	_check("the shard is there", boss.shard_ready() and boss._shard.visible)
	p.teleport(Transform3D(Basis(), Vector3(5, Stormcaller.BOLT_HEIGHT + 0.2, 5)))
	boss._strike(Vector3(5, 0, 5), p)
	_check("high up is safe", not p.dead)
	await _touch(boss, p)
	_check("touching it: the Stormcaller dives", boss._mood == Stormcaller.Mood.DIVE)
	await _until(func(): return boss._mood == Stormcaller.Mood.HOLD, 2.0)
	_check("it holds the shard where Tick touched it", boss._mood == Stormcaller.Mood.HOLD
			and boss._body.position.distance_to(boss.shard_spot()) < 0.1)
	await _frames(20)
	_check("and has thrown him outwards", p.velocity.x < -5.0 and boss.hits == 0, "velocity %s" % p.velocity)
	_check("a trail shows his way back", boss._dots.visible and boss._dots.multimesh.visible_instance_count > 5)
	p.teleport(Transform3D(Basis(), Vector3(5, 0.1, 5)))       # (so he doesn't fall off this time)
	await _until(func(): return boss._mood == Stormcaller.Mood.LEAVE, 4.0)
	_check("not rewound in time: it leaves with the shard, no hit", boss._mood == Stormcaller.Mood.LEAVE
			and boss.hits == 0 and not boss._shard.visible)
	await _until(func(): return boss.shard_ready(), 6.0)
	_check("the shard comes back", boss.shard_ready())

	# --- Hit 1: fall all the way to the clouds, then rewind ---
	await _touch(boss, p)
	await _until(func(): return p.dead, 5.0)
	_check("thrown off, he falls into the clouds", p.dead)
	await _wait(1.5)
	_check("it waits while he's dead", boss._mood == Stormcaller.Mood.HOLD)
	await _rewind_until(func(): return boss.hits == 1, 150)
	_check("rewinding brings him back up through it: a hit", boss.hits == 1 and not p.dead)
	_check("letting go right then doesn't throw him off again", absf(p.velocity.x) < 1.0, "velocity %s" % p.velocity)
	await _rewind_until(func(): return false, 20)
	_check("rewinding further doesn't undo it", boss.hits == 1)
	p.teleport(Transform3D(Basis(), Vector3(5, 0.1, 5)))

	# --- Hits 2 and 3 ---
	for n in 2:
		boss._volley = 999.0
		await _until(func(): return boss.shard_ready(), 8.0)
		_check("climb %d has its blocks" % (n + 2), boss._climb.get_child_count()
				== boss.CLIMBS[n + 1].blocks.size() + boss.CLIMBS[n + 1].springs.size() + boss.CLIMBS[n + 1].stones.size())
		await _touch(boss, p)
		await _until(func(): return boss._mood == Stormcaller.Mood.HOLD, 2.0)
		await _wait(0.4)
		await _rewind_until(func(): return boss.hits == n + 2, 150)
		_check("hit %d" % (n + 2), boss.hits == n + 2)
		if n == 0:
			p.teleport(Transform3D(Basis(), Vector3(5, 0.1, 5)))
	_check("three hits beat it", boss.is_defeated and boss.hits_left() == 0)
	await _until(func(): return p.locked, 4.0)
	_check("the end is a shot of its own, with Tick safe on the arena", p.locked and not p.camera.current
			and absf(p.global_position.x) < 7.0 and absf(p.global_position.z) < 7.0)
	await _until(func(): return boss.is_finished, 15.0)
	_check("then Tick is free again, alive, with his own camera", not p.locked and not p.dead
			and p.camera.current and TimeManager.enabled)
	_check("it's gone, and the exit is open", not is_instance_valid(boss._body) and goal.visible and goal.monitoring)
	p.teleport(goal.global_transform)
	await _frames(30)
	_check("the exit completes the level", not GameState.timer_running)
	await _play_fight()
	_finish()


## Put Tick at the shard by hand, with no history from before.
func _touch(boss: Stormcaller, p: Player) -> void:
	p.teleport(Transform3D(Basis(), boss.shard_spot() + Vector3(0, -0.6, 0)))
	p.rewindable.clear_history()
	await _frames(3)


# ---------------------------------------------------------------- the bot

## Plays the fight from the start with key presses only: no teleports, no
## refilled meter. It dodges the rings, takes the springs when the next block
## will be there, jumps from block to block, touches the shard and rewinds
## after a human's reaction time.
func _play_fight() -> void:
	GameState.start_level(STORMCALLER)
	await _frames(30)
	var boss: Stormcaller = get_tree().get_first_node_in_group("boss")
	var p := get_tree().get_first_node_in_group("player") as Player
	var deaths := 0
	var was_dead := false
	var hit_times := []
	var grabs := 0
	var was_held := false
	var held := 0.0
	var rewind_for := 0.0
	var time := 0.0
	_step = 0
	while time < 300.0 and not boss.is_defeated and is_instance_valid(p):
		await _frames(1)
		if not is_instance_valid(boss) or not is_instance_valid(p):
			break
		time += 1.0 / 60.0
		if p.dead and not was_dead and boss._mood != Stormcaller.Mood.HOLD:
			deaths += 1
			rewind_for = 1.0             # back to well before it happened
		was_dead = p.dead
		if boss.hits > hit_times.size():
			hit_times.append(snappedf(time, 0.1))
		var holding := boss._mood == Stormcaller.Mood.HOLD
		if holding and not was_held:
			grabs += 1
		was_held = holding
		held = held + 1.0 / 60.0 if holding else 0.0
		rewind_for -= 1.0 / 60.0
		_key("rewind", held > 0.5 or rewind_for > 0.0)
		if "trace" in OS.get_cmdline_user_args() and Engine.get_physics_frames() % 15 == 0:
			print("TR %.2f at %s v %s floor %s step %d shard %s rew %s dead %s bolts %d meter %.1f" % [time, p.global_position.snappedf(0.1),
					p.velocity.snappedf(0.1), p.is_on_floor(), _step, boss.shard_ready(), TimeManager.is_rewinding, p.dead, boss._bolts.size(), TimeManager.meter])
		var go := _bot_goal(boss, p)
		go.y = 0.0
		go = (go * 1.5).limit_length(1.0)
		_steer("move_right", go.x)
		_steer("move_left", -go.x)
		_steer("move_back", go.z)
		_steer("move_forward", -go.z)
	for a in ["rewind", "move_left", "move_right", "move_forward", "move_back", "jump"]:
		Input.action_release(a)
	_check("the whole fight can be won with the keys alone", is_instance_valid(boss) and boss.is_defeated,
			"hits at %s s, %d times at the shard, %d deaths" % [hit_times, grabs, deaths])


## The stops of this phase's climb, in order: springs and blinking blocks.
func _stops(boss: Stormcaller) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var blocks: Array[Node3D] = []
	var springs: Array[Node3D] = []
	if boss._climb == null:
		return out
	for n in boss._climb.get_children():
		if n is BouncePad:
			springs.append(n)
		elif n is PhaseBlock:
			blocks.append(n)
	out.append(springs[0])
	for k in blocks.size():
		if k == blocks.size() - 1 and springs.size() > 1:
			out.append(springs[1])
		out.append(blocks[k])
	return out


## Will this stop be solid `from` to `to` seconds from now?
func _solid(n: Node3D, from: float, to: float) -> bool:
	if not n is PhaseBlock:
		return true
	var b := n as PhaseBlock
	var c := fposmod(b.t + from, b.on_time + b.off_time)
	return c < b.on_time - (to - from)


## Which way to walk now (and it presses Space itself).
func _bot_goal(boss: Stormcaller, p: Player) -> Vector3:
	var me := p.global_position
	var stops := _stops(boss)
	var jump := false
	var go := Vector3.ZERO
	var shard := boss.shard_spot()
	if stops.is_empty():
		return go
	# Where am I? Standing somewhere tells which stop comes next.
	if p.is_on_floor():
		_step = 0
		if me.y > 1.0:
			_step = -1                     # on a block of the climb before: step off it
			for k in stops.size():
				var d := stops[k].global_position - me
				if absf(d.x) < 1.9 and absf(d.z) < 1.9 and absf(d.y) < 0.7:
					_step = k + 1
	elif p.velocity.y > 12.0:
		# Just thrown up by a spring: on to the block after it.
		for k in stops.size():
			if stops[k] is BouncePad and Vector2(stops[k].global_position.x - me.x, stops[k].global_position.z - me.z).length() < 1.5:
				_step = k + 1
	var next: Node3D = stops[_step] if _step >= 0 and _step < stops.size() else null
	if not p.is_on_floor() and (_step < 0 or not boss.shard_ready() and next == null):
		go = Vector3(0, 0, 2) - me
	elif not p.is_on_floor():
		# In the air: to the next stop (hopping onto the first spring included).
		var to := next.global_position if next else shard
		go = to - me
		if next is PhaseBlock and me.y < 3.0 and p.velocity.y < 0.0:
			go = Vector3(me.x, 0, me.z).limit_length(5.0) - me       # missed it: land on the arena
		if next is PhaseBlock and _step > 1 and stops[_step - 1] is BouncePad and not _solid(next, 0.5, 0.9):
			go = stops[_step - 1].global_position - me
		jump = Input.is_action_pressed("jump") and p.velocity.y > 0.0
	elif _step < 0:
		go = Vector3(0, 0, 2) - me
	elif next == null:
		go = shard - me                                # on the last block: jump for the shard
		jump = boss.shard_ready() and Vector2(go.x, go.z).length() < 0.8
	elif _step == 0:
		# On the arena: wait beside the spring, go when the first block is right.
		go = next.global_position - me
		var ready := boss.shard_ready() and _solid(stops[1], 0.7, 1.6)
		if ready:
			jump = go.length() < 2.4              # a spring is a step up: hop onto it
		elif go.length() < 3.0:
			go = -go if go.length() < 2.4 else Vector3.ZERO
		# A ring nearby comes first.
		for b in boss._bolts:
			var away := me - (b.at as Vector3)
			away.y = 0.0
			if away.length() < Stormcaller.BOLT_RADIUS + 0.5:
				var inward := -me * Vector3(0.15, 0, 0.15)   # (and not over the edge)
				go = (away.normalized() if away.length() > 0.1 else Vector3.RIGHT) * 3.0 + inward
	else:
		# On a block or a stone: wait in the middle, then run and jump.
		var here := stops[_step - 1].global_position - me
		here.y = 0.0
		go = here
		if _solid(next, 0.4, 1.0):
			go = next.global_position - me
			var flat := Vector3(go.x, 0, go.z).normalized()
			jump = -here.dot(flat) > 0.9
	_key("jump", jump)
	return go


func _steer(action: String, f: float) -> void:
	if f > 0.05:
		Input.action_press(action, f)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _key(action: String, down: bool) -> void:
	if down and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not down and Input.is_action_pressed(action):
		Input.action_release(action)


# ---------------------------------------------------------------- helpers

func _finish() -> void:
	print("STORMCALLER TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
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
