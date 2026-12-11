extends Node
## Shows the level editor for recording with Movie Maker: the title screen
## (unlocked), the list of levels, the editor with a sample level, and a test
## run of it.
##   Godot --path . res://tests/editor_shots.tscn --write-movie <dir>/f.png
##         --fixed-fps 2 --quit-after 28
## Never touches the save file; the sample level is deleted at the end.

const ID := "shots_sample_level"


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	for i in GameState.LEVELS.size():
		GameState.best_times[i] = 60.0       # the whole game beaten: the editor is open
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	var data := _sample()
	CustomLevels.save(data)

	tree.change_scene_to_file(GameState.TITLE_SCENE)
	await _seconds(2.0)
	tree.current_scene._open_levels()
	await _seconds(2.0)
	GameState.editor_level = data
	tree.change_scene_to_file(CustomLevels.EDITOR_SCENE)
	await _seconds(0.5)
	var ed := tree.current_scene as LevelEditor
	ed._cam.position = Vector3(14, 13, 8)
	ed._yaw = 0.75
	ed._pitch = -0.55
	ed._select("mover")
	await _seconds(3.0)
	ed._set_mode("edit")                    # the Edit tab, with the moving platform selected
	ed._set_sel({"list": "items", "index": 1})
	await _seconds(2.5)
	CustomLevels.play(data, "editor")
	CustomLevels.delete(ID)        # straight away: the recording may stop before the end
	await _seconds(3.5)
	GameState.editor_level = {}


## A small level: a start pad, a gap with a moving platform, crumbling tiles,
## spikes, a spring up to a ledge and the exit.
func _sample() -> Dictionary:
	var d := CustomLevels.new_level()
	d.id = ID
	d.name = "Sample run"
	d.world = 0
	d.blocks = [
		{"pos": [0, -0.5, 0], "size": [6, 1, 8], "mat": "ground"},
		{"pos": [0, -0.5, -16], "size": [6, 1, 8], "mat": "ground"},
		{"pos": [0, 1.5, -28], "size": [8, 1, 6], "mat": "ground_alt"},
		{"pos": [4.5, 0.5, -28], "size": [1, 4, 6], "mat": "wall"},
	]
	d.items = [
		{"type": "start", "pos": [0, 0, 2], "dir": 0},
		{"type": "mover", "pos": [0, 0, -6], "dir": 0},
		{"type": "spikes", "pos": [0, 0, -15], "dir": 0},
		{"type": "crumble", "pos": [-2, 0, -19], "dir": 0},
		{"type": "bounce", "pos": [2, 0, -19], "dir": 0},
		{"type": "checkpoint", "pos": [0, 0, -13], "dir": 0},
		{"type": "exit", "pos": [0, 2, -29], "dir": 0},
	]
	return d


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout
