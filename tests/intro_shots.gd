extends Node
## Photographs a story cutscene at set moments (to check each shot by eye).
## Needs a window:
##   Godot --path . res://tests/intro_shots.tscn -- <output folder>          the opening
##   Godot --path . res://tests/intro_shots.tscn -- <output folder> story    Tick's story (in 1-1)

const INTRO_TIMES := [4.0, 12.0, 20.0, 27.0, 31.5, 33.6, 36.5, 41.0, 44.3, 45.0, 48.0, 58.0, 62.5, 66.0]
const STORY_TIMES := [2.5, 5.0, 9.0, 14.0, 22.0, 26.0, 29.5, 31.2, 32.4, 35.0, 40.0, 44.0, 48.0, 55.0, 61.0, 64.5, 67.0]

var _out := "user://intro_shots"
var _story := false


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	GameState.intro_seen = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	_story = args.size() > 1 and args[1] == "story"
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	# Add the scene beside this node (changing scene would free this one too).
	var tree := get_tree()
	if _story:
		var dummy := Node.new()
		tree.root.add_child(dummy)
		tree.current_scene = dummy
		GameState.tick_story_pending = true
		GameState.start_level(0)
	else:
		var intro: Node = load("res://scenes/menus/intro.tscn").instantiate()
		tree.root.add_child(intro)
		tree.current_scene = intro
	var start := Time.get_ticks_msec()
	var prefix := "story" if _story else "intro"
	for t: float in (STORY_TIMES if _story else INTRO_TIMES):
		while (Time.get_ticks_msec() - start) / 1000.0 < t:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out.path_join("%s_%05.1f.png" % [prefix, t]))
		print("saved ", t)
	get_tree().quit()
