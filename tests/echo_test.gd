extends Node
## Test for The Echo (World 6's boss, scripts/bosses/echo.gd):
##   - it's in the game as World 6's last level, with a boss bar of 3 and its
##     exit hidden
##   - it only wakes once Tick moves, then walks exactly where he was 3 s before
##   - standing still lets it catch him; a rewind saves him, and doesn't kill
##     him again on the spot, but leaves a shade, which kills too and fades away
##   - the Echo isn't rewound
##   - the light misses when it isn't on the ring (and the switch works again)
##   - the whole fight can be won with the keys alone (_play_fight)
##   - the last hit plays the dawn: the exit opens, and the sky's own file is
##     left alone
##   Godot --headless --path . res://tests/echo_test.tscn

const ECHO := 35             ## its index in GameState.LEVELS

## How the bot beats each phase: [where to go, seconds to stay there].
const ROUTES := [
	[[Vector3(-5, 0, 0), 0.8], [Vector3(5, 0, 0), 1.8], [Vector3(5, 0, 6), 0.0], [Vector3(-5, 0, 6), 0.0]],
	[[Vector3(5.2, 0, -4), 0.0], [Vector3(0, 0, -6), 0.8], [Vector3(5.2, 0, 0), 0.0], [Vector3(0, 0, 6), 1.8],
		[Vector3(-6, 0, 4), 0.0], [Vector3(-6, 0, -4), 0.0]],
	[[Vector3(-5.5, 0, -4), 0.7], [Vector3(5.5, 0, -4), 0.7], [Vector3(0, 0, 5.5), 1.8], [Vector3(-7, 0, 5), 0.0]],
]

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
	var sky_before: Color = (load("res://environment/world_6_env.tres") as Environment).sky.sky_material.sky_top_color

	_check("it's a boss in World 6", GameState.is_boss(ECHO) and GameState.world_of(ECHO) == 5)
	_check("played after 6-5, before the Keeper of Dawn", GameState.next_of(29) == ECHO and GameState.next_of(ECHO) == 36,
			"%d, %d" % [GameState.next_of(29), GameState.next_of(ECHO)])
	GameState.start_level(ECHO)
	await _frames(10)
	var boss: Echo = tree.get_first_node_in_group("boss")
	var p := tree.get_first_node_in_group("player") as Player
	_check("the Echo's arena is there", boss != null and p != null)
	if boss == null:
		_finish()
		return
	var goal := boss.get_node(boss.goal) as Area3D
	_check("three hits to go, exit hidden", boss.hits_left() == 3 and not goal.visible)

	# --- It follows ---
	await _wait(4.0)
	_check("it doesn't wake while Tick hasn't moved", boss.ghosts.is_empty() and not p.dead)
	p.teleport(Transform3D(Basis(), Vector3(7, 0.05, 6)))
	var were: Array[Vector3] = []
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	Input.action_press("move_left")
	for i in 30:
		await _frames(1)
		were.append(p.global_position)
	Input.action_press("jump")
	for i in 25:
		await _frames(1)
		were.append(p.global_position)
	Input.action_release("jump")
	Input.action_release("move_left")
	var off := 0.0
	await _frames(180 - were.size())
	_check("3 s later it's there", boss.ghosts.size() == 1)
	if boss.ghosts.is_empty():
		_finish()
		return
	for at in were:
		off = maxf(off, boss.ghosts[0].global_position.distance_to(at))
		await _frames(1)
	_check("it walks where Tick walked, jump included", off < 0.25, "%.2f m off" % off)

	# --- It catches him; a rewind saves him and leaves a shade ---
	await _until(func(): return p.dead, 5.0)
	_check("standing still, it catches him", p.dead)
	var echo_at := boss.ghosts[0].global_position
	await _wait(1.0)
	_check("it waits while he's dead", boss.ghosts[0].global_position.distance_to(echo_at) < 0.01)
	var index_before := boss._track.size()
	await _rewind(60)
	_check("a rewind saves him", not p.dead and boss._track.size() >= index_before)
	_check("and leaves a shade behind", boss.shades.size() == 1)
	await _frames(30)
	_check("without killing him again on the spot", not p.dead)
	p.teleport(Transform3D(Basis(), Vector3(-7, 0.05, -7)))
	await _rewind(10)
	_check("a tiny rewind leaves nothing", boss.shades.size() == 1)
	await _wait(1.2)
	p.teleport(Transform3D(Basis(), boss.shades[0].node.global_position))
	boss.shades[0].node.apart = true
	await _frames(2)
	_check("touching a shade kills", p.dead)
	await _rewind(20)
	boss.shades[0].left = 0.05
	var n := boss.shades.size()
	await _frames(10)
	_check("a shade fades away", boss.shades.size() == n - 1)

	# --- The light, with nobody on the ring ---
	p.teleport(Transform3D(Basis(), boss.phase().button + Vector3(0, 0.05, 0)))
	await _frames(3)
	_check("the switch starts the light", boss.light == Echo.Light.FUSE)
	p.teleport(Transform3D(Basis(), Vector3(6, 0.05, 6)))
	await _until(func(): return boss.light == Echo.Light.RECHARGE, 3.0)
	_check("nothing on the ring: no hit", boss.hits == 0 and boss.light == Echo.Light.RECHARGE,
			"hits %d, light %d, dead %s, Echo at %s" % [boss.hits, boss.light, p.dead, boss.ghosts.map(func(g): return g.global_position)])
	p.teleport(Transform3D(Basis(), Vector3(-6, 0.05, 6)))      # (the Echo is on its way)
	await _until(func(): return boss.light == Echo.Light.READY, 3.0)
	_check("the switch works again", boss.light == Echo.Light.READY)

	await _play_fight(sky_before)
	_finish()


