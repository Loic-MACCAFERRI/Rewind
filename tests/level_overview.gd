extends Node
## Screenshots every level from high above (to check layouts by eye), from the
## side, from the player's start (to check each world's look) and from behind
## the exit, looking on, and from the start looking back. Needs a window:
##   Godot --path . res://tests/level_overview.tscn -- <output folder> [first index] [last index]

var _out := "user://level_overview"


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred(int(args[1]) if args.size() > 1 else 0,
			int(args[2]) if args.size() > 2 else GameState.LEVELS.size() - 1)


func _run(first: int, last: int) -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	for i in range(first, last + 1):
		GameState.start_level(i)
		await _frames(30)
		var level := tree.current_scene
		for ui in level.find_children("*", "CanvasLayer", false, false):
			ui.visible = false
		await _frames(30)
		await _shot("%02d_start" % (i + 1))

		# Fit a camera above the whole level.
		var box := AABB()
		var first_box := true
		for n in level.find_children("*", "VisualInstance3D", true, false):
			# Skip the background (decor columns, World 1's landscape): frame the path only.
			if n.name.begins_with("Decor") or n.name.begins_with("Preview") or n is Decal or n is Light3D or _in_scenery(n):
				continue
			var b: AABB = n.global_transform * n.get_aabb()
			box = b if first_box else box.merge(b)
			first_box = false
		var c := box.get_center()
		var span := maxf(box.size.z, box.size.x)
		var cam := Camera3D.new()
		level.add_child(cam)
		cam.global_position = c + Vector3(span * 0.55, span * 0.75, span * 0.1)
		cam.look_at(c)
		cam.fov = 50
		cam.far = 1000
		cam.current = true
		await _frames(5)
		await _shot("%02d_overview" % (i + 1))
		# From the side, a little below the path: what holds the platforms up.
		cam.global_position = c + Vector3(box.size.x / 2.0 + 7.0, -3.0, span * 0.3)   # inside the gorge, short of the cliffs
		cam.look_at(c + Vector3(0, -4.0, 0))
		await _frames(3)
		await _shot("%02d_side" % (i + 1))
		# From just behind the exit, looking on: what lies ahead (World 2's arena).
		var goals := level.find_children("*", "GoalPortal", true, false)
		if not goals.is_empty():
			var g := (goals[0] as Node3D).global_position
			cam.global_position = g + Vector3(2.5, 5.0, 6.0)    # above and beside the portal, so it doesn't hide the view
			cam.look_at(g + Vector3(0, 4.0, -40.0))
			await _frames(3)
			await _shot("%02d_end" % (i + 1))
		# From the start, looking back: where the previous level ended.
		var player := level.get("player") as Node3D
		if player:
			var p := player.global_position
			cam.global_position = p + Vector3(1.5, 2.5, -3.0)
			cam.look_at(p + Vector3(0, 1.0, 30.0))
			await _frames(3)
			await _shot("%02d_back" % (i + 1))
	tree.quit()


func _in_scenery(n: Node) -> bool:
	while n:
		if n is Scenery:
			return true
		n = n.get_parent()
	return false


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	print("saved ", shot_name)
