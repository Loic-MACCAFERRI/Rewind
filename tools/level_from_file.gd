extends Node
## Turns a level file exported from the level editor (a ".rwlevel", see
## CustomLevels.export_file) into a level scene like the game's own, ready to
## add to the story:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tools/level_from_file.tscn -- "<file>.rwlevel" res://levels/level_38.tscn
## (A scene, not a "-s" script: the level's player needs the game's autoloads,
## and those only load when a scene runs.)
##
## It builds the level the same way playing it in the editor does
## (CustomLevels.build), so it plays exactly the same. Then, because it's now
## a story level, it gets the distant clock tower on the horizon (the editor's
## levels go without it). It also prints what's in the level, to check.
##
## What it does NOT do, because those are choices: add the level to
## GameState.LEVELS (which world, where in the order, its description), give it
## an intro hint, or place its "Objects/Goal" in the order the story expects.
## That's done by hand afterwards, and levels_test then checks every level.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[1].begins_with("res://") or not args[1].ends_with(".tscn"):
		printerr("Usage: res://tools/level_from_file.tscn -- <level file> res://levels/level_NN.tscn")
		get_tree().quit(1)
		return
	var text := FileAccess.get_file_as_string(args[0])
	var raw = JSON.parse_string(text)
	if raw is Dictionary and raw.get("level") is Dictionary:
		raw = raw.level
	# The same checks as importing it in the game, and it must be playable
	# (a start and an exit).
	var data := CustomLevels.sanitize(raw)
	if data.is_empty():
		printerr("Not a playable level (no start or exit, or not a level file): ", args[0])
		get_tree().quit(1)
		return
	data.id = args[1].get_file().get_basename()          # the Scenery's seed comes from it
	var root := CustomLevels.build(data)
	(root.get_node("Scenery") as Node).set("distant_tower", true)
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	var err := ResourceSaver.save(packed, args[1])
	if err != OK:
		printerr("Couldn't save ", args[1], " (error ", err, ")")
		get_tree().quit(1)
		return
	var kinds := {}
	for it in data.items:
		kinds[it.type] = int(kinds.get(it.type, 0)) + 1
	print("Saved %s: \"%s\", world %d, %d blocks, things %s" % [args[1], data.name,
			int(data.world) + 1, data.blocks.size(), kinds])
	get_tree().quit()