# ---------------------------------------------------------------- the bot

## Plays the fight from the start with key presses only: no teleports and no
## rewinds. It follows ROUTES, and jumps the sweeper when it comes close.
func _play_fight(sky_before: Color) -> void:
	GameState.start_level(ECHO)
	await _frames(30)
	var boss: Echo = get_tree().get_first_node_in_group("boss")
	var p := get_tree().get_first_node_in_group("player") as Player
	var goal := boss.get_node(boss.goal) as Area3D
	var hit_times := []
	var flares := 0
	var was := Echo.Light.READY
	var time := 0.0
	var stop := 0
	var stay := 0.0
	while time < 120.0 and not boss.is_defeated and not p.dead:
		await _frames(1)
		time += 1.0 / 60.0
		if boss.light == Echo.Light.FLARE and was != Echo.Light.FLARE:
			flares += 1
		was = boss.light
		if boss.hits > hit_times.size():
			hit_times.append(snappedf(time, 0.1))
			stop = 0
			stay = 0.0
			if boss.is_defeated:
				break
		var route: Array = ROUTES[boss.hits]
		var go: Vector3 = (route[stop][0] as Vector3) - p.global_position
		go.y = 0.0
		if go.length() < 0.5:
			stay += 1.0 / 60.0
			if stay >= route[stop][1]:
				stop = (stop + 1) % route.size()
				stay = 0.0
		go = (go * 2.0).limit_length(1.0)
		_steer("move_right", go.x)
		_steer("move_left", -go.x)
		_steer("move_back", go.z)
		_steer("move_forward", -go.z)
		if "trace" in OS.get_cmdline_user_args() and Engine.get_physics_frames() % 15 == 0:
			print("TR %.2f %s stop %d light %d %.1f echoes %s" % [time, p.global_position.snappedf(0.1), stop, boss.light, boss._light_t,
					boss.ghosts.map(func(g): return g.global_position.snappedf(0.1))])
	for a in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(a)
	_check("the whole fight can be won with the keys alone, without rewinding", boss.is_defeated,
			"hits at %s s, %d flashes of light, dead %s" % [hit_times, flares, p.dead])
	if not boss.is_defeated:
		return
	await _until(func(): return p.locked, 3.0)
	_check("the end is a shot of its own", p.locked and not p.camera.current)
	await _until(func(): return boss.is_finished, 20.0)
	_check("then Tick is free again, with his own camera", not p.locked and not p.dead
			and p.camera.current and TimeManager.enabled)
	_check("the Echo is gone and the exit is open", boss.ghosts.is_empty() and goal.visible and goal.monitoring)
	_check("the sky has turned to dawn", boss._day > 0.99 and boss._env.sky.sky_material.sky_top_color.b > 0.6)
	_check("but World 6's own sky hasn't changed",
			(load("res://environment/world_6_env.tres") as Environment).sky.sky_material.sky_top_color.is_equal_approx(sky_before))
	p.teleport(goal.global_transform)
	await _frames(30)
	_check("the exit completes the level", not GameState.timer_running)


func _steer(action: String, f: float) -> void:
	if f > 0.05:
		Input.action_press(action, f)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


# ---------------------------------------------------------------- helpers

func _finish() -> void:
	print("ECHO TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


func _rewind(frames: int) -> void:
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	await _frames(frames)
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
