extends Node
## Test for The Sundial Sentinel (World 2 boss, level_32):
##   - the exit is hidden, the HUD shows a boss bar, boss music plays
##   - the shadow the game checks matches the real shadow (a ray to the sun)
##   - a flare kills you in the sun, and you live through it in the shadow
##   - rewinding turns the sun back with you, but never undoes a hit
##   - the rim is too high to jump onto, a lift takes you up, you can't fall off
##   - standing on the glowing plate while the shadow covers it is NOT a hit:
##     it asks you to rewind, and the rewind (dragging the sun back) is. And
##     the first two hits throw you off the rim, back onto the dial, where Tick
##     gets up and dusts off while the fight waits, then the next phase starts
##   - three hits: the sun sets, the exit appears and completes the level
##   Godot --headless --path . res://tests/sentinel_test.tscn

var _fails := 0
var _level: Node
var player: Player
var boss: SundialSentinel


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	TimeManager.meter = TimeManager.METER_MAX
	_level = load("res://levels/level_32.tscn").instantiate()
	add_child(_level)
	await _frames(10)
	player = _level.find_children("*", "Player", true, false)[0]
	boss = _level.find_children("*", "SundialSentinel", true, false)[0]
	var goal: GoalPortal = _level.find_children("*", "GoalPortal", true, false)[0]
	var c := boss.global_position

	_check("exit hidden at the start", not goal.visible and not goal.monitoring)
	_check("three hits to go", boss.hits_left() == 3)
	var bar_found := false
	for n in _level.get_children():
		if n.get("_boss_bar") != null:
			bar_found = true
	_check("HUD shows a boss bar", bar_found)
	_check("the sun starts at noon (short shadow)", boss._sun_height > 60.0)
	await _frames(90)
	_check("boss music plays", Sfx._music_player.stream == Sfx._boss_music and Sfx._boss_music != null)
	_check("the sun takes over the level's light", boss._light != null)

	# --- The shadow we check is the shadow you see ---
	await _frames(120)       # the sun is down from noon by now
	var space := player.get_world_3d().direct_space_state
	var d := boss.shadow_dir()
	var to_sun := boss._light.global_basis.z           # the light shines along -Z, so +Z points at the sun
	var agree := true
	var lifts: Array[RID] = []
	for m in _level.find_children("*", "MovingPlatform", true, false):
		lifts.append((m as CollisionObject3D).get_rid())
	for p in [Vector3(d.x, 0, d.y) * 6.0, Vector3(d.x, 0, d.y) * 11.0 + Vector3(-d.y, 0, d.x) * 1.4,
			Vector3(d.x, 0, d.y) * 14.75 + Vector3(0, 4.1, 0),
			Vector3(d.x, 0, d.y) * 6.0 + Vector3(-d.y, 0, d.x) * 3.0, -Vector3(d.x, 0, d.y) * 6.0]:
		var at: Vector3 = c + p + Vector3(0, 0.2, 0)
		var ray := PhysicsRayQueryParameters3D.create(at, at + to_sun * 60.0, 1)
		ray.exclude = lifts      # a passing lift can shade you too, but that's not the test
		var hit := space.intersect_ray(ray)
		var blocked := not hit.is_empty()
		if blocked != boss.in_shadow(at):
			agree = false
			print("   mismatch at ", p, " ray blocked: ", blocked, " by ", hit.get("collider"), " at ", hit.get("position"))
	_check("in_shadow() agrees with a ray to the sun", agree)

	# --- A flare in the sun kills, a rewind doesn't turn the sun back ---
	var died := false
	for i in 600:
		var sunny := c - Vector3(boss.shadow_dir().x, 0, boss.shadow_dir().y) * 6.0
		player.teleport(Transform3D(Basis(), sunny + Vector3(0, 0.1, 0)))
		await _frames(1)
		if player.dead:
			died = true
			break
	_check("a flare kills you in the sun", died)
	var angle_at_death := boss._sun_angle
	Input.action_press("rewind")
	await _frames(40)
	Input.action_release("rewind")
	await _frames(1)
	# angle_difference(from, to) is negative when `to` is behind `from`.
	_check("rewind turns the sun (and the shadow) back with you", angle_difference(angle_at_death, boss._sun_angle) < -0.05
			and not player.dead, "%.2f -> %.2f" % [angle_at_death, boss._sun_angle])

	# --- In the shadow you live through a flare ---
	var flares := 0
	var was_flare := false
	for i in 600:
		var shade := c + Vector3(boss.shadow_dir().x, 0, boss.shadow_dir().y) * 7.0
		player.teleport(Transform3D(Basis(), shade + Vector3(0, 0.1, 0)))
		await _frames(1)
		var is_flare := boss._sun == SundialSentinel.Sun.FLARE
		if was_flare and not is_flare:
			flares += 1
			if flares == 1:
				break
		was_flare = is_flare
	_check("the shadow keeps you safe through a flare", flares == 1 and not player.dead)

	# --- The rim: too high to jump onto, a lift takes you up, no falling off ---
	_freeze_sun()
	player.teleport(Transform3D(Basis(), c + Vector3(-11.5, 0.1, 0)))
	await _frames(5)
	Input.action_press("move_left")
	for i in 50:
		if i == 10:
			Input.action_press("jump")
		await _frames(1)
	Input.action_release("jump")
	Input.action_release("move_left")
	await _frames(20)
	_check("you can't jump onto the rim", player.global_position.y < 0.5, "at %s" % player.global_position)
	var lift: MovingPlatform = _level.find_children("*", "MovingPlatform", true, false)[0]
	var highest := 0.0
	for i in 320:
		if i < 4 or lift.global_position.y < 0.0:
			player.teleport(Transform3D(Basis(), lift.global_position + Vector3(0, 0.6, 0)))
		await _frames(1)
		highest = maxf(highest, player.global_position.y)
	_check("a lift carries you up to the rim", highest > 3.8, "highest %.2f" % highest)
	var top := c + Vector3(0, 5.0, 0)
	var out := PhysicsRayQueryParameters3D.create(top + Vector3(15.5, 0, 0), top + Vector3(18.5, 0, 0), player.collision_mask)
	_check("an invisible wall stops you falling off the rim", not space.intersect_ray(out).is_empty())

	# --- Hits: stand on the glowing plate in the shadow, then rewind ---
	for k in 3:
		for i in 400:
			if boss._target >= 0:
				break
			await _frames(1)
		_check("a plate lights up (%d)" % (k + 1), boss._target >= 0)
		var t := boss._target
		var plate := boss._plates[t].global_position
		player.teleport(Transform3D(Basis(), plate + Vector3(0, 0.15, 0)))
		await _frames(10)
		_check("standing there in the sun is not a hit", boss.hits == k)
		# Swing the sun round so the shadow points right at the plate.
		boss._sun_angle = boss._plate_angle(t) + PI
		await _frames(10)
		_check("plate in the shadow is not a hit yet, it asks for a rewind (%d)" % (k + 1),
				boss.hits == k and boss._ready_to_pull, "hits %d" % boss.hits)
		TimeManager.meter = TimeManager.METER_MAX
		Input.action_press("rewind")
		for i in 30:
			await _frames(1)
			if boss.hits == k + 1:
				break
		_check("rewinding there drags the sun back: a hit (%d)" % (k + 1), boss.hits == k + 1, "hits %d" % boss.hits)
		if k < 2:
			await _frames(3)
			_check("the throw waits while you still rewind", not player.animator.is_recovering())
		Input.action_release("rewind")
		await _frames(1)
		if k == 0:
			_check("a hit shakes the camera and the arena", player._shake > 0.0 and boss._quake > 0.0)
			await _frames(40)
			_check("...and cracks it", _count_cracks() > 10, "%d crack pieces" % _count_cracks())
		_check("a used plate is never chosen again", boss._used[t])
		if k < 2:
			# Thrown back down onto the dial, even holding "forward" to fight it.
			Input.action_press("move_forward")
			await _frames(60)
			Input.action_release("move_forward")
			var p := player.global_position - c
			_check("hit %d throws you down onto the dial" % (k + 1), player.is_on_floor() and p.y < 0.5
					and Vector2(p.x, p.z).length() < 12.0 and not player.dead,
					"at %s, %.1f m out" % [p, Vector2(p.x, p.z).length()])
			# He picks himself up; the fight waits for him.
			_check("Tick plays his get-up move", player.animator.is_recovering())
			_check("the fight pauses meanwhile (no plate, no flares)", boss._intermission
					and boss._target < 0 and boss._sun == SundialSentinel.Sun.CALM)
			var before := player.global_position
			Input.action_press("move_forward")
			await _frames(40)
			Input.action_release("move_forward")
			_check("no control while getting up", player.global_position.distance_to(before) < 0.3)
			for i in 400:
				if not boss._intermission:
					break
				await _frames(1)
			_check("the next phase starts once he's up", not boss._intermission and boss._target >= 0
					and not player.animator.is_recovering())
		if k == 0:
			Input.action_press("rewind")
			await _frames(30)
			Input.action_release("rewind")
			await _frames(5)
			_check("rewind doesn't undo a hit", boss.hits == 1)
		player.teleport(Transform3D(Basis(), c + Vector3(0, 0.1, 9)))
		await _frames(2)

	# --- Defeat ---
	_check("boss defeated", boss.is_defeated)
	_check("exit still hidden while the sun sets", not goal.monitoring)
	var most_chunks := 0
	for f in 900:
		if boss.is_finished:
			break
		most_chunks = maxi(most_chunks, boss.find_children("*", "RigidBody3D", false, false).size())
		await _frames(1)
	_check("the column breaks into falling chunks", most_chunks > 30, "%d chunks" % most_chunks)
	_check("its collision is gone", not is_instance_valid(boss._column_body))
	await _frames(150)          # the last chunks shrink away about 2 s after the exit opens
	_check("the chunks crumble away", boss.find_children("*", "RigidBody3D", false, false).is_empty())
	var lifts_still := true
	for m in _level.find_children("*", "MovingPlatform", true, false):
		var y0: float = m.global_position.y
		await _frames(10)
		if m.speed_scale > 0.001 or absf(m.global_position.y - y0) > 0.001:
			lifts_still = false
	_check("the lifts have glided to a stop", lifts_still)
	_check("the arena stops shaking where it stood", boss.position.is_equal_approx(boss._home))
	_check("sunset finishes", boss.is_finished)
	_check("the sun is down", boss._sun_height < 10.0, "%.1f deg" % boss._sun_height)
	_check("exit appears", goal.visible and goal.monitoring)
	await _frames(30)
	_check("music back to calm", Sfx._music_player.stream == Sfx._calm_music)
	player.teleport(goal.global_transform)
	await _frames(30)
	_check("exit completes the level", not GameState.timer_running)

	print("SENTINEL TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## Crack pieces: the boss's thin glowing slabs (0.04 m thick boxes).
func _count_cracks() -> int:
	var n := 0
	for m in boss.get_children():
		if m is MeshInstance3D and m.mesh is BoxMesh and is_equal_approx((m.mesh as BoxMesh).size.y, 0.04):
			n += 1
	return n


## Keep the sun calm for a while (so the rim checks aren't cut short by a flare).
func _freeze_sun() -> void:
	boss._sun = SundialSentinel.Sun.CALM
	boss._timer = 60.0


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
