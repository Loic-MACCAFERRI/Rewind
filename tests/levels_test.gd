extends Node
## Smoke test for EVERY level in GameState.LEVELS:
##   - the level loads and the player lands on solid ground at the start
##   - there is exactly one goal, and checkpoints are numbered 1, 2, 3...
##   - standing on each checkpoint is safe (solid ground, nothing kills you)
##   - touching the goal completes the level
##   - every level's landscape (Scenery, in its world's theme) is built, have nothing you can bump into,
##     its lifts, tiles, boxes, doors and plates wear its stone, and its tower clock runs
##     backwards while you rewind
##   - in World 2 the Sentinel's arena stands ahead of every exit, closer each level
## It does not prove a level can be beaten by playing it: that still needs a human.
##   Godot --headless --path . res://tests/levels_test.tscn

var _fails := 0
var _arena_gaps: Array[float] = []   # World 2: exit -> Sentinel arena model, level by level


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	for i in GameState.LEVELS.size():
		var label := "%s %s" % [GameState.level_label(i), GameState.LEVELS[i].name]
		GameState.start_level(i)
		await _frames(60)
		var player: Player = tree.get_first_node_in_group("player")
		_check(label + ": starts on solid ground", player != null and player.is_on_floor() and not player.dead)

		var scenery: Scenery = tree.current_scene.get_node_or_null("Scenery")
		# Every level has its world's landscape, one theme per world.
		# (World 7, the Great Clock, stands above the clouds: the "sky" theme.)
		var themes := ["gorge", "desert", "night", "machine", "sky", "eclipse", "sky"]
		_check(label + ": has its landscape", scenery != null and scenery.get_node_or_null("Land") != null)
		_check(label + ": the right landscape", scenery != null
				and scenery.theme == themes[GameState.LEVELS[i].world])
		if scenery:
			_check(label + ": the bottom of the world is below the kill height",
					scenery.river_y < GameState.kill_y - 5.0, "river %.1f kill %.1f" % [scenery.river_y, GameState.kill_y])
		if scenery:
			_check(label + ": the landscape has no collision",
					scenery.find_children("*", "CollisionObject3D", true, false).is_empty())
		if scenery:
			# Its platforms wear the gorge's stone (gold ones stay gold).
			var restyled := true
			for m: MovingPlatform in tree.current_scene.find_children("*", "MovingPlatform", true, false):
				var gold: bool = m.get_node("Rewindable").time_immune
				if not gold and not (m.get_node("Mesh") as MeshInstance3D).material_override is ShaderMaterial:
					restyled = false
			for c: CrumblingPlatform in tree.current_scene.find_children("*", "CrumblingPlatform", true, false):
				if not c._mat is ShaderMaterial:
					restyled = false
			for b: PushableBox in tree.current_scene.find_children("*", "PushableBox", true, false):
				if not b.get_node("Rewindable").time_immune and not (b.get_node("Mesh") as MeshInstance3D).material_override is ShaderMaterial:
					restyled = false
			for d: Door in tree.current_scene.find_children("*", "Door", true, false):
				if not d.get_node("Rewindable").time_immune and not (d.get_node("Mesh") as MeshInstance3D).material_override is ShaderMaterial:
					restyled = false
			for p: PressurePlate in tree.current_scene.find_children("*", "PressurePlate", true, false):
				if not p._idle is ShaderMaterial or not p._lit is ShaderMaterial:
					restyled = false
			_check(label + ": lifts, tiles, boxes, doors and plates are restyled", restyled)
		if scenery and scenery.distant_tower:      # the boss level has none: you're inside it
			var before := scenery._clock
			TimeManager.is_rewinding = true      # one frame of "rewinding", by hand
			scenery._process(0.1)
			TimeManager.is_rewinding = false
			_check(label + ": the tower clock runs back while you rewind", scenery._clock < before)

		var goals := tree.current_scene.find_children("*", "GoalPortal", true, false)
		if scenery and scenery.theme == "desert" and scenery.distant_tower and goals.size() == 1:
			_check(label + ": the Sentinel's arena stands ahead", scenery._landmark != Vector3.INF
					and scenery._landmark.z < (goals[0] as Node3D).global_position.z)
			_arena_gaps.append((goals[0] as Node3D).global_position.distance_to(scenery._landmark))
		_check(label + ": one goal", goals.size() == 1, "found %d" % goals.size())

		var cps := tree.get_nodes_in_group("checkpoint")
		var indices := []
		for cp in cps:
			indices.append(cp.index)
		indices.sort()
		var expected := range(1, cps.size() + 1)
		_check(label + ": checkpoints numbered 1..n", indices == expected, str(indices))

		# Stand on each checkpoint for a second.
		for cp in cps:
			player.teleport(cp.get_spawn_transform())
			await _frames(60)
			_check(label + ": checkpoint %d is safe" % cp.index,
					player.is_on_floor() and not player.dead and not TimeManager.is_frozen,
					"pos %s" % player.global_position)
			if player.dead:
				break

		# A boss level hides its exit until the boss is beaten: beat it first.
		var boss := tree.get_first_node_in_group("boss")
		if boss:
			_check(label + ": exit hidden during the fight", not (goals[0] as Node3D).visible)
			boss._defeat()
			for f in 900:              # the defeat animation takes a few seconds
				if boss.is_finished:
					break
				await _frames(1)
		if goals.size() == 1 and not player.dead:
			player.teleport((goals[0] as Node3D).global_transform)
			await _frames(30)
			_check(label + ": goal completes the level", not GameState.timer_running)
		tree.paused = false

	var closer := _arena_gaps.size() == 5
	for k in range(1, _arena_gaps.size()):
		closer = closer and _arena_gaps[k] < _arena_gaps[k - 1]
	_check("World 2: the Sentinel's arena gets closer every level", closer, str(_arena_gaps))

	print("LEVELS TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
		print("FAIL  %s  %s" % [what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
