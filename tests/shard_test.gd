extends Node
## Test for the hidden shards and the medals.
##
## The shards are PLAYED, one by one, with the real player and real key
## presses. In every level but the bosses', Tick:
##   1. leaps from solid ground (TimeShard.leap_from) and catches the shard;
##   2. steers back as hard as he can, and falls anyway: without a rewind
##      there's no way home (or it would be no secret);
##   3. rewinds, lands, and only then is the shard his.
## Also: a shard you die with goes back to its place, the save file keeps what
## you found, and the medal times make sense.
##   Godot --headless --path . res://tests/shard_test.tscn [-- <level numbers, 1 to 30>]

var _fails := 0
var _player: Player


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	GameState.best_times = {}
	GameState.shards = {}
	var wanted := Array(OS.get_cmdline_user_args()).map(func(a: String) -> int: return int(a))
	if wanted.is_empty() or wanted.has(1):
		_check_medals()
		_check_save()
		await _check_lost()
	for i in GameState.LEVELS.size():
		if wanted.is_empty() or wanted.has(i + 1):
			await _check_level(i)
	print("SHARD TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


# ---------------------------------------------------------------- the shards

func _check_level(i: int) -> void:
	var label := "%s %s" % [GameState.short_label(i), GameState.LEVELS[i].name]
	GameState.shards = {}
	await _open(i)
	var shards := get_tree().get_nodes_in_group("shard")
	if GameState.is_boss(i):
		_check(label + ": a boss hides no shard", shards.is_empty())
		return
	_check(label + ": one shard", shards.size() == 1, "found %d" % shards.size())
	if shards.size() != 1:
		return
	# Gold can't be faster than running straight to the exit.
	var goal: Node3D = get_tree().current_scene.find_children("*", "GoalPortal", true, false)[0]
	var straight := goal.global_position.distance_to(_player.global_position) / _player.max_speed
	_check(label + ": gold is possible on paper", Medals.time_for(i, Medals.GOLD) > straight * 1.3,
			"(%d s, %.1f s in a straight line)" % [Medals.time_for(i, Medals.GOLD), straight])

	var shard: TimeShard = shards[0]
	var caught := await _leap(shard)
	_check(label + ": it can be caught", caught, "missed by %.1f m" % _closest)
	if not caught:
		_release()
		return
	var alone := await _fall_home(shard)
	_check(label + ": no way back without a rewind", not alone and not GameState.shards.has(i))
	if alone:
		_release()
		return
	await _rewind_to(shard.leap_from)
	await _land(shard.leap_from, i)
	_check(label + ": rewind, land, and it's kept", GameState.shards.has(i) and shard.state == TimeShard.State.HOME,
			"(Tick at %s, dead %s)" % [_player.global_position, _player.dead])


var _closest := INF

## Run at the shard from leap_from, jump at the edge (or let a spring do it, or
## just drop when the shard is under the floor), and steer to it in the air.
func _leap(shard: TimeShard) -> bool:
	_closest = INF
	var from := shard.leap_from
	var to := shard.global_position
	_player.teleport(Transform3D(Basis.IDENTITY, from + Vector3.UP * 0.05))
	var out := Vector3(signf(to.x - from.x), 0, 0)
	var under := absf(to.x - from.x) < 1.0
	var left_ground := false
	Input.action_press("move_forward")
	for f in 150:
		var here := _player.global_position
		_closest = minf(_closest, (here + Vector3.UP * 0.6).distance_to(to))
		if shard.state == TimeShard.State.CARRIED:
			return true
		if _player.dead:
			return false
		if f > 3 and not _player.is_on_floor():
			left_ground = true
		var way := to - here if left_ground else out
		way.y = 0.0
		if left_ground and way.length() < 0.25:
			Input.action_release("move_forward")
		else:
			Input.action_press("move_forward")
			_face(way)
		if not under and not left_ground and _edge_ahead(here, out):
			Input.action_press("jump")
		await _frames(1)
	return false


func _edge_ahead(here: Vector3, way: Vector3) -> bool:
	var at := here + way * 0.45 + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN, 1 | 4, [_player.get_rid()])
	return _player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Steer back to where he came from until he lands (true) or dies (false).
