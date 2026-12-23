class_name LevelCompleteScreen
extends Control
## Shown when you step into the portal: your time, your best, the medal it's
## worth, whether you found the shard, and what next.

var title := ""
var time := 0.0
var best := 0.0
var new_best := false

var _first: Button


func _ready() -> void:
	theme = UIStyle.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(PauseMenu.blur_layer())

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 440
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.97), UIStyle.PANEL_BORDER, 14, 1, 32))
	UIStyle.pin(panel, Vector2(0.5, 0.5), Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	panel.add_child(v)

	var where := "%s · %s" % [GameState.level_label(), title] if GameState.current_level >= 0 else title
	v.add_child(UIStyle.caption(where))
	v.add_child(UIStyle.heading("Level complete", 40))
	var gap := Control.new()
	gap.custom_minimum_size.y = 16
	v.add_child(gap)

	var times := HBoxContainer.new()
	times.add_theme_constant_override("separation", 40)
	times.add_child(_stat(UIStyle.time_text(time), "your time", UIStyle.TEXT))
	if GameState.flew_this_run:
		# Debug fly mode was used (see Player.flying): the time wasn't saved.
		times.add_child(_stat("Not saved", "flown in debug mode", UIStyle.DANGER))
	elif new_best:
		times.add_child(_stat("New best", "previous record beaten", UIStyle.GREEN))
	else:
		times.add_child(_stat(UIStyle.time_text(best), "best time", UIStyle.MUTED))
	v.add_child(times)
	if GameState.current_level >= 0:
		_rewards(v)

	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 24
	v.add_child(gap2)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	v.add_child(buttons)
	if GameState.current_level >= 0:
		# A level of the game always ends on the world map: there's no "next
		# level" button. You walk to the next level yourself, and the map
		# shows it unlocking (WorldMap._play_unlock).
		buttons.add_child(UIMenuButton.make("Back to the map", GameState.goto_map, "panel", "Enter"))
		buttons.add_child(UIMenuButton.make("Retry", GameState.restart_level, "panel", UIStyle.key_for("restart")))
	else:
		# Your own levels go back where they came from (editor, lists).
		buttons.add_child(UIMenuButton.make("Retry", GameState.restart_level, "panel", UIStyle.key_for("restart")))
		buttons.add_child(UIMenuButton.make(GameState.quit_label(), GameState.goto_title, "panel"))
	_first = buttons.get_child(0)
	_first.grab_focus.call_deferred()


## The three medals and their times, what's left to beat, and the shard.
func _rewards(v: VBoxContainer) -> void:
	var level := GameState.current_level
	var medal := Medals.earned(level, GameState.best_times.get(level, -1.0))
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	v.add_child(gap)
	v.add_child(UIBadge.medal_row(level, medal))
	var small := Control.new()
	small.custom_minimum_size.y = 8
	v.add_child(small)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	v.add_child(line)
	if GameState.is_boss(level):
		return                             # a boss hides no shard
	var found := GameState.shards.has(level)
	line.add_child(UIBadge.make(true, UIStyle.GOLD, found))
	line.add_child(UIStyle.label("Shard found" if found else "A shard is still hidden here", "body", 15,
			UIStyle.TEXT if found else UIStyle.DIM))


func _stat(value: String, what: String, color: Color) -> VBoxContainer:
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", 0)
	s.add_child(UIStyle.label(value, "heading", 34, color))
	s.add_child(UIStyle.label(what, "body", 14, UIStyle.DIM))
	return s


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		GameState.restart_level()
