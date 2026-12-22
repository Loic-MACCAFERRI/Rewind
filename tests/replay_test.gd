extends Node
## Test for the Cutscenes page (CutsceneList) and GameState.replay, and for the
## bridge that grows back on the map after a boss:
##   - only the cutscenes already seen are listed, in story order
##   - each kind, watched again, plays and then comes back to the page, played to
##     the end or skipped; it unlocks nothing and changes nothing in the save
##   - starting a level afterwards is a normal start
##   - after a boss, the new island's bridge rises before its padlock opens
##   Godot --headless --path . res://tests/replay_test.tscn

const MEMORY := "res://scripts/ui/memory_first_steps.gd"
const BOSS := "res://scripts/ui/regulator_intro.gd"
const ARRIVAL := "res://scripts/ui/noon_arrival.gd"

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = true
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# --- The list ---
	GameState.intro_seen = false
	GameState.stories_seen = {}
	_check("a new game lists nothing", CutsceneList.seen().is_empty())
	GameState.intro_seen = true
	GameState.stories_seen = {ARRIVAL: true, MEMORY: true, BOSS: true, "ending_fake": true, "ending_true": true}
	var ids := CutsceneList.seen().map(func(c: Dictionary) -> String: return c.id)
	_check("only what was seen, in story order",
			ids == ["intro", "tick", MEMORY, BOSS, ARRIVAL, "ending_fake", "ending_true"], str(ids))

	# --- Watching again ---
	var before := [GameState.unlocked, GameState.best_times.duplicate(), GameState.stories_seen.duplicate()]
	for id: String in ids:
		var label := id.get_file().get_basename()
		GameState.replay(id)
		await _frames(20)
		_check(label + ": it plays", not _on_page() and GameState.replaying == id)
		# Several presses: a skip has steps in the endings (the credits jam first).
		for k in 40:
			if _on_page():
				break
			await _esc()
		_check(label + ": skipped, back on the page", _on_page() and GameState.replaying == "")
	# One of each sort to its own end.
	for id: String in [MEMORY, BOSS, "tick"]:
		GameState.replay(id)
		await _frames(20)
		Engine.time_scale = 10.0
		var until := Time.get_ticks_msec() + 20000
		while not _on_page() and Time.get_ticks_msec() < until:
			await tree.process_frame
		Engine.time_scale = 1.0
		_check(id.get_file().get_basename() + ": to its end, back on the page", _on_page())
	_check("nothing in the save changed",
			before == [GameState.unlocked, GameState.best_times, GameState.stories_seen])
	GameState.start_level(3)
	await _frames(10)
	_check("a normal start afterwards: no cutscene, Tick can move", GameState.timer_running
			and not (tree.get_first_node_in_group("player") as Player).locked)

	# --- The bridge ---
	GameState.best_times = {0: 9.0, 1: 9.0, 2: 9.0, 3: 9.0, 4: 9.0, 30: 9.0}
	GameState.unlocked = 7
	GameState.current_level = 30
	GameState.just_unlocked = 5
	GameState.goto_map()
	await _frames(20)
	var map := tree.current_scene.get_child(-1) as WorldMap
	var world := map._map
	_check("the bridge to High Noon isn't there yet", world.has_new_bridge()
			and not world._unlock_stones.any(func(s: Node3D) -> bool: return s.visible))
	var stones: Array = world._unlock_stones.duplicate()
	for i in 1200:
		if not map._unlocking and not map._moving:
			break
		await _frames(1)
	_check("every stone has risen into place", stones.all(func(s: Node3D) -> bool: return s.visible and absf(s.position.y) < 0.01))
	_check("the padlock is gone", not is_instance_valid(world._unlock_lock))
	_check("and Tick walked across", map.current == 5, "on %d" % map.current)

	print("REPLAY TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


func _on_page() -> bool:
	var s := get_tree().current_scene
	return s != null and s.get_child_count() > 0 and s.get_child(-1) is CutsceneList


func _esc() -> void:
	var e := InputEventAction.new()
	e.action = "ui_cancel"
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(15)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
