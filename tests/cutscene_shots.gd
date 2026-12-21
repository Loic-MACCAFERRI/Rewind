extends Node
## Screenshots of the level cutscenes (LevelCutscene), a few per cutscene, to
## look at them without playing. Needs a window:
##   Godot --path . --resolution 1280x720 res://tests/cutscene_shots.tscn -- <output folder> [en|fr] [level index ...]
## With no level given, it shoots every level that has a "story". Files are
## named <level index>_<n>.png. The cutscenes run twice as fast as in the game.
## (To record one cutscene frame by frame instead, see story_shots.gd.)

const TIMES := [2.5, 8.0, 14.0, 20.0, 27.0, 34.0, 41.0, 46.0]   ## seconds into each cutscene

var _out := ""


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = true
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://story_shots"
	if args.size() > 1:
		TranslationServer.set_locale(args[1])
	var levels := []
	for a in args.slice(2):
		levels.append(int(a))
	if levels.is_empty():
		for i in GameState.LEVELS.size():
			if GameState.LEVELS[i].has("story"):
				levels.append(i)
	_run.call_deferred(levels)


func _run(levels: Array) -> void:
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	DirAccess.make_dir_recursive_absolute(_out)
	for index in levels:
		GameState.stories_seen = {}
		GameState.start_level(index)
		await get_tree().process_frame
		Engine.time_scale = 2.0
		var t0 := Time.get_ticks_msec()
		for n in TIMES.size():
			while Time.get_ticks_msec() - t0 < TIMES[n] * 500.0:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_out.path_join("%02d_%d.png" % [index, n + 1]))
		Engine.time_scale = 1.0
	get_tree().quit()
