class_name Level
extends Node3D
## Base script for every level. Put it on the level's root node.
##
## It: resets the rewind clock, places the player at the last checkpoint, and
## adds the in-game UI (HUD, post-process, pause and "level complete" screens),
## so a level scene only has to contain the world itself.

@export var level_title := "Test Room"
@export var kill_y := -25.0                 ## falling below this = death
@export_multiline var intro_hint := ""      ## shown when the level starts

const GameUIScript := preload("res://scripts/ui/game_ui.gd")

var player: Player


func _ready() -> void:
	GameState.kill_y = kill_y
	var fresh := GameState.on_level_loaded(scene_file_path)

	player = get_tree().get_first_node_in_group("player") as Player

	# Respawn at the last checkpoint (if any).
	if GameState.checkpoint_index >= 0:
		for cp in get_tree().get_nodes_in_group("checkpoint"):
			if cp.index <= GameState.checkpoint_index:
				cp.set_active(true, false)
			if cp.index == GameState.checkpoint_index and player:
				player.teleport(cp.get_spawn_transform())

	var ui := GameUIScript.new()
	ui.level_title = level_title
	add_child(ui)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	TimeManager.begin_level()

	# Straight after the opening cutscene, 1-1 starts with Tick's story. It
	# holds the controls, the HUD and the timer, and shows the intro hint itself
	# when it hands over.
	# Other levels may have a cutscene of their own the first time they start
	# (the "story" in GameState.LEVELS), which also holds everything and shows
	# the hint when it's done.
	var story_path := GameState.story_for(GameState.current_level) if fresh else ""
	if fresh and GameState.tick_story_pending:
		GameState.tick_story_pending = false
		var story := TickStory.new()
		story.hint = intro_hint
		add_child(story)
	elif story_path != "":
		var story: LevelCutscene = load(story_path).new()
		story.hint = intro_hint
		story.story_id = story_path
		add_child(story)
	elif fresh and intro_hint != "":
		GameState.show_hint.call_deferred(intro_hint)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.replaying != "":
		return                              # only here to watch its cutscene again
	if event.is_action_pressed("respawn"):
		GameState.respawn_at_checkpoint()   # R = back to the last checkpoint (timer keeps running)
	elif event.is_action_pressed("restart"):
		GameState.restart_level()           # U = restart the whole level from zero