func _fall_home(shard: TimeShard) -> bool:
	Input.action_release("jump")
	Input.action_press("move_forward")
	for f in 240:
		var way := shard.leap_from - _player.global_position
		way.y = 0.0
		_face(way)
		await _frames(1)
		if _player.dead:
			break
		if _player.is_on_floor():
			return true
	_release()
	return false


## Hold the rewind key until he's back over the ground he left.
func _rewind_to(from: Vector3) -> void:
	Input.action_press("rewind")
	for f in TimeManager.MAX_FRAMES:
		await _frames(1)
		var p := _player.global_position
		if p.y > from.y - 0.05 and absf(p.x - from.x) < 0.5 and not _player.dead:
			break
	_release()


## The rewind gives him back the speed he had, towards the void: steer the
## other way, and stop on the ground (beside the spring, if there's one).
func _land(from: Vector3, level: int) -> void:
	var out := signf(_player.velocity.x)
	var spring := not get_tree().current_scene.find_children("*", "BouncePad", true, false).is_empty()
	var spot := from + Vector3(-out * (1.7 if spring else 0.3), 0, 0)
	for f in 150:
		var way := spot - _player.global_position
		way.y = 0.0
		# Brake in time: at this speed he needs v² / 2a metres to stop.
		var speed := _player.velocity * Vector3(1, 0, 1)
		var braking := speed.dot(way) > 0.0 and speed.length_squared() / 60.0 > way.length()
		if way.length() > 0.2 or speed.length() > 1.0:
			_face(-speed if braking or way.length() <= 0.2 else way)
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		await _frames(1)
		if GameState.shards.has(level):
			break
	_release()


## Caught but never brought back: the level reloads, and it's in its place.
func _check_lost() -> void:
	await _open(0)
	var shard: TimeShard = get_tree().get_first_node_in_group("shard")
	var place := shard.global_position
	await _leap(shard)
	await _fall_home(shard)
	for f in 400:
		await _frames(1)
		var now := get_tree().get_first_node_in_group("shard") as TimeShard
		if now != null and now != shard:
			shard = now
			break
	_check("a shard you die with goes back to its place", shard.state == TimeShard.State.WAITING
			and shard.global_position.is_equal_approx(place) and GameState.shards.is_empty())


# ---------------------------------------------------------------- medals, save

func _check_medals() -> void:
	_check("a medal time for every level", Medals.GOLD_TIMES.size() == GameState.LEVELS.size())
	_check("medals: 20 s, 30 s and 50 s in 1-1", Medals.earned(0, 20.0) == Medals.GOLD
			and Medals.earned(0, 20.01) == Medals.SILVER and Medals.earned(0, 30.01) == Medals.BRONZE
			and Medals.earned(0, 50.01) == Medals.NONE)
	_check("medals: no time, no medal", Medals.earned(0, -1.0) == Medals.NONE)


func _check_save() -> void:
	GameState.shards = {2: true, 17: true}
	GameState.best_times = {2: 26.5}
	var text := GameState.to_config().encode_to_text()
	GameState.shards = {}
	GameState.best_times = {}
	var cfg := ConfigFile.new()
	cfg.parse(text)
	GameState.from_config(cfg)
	_check("the save file keeps the shards", GameState.shards == {2: true, 17: true} and GameState.best_times == {2: 26.5})
	GameState.shards = {}
	GameState.from_config(ConfigFile.new())
	_check("a save from before the shards still loads", GameState.shards.is_empty())
	GameState.best_times = {}


# ---------------------------------------------------------------- helpers

func _open(i: int) -> void:
	_release()
	GameState.start_level(i)
	await _frames(30)
	_player = get_tree().get_first_node_in_group("player")


func _face(way: Vector3) -> void:
	_player.cam_yaw.rotation.y = atan2(-way.x, -way.z)


func _release() -> void:
	for a in ["move_forward", "jump", "rewind"]:
		Input.action_release(a)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
