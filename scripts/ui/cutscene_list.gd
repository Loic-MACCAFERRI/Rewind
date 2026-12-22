class_name CutsceneList
extends Control
## "Cutscenes" page of the title screen: every story cutscene you've seen, in
## the order of the story, to watch again. The ones you haven't seen aren't
## listed (not even as "???": a hidden World 7 line would spoil the fake ending).
##
## Watching one is GameState.replay(id): it plays in its own scene or level as
## usual, then comes back here (GameState.end_replay) instead of going on.

signal closed

## The memories' and endings' titles. The other cutscenes are called after
## their boss or their world.
const TITLES := {
	"memory_first_steps": "Wound up",
	"memory_noon": "One minute of noon",
	"memory_night": "Run down",
	"memory_big_key": "The big key",
	"memory_tomorrow": "Tomorrow",
	"memory_good_night": "Good night",
	"ending_fake": "The end?",
	"ending_true": "Good morning",
}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UIStyle.backdrop(true))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	UIStyle.pin(col, Vector2(0, 0), Vector2(104, 96))
	col.custom_minimum_size.x = 1072      # (the screen minus its 104 px margins)
	add_child(col)
	col.add_child(UIStyle.caption("The story so far"))
	col.add_child(UIStyle.heading("Cutscenes", 44))
	var note := UIStyle.label("Cutscenes you haven't seen yet aren't listed.", "body", 15, UIStyle.MUTED)
	note.custom_minimum_size.y = 36
	col.add_child(note)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1072, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true            # the keys and a gamepad scroll it too
	col.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var focus: Button = null
	for c in seen():
		var b := UIMenuButton.make("", GameState.replay.bind(c.id), "panel")
		b.text = ("%s   ·   %s" % [tr(c.title), tr(c.kind)]).to_upper()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED    # (just translated)
		rows.add_child(b)
		# Coming back from watching one: stay on it.
		if focus == null or c.id == GameState.last_replayed:
			focus = b
	if focus:
		focus.grab_focus.call_deferred()
	else:
		rows.add_child(UIStyle.label("Nothing here yet.", "body", 17, UIStyle.DIM))

	var back := UIStyle.back_link(closed.emit)
	UIStyle.pin(back, Vector2(0, 1), Vector2(104, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)


## The cutscenes seen so far, in story order: [{id, title, kind}].
static func seen() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if GameState.intro_seen:
		out.append({"id": "intro", "title": "The Great Clock", "kind": "Opening"})
		out.append({"id": "tick", "title": "Tick", "kind": "Opening"})
	for i in GameState.play_order:
		var level: Dictionary = GameState.LEVELS[i]
		var path: String = level.get("story", "")
		if path != "" and GameState.stories_seen.has(path):
			var file := path.get_file().get_basename()
			if TITLES.has(file):
				out.append({"id": path, "title": TITLES[file], "kind": "Memory"})
			elif level.get("boss", false):
				out.append({"id": path, "title": level.name, "kind": "Boss"})
			else:
				out.append({"id": path, "title": GameState.WORLDS[level.world].name, "kind": "Arrival"})
		var ending := "ending_" + String(level.get("ending", ""))
		if GameState.stories_seen.has(ending):
			out.append({"id": ending, "title": TITLES[ending], "kind": "Ending"})
	return out


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
