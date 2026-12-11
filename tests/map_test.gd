extends Node
## World map logic test: walking, locked spots, switching worlds, playing.
##   Godot --headless --path . res://tests/map_test.tscn

var _fails := 0


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# Fake progress: world 1 and its boss (LEVELS index 30) and 2-1 beaten, 2-2
	# open, the rest locked. `unlocked` counts in play order: 1-1..1-5, 1-B,
	# 2-1, 2-2 = 8.
	GameState.best_times = {0: 70.0, 1: 70.0, 2: 70.0, 3: 70.0, 4: 70.0, 30: 70.0, 5: 70.0}
	GameState.unlocked = 8
	tree.change_scene_to_file("res://scenes/menus/title_screen.tscn")
	while tree.current_scene == null or tree.current_scene == dummy:
		await tree.process_frame
	tree.current_scene._open_select()
	await _frames(5)
	var map: WorldMap = tree.current_scene.get_child(-1)

	_check("opens on the first unbeaten level", map.current == 6, "on %d" % map.current)
	_check("locked spot blocks the path", not map._step(1) and map.current == 6)
	_check("can walk back", map._step(-1))
	await _walk_done(map)
	_check("arrived on the previous spot", map.current == 5 and map._tick.position.distance_to(map._map.pad_position(5)) < 0.01)
	map._step(-1)
	await _walk_done(map)
	_check("crossed the bridge to world 1's boss", map.current == 30 and GameState.world_of(map.current) == 0,
			"on %d" % map.current)
	map._step(-1)
	await _walk_done(map)
	_check("boss spot leads back to 1-5", map.current == 4)
	map._switch_world(2)
	_check("locked world can't be picked", map.current == 4)
	map._switch_world(1)
	_check("Q / E jump to that world's next level", map.current == 6, "on %d" % map.current)

	# A key press picks the path direction from where it heads on screen.
	await _frames(30)
	var d_left := map._dir_for(Vector2.LEFT)
	_check("left arrow walks back along the path", d_left == -1, "dir %d" % d_left)

	map._play()
	await _frames(int((WorldMap.HOP_TIME + 0.6) * 60))
	_check("Enter starts the level", GameState.current_level == 6
			and tree.current_scene.scene_file_path == GameState.LEVELS[6].path,
			tree.current_scene.scene_file_path)

	print("MAP TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	tree.quit(_fails)


func _walk_done(map: WorldMap) -> void:
	for i in 600:
		if not map._moving:
			return
		await get_tree().process_frame


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
