class_name DebugMenu
extends Control
## Debug save editor (title screen, F3; only in debug builds, e.g. when you run
## the game from the editor). Lets you change the save file by hand:
##   - which levels are unlocked
##   - which are completed, and their best times
## plus quick actions (unlock all, complete all, unlock cutscenes, reset). Every change is
## written to the save file at once, like the settings page.
##
## How progress is stored (see GameState): `unlocked` is a COUNT, "the first N
## levels IN PLAY ORDER can be played" (a boss is played after its world's 5
## levels even though it is listed last), and `best_times` maps a level index
## to its best time.
## A level counts as completed when it has a best time.

signal closed

const DEFAULT_TIME := 60.0     ## best time given to a level ticked "completed"

var _rows: Array[Dictionary] = []   ## per level: {"index", "open": UIToggle, "done": UIToggle, "time": LineEdit}
var _summary: Label
var _unlocked_label: Label


func _ready() -> void:
	theme = UIStyle.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UIStyle.backdrop(false))

	# Heading.
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	UIStyle.pin(head, Vector2(0, 0), Vector2(80, 40))
	add_child(head)
	head.add_child(UIStyle.caption("Debug", UIStyle.DANGER))
	head.add_child(UIStyle.heading("Save editor", 44))
	_summary = UIStyle.label("", "body", 15, UIStyle.MUTED)
	head.add_child(_summary)

	# Top right: the unlocked counter and the quick actions.
	var tools := VBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	UIStyle.pin(tools, Vector2(1, 0), Vector2(-80, 44), Control.GROW_DIRECTION_BEGIN)
	add_child(tools)
	var counter := HBoxContainer.new()
	counter.add_theme_constant_override("separation", 8)
	counter.alignment = BoxContainer.ALIGNMENT_END
	var what := UIStyle.label("Levels unlocked", "body", 15, UIStyle.MUTED)
	what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	counter.add_child(what)
	counter.add_child(_small_button("−", 36, func(): _set_unlocked(GameState.unlocked - 1)))
	_unlocked_label = UIStyle.label("", "heading", 22)
	_unlocked_label.custom_minimum_size.x = 76
	_unlocked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	counter.add_child(_unlocked_label)
	counter.add_child(_small_button("+", 36, func(): _set_unlocked(GameState.unlocked + 1)))
	tools.add_child(counter)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.add_child(_small_button("Unlock all", 112, _unlock_all))
	actions.add_child(_small_button("Complete all", 124, _complete_all))
	actions.add_child(_small_button("Unlock cutscenes", 156, _unlock_cutscenes))
	actions.add_child(_small_button("Reset", 80, _reset, UIStyle.DANGER))
	tools.add_child(actions)

	# The level list: two columns of worlds, scrolling if it doesn't fit.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.anchor_right = 1.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 80
	scroll.offset_right = -80
	scroll.offset_top = 172
	scroll.offset_bottom = -88
	add_child(scroll)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cols)
	var half := ceili(GameState.WORLDS.size() / 2.0)
	for c in 2:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 16)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		for w in range(c * half, mini((c + 1) * half, GameState.WORLDS.size())):
			col.add_child(_world_card(w))

	# Footer.
	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(80, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)
	var hints := UIStyle.footer_hints([["Enter", "Set time"], ["Esc", "Back"]])
	UIStyle.pin(hints, Vector2(1, 1), Vector2(-80, -40), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	add_child(hints)

	_refresh()


# ---------------------------------------------------------------- building


## One panel per world: a header, column titles, then a row per level.
func _world_card(w: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, UIStyle.PANEL_BORDER, 12, 1, 16))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)

	var info: Dictionary = GameState.WORLDS[w]
	var top := HBoxContainer.new()
	var title := UIStyle.label("World %d · %s" % [w + 1, info.name], "heading", 20)
	title.add_theme_color_override("font_color", info.accent)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	for t in [["Open", 52], ["Done", 52], ["Best time", 112]]:
		var l := UIStyle.label(t[0], "body", 13, UIStyle.DIM)
		l.custom_minimum_size.x = t[1]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_SHRINK_END
		top.add_child(l)
	v.add_child(top)

	for i in GameState.world_levels(w):
		v.add_child(_level_row(i, info.accent))
	return panel


func _level_row(i: int, accent: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 36
	var num := UIStyle.label(GameState.short_label(i), "label", 15, accent)
	num.custom_minimum_size.x = 44
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(num)
	var name_l := UIStyle.label(GameState.LEVELS[i].name, "body", 16)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_l.clip_text = true
	row.add_child(name_l)

	var open := UIToggle.new()
	# Opening a level opens everything before it in play order; closing it
	# closes everything after it.
	var pos := GameState.position_of(i)
	open.toggled.connect(func(on: bool): _set_unlocked(pos + 1 if on else pos))
	row.add_child(_centered(open, 52))
	var done := UIToggle.new()
	done.toggled.connect(func(on: bool): _set_done(i, on))
	row.add_child(_centered(done, 52))

	var time := LineEdit.new()
	time.custom_minimum_size = Vector2(112, 32)
	time.alignment = HORIZONTAL_ALIGNMENT_CENTER
	time.placeholder_text = "--:--.--"
	time.add_theme_font_override("font", UIStyle.font("label"))
	time.add_theme_font_size_override("font_size", 15)
	time.add_theme_color_override("font_color", UIStyle.TEXT)
	time.add_theme_color_override("font_placeholder_color", UIStyle.DIM)
	time.add_theme_stylebox_override("normal", UIStyle.box(UIStyle.KEY_BG, UIStyle.KEY_BORDER, 6, 1, 6))
	time.add_theme_stylebox_override("focus", UIStyle.box(UIStyle.KEY_BG, UIStyle.ACCENT, 6, 1, 6))
	time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	time.tooltip_text = "Best time: 72.4 or 1:12.40. Empty = not completed."
	time.text_submitted.connect(func(_t): _set_time(i, time.text); time.release_focus())
	time.focus_exited.connect(func(): _set_time(i, time.text))
	row.add_child(time)

	_rows.append({"index": i, "open": open, "done": done, "time": time})
	return row


func _centered(c: Control, width: float) -> CenterContainer:
	var box := CenterContainer.new()
	box.custom_minimum_size.x = width
	box.add_child(c)
	return box


func _small_button(text: String, width: float, on_press: Callable, ink := UIStyle.TEXT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 36)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIStyle.font("body_bold"))
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("normal", UIStyle.box(Color(0, 0, 0, 0), UIStyle.KEY_BORDER, 8, 1, 10))
	b.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.SURFACE, UIStyle.MUTED, 8, 1, 10))
	b.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 1, 10))
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.pressed.connect(func(): Sfx.play("click", -8.0, 0.0))
	b.pressed.connect(on_press)
	return b


# ---------------------------------------------------------------- editing

func _set_unlocked(n: int) -> void:
	GameState.unlocked = clampi(n, 1, GameState.LEVELS.size())
	_commit()


func _set_done(i: int, on: bool) -> void:
	if on:
		GameState.best_times[i] = GameState.best_times.get(i, DEFAULT_TIME)
		# Beating a level opens the next one, as in the real game.
		GameState.unlocked = maxi(GameState.unlocked, mini(GameState.position_of(i) + 2, GameState.LEVELS.size()))
	else:
		GameState.best_times.erase(i)
	_commit()


## Read a typed time: "72.4" (seconds) or "1:12.40" (minutes:seconds).
## Empty clears the best time. Anything else is ignored.
func _set_time(i: int, text: String) -> void:
	text = text.strip_edges()
	if text == "" or text == "--:--.--":
		if GameState.best_times.has(i):
			_set_done(i, false)
		return
	var t := -1.0
	var parts := text.split(":")
	if parts.size() == 1 and parts[0].is_valid_float():
		t = parts[0].to_float()
	elif parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_float():
		t = parts[0].to_int() * 60.0 + parts[1].to_float()
	if t <= 0.0:
		_refresh()    # not a time: show the stored value again
		return
	GameState.best_times[i] = t
	GameState.unlocked = maxi(GameState.unlocked, mini(GameState.position_of(i) + 2, GameState.LEVELS.size()))
	_commit()


func _unlock_all() -> void:
	_set_unlocked(GameState.LEVELS.size())


func _complete_all() -> void:
	for i in GameState.LEVELS.size():
		if not GameState.best_times.has(i):
			GameState.best_times[i] = DEFAULT_TIME
	GameState.unlocked = GameState.LEVELS.size()
	_commit()


## Mark every cutscene as seen, so they're all on the title screen's Cutscenes
## page. The other side of it: a cutscene plays by itself only the first time,
## so none will play during the levels any more (Reset brings that back).
func _unlock_cutscenes() -> void:
	GameState.intro_seen = true               # the opening and Tick's story
	for level in GameState.LEVELS:
		if level.has("story"):
			GameState.stories_seen[level.story] = true
		if level.has("ending"):
			GameState.stories_seen["ending_" + level.ending] = true
	_commit()


func _reset() -> void:
	GameState.clear_save()
	_refresh()


func _commit() -> void:
	GameState.save_progress()
	_refresh()


## Show the current progress in every row (without rebuilding the page).
func _refresh() -> void:
	var total := 0.0
	for k in GameState.best_times:
		total += GameState.best_times[k]
	var frontier: int = GameState.play_order[mini(GameState.unlocked, GameState.play_order.size()) - 1]
	_summary.text = "%d / %d completed  ·  playable up to %s  ·  total %s  ·  %d cutscenes" % [
			GameState.best_times.size(), GameState.LEVELS.size(),
			GameState.level_label(frontier),
			UIStyle.time_text(total) if not GameState.best_times.is_empty() else "--:--.--",
			CutsceneList.seen().size()]
	_unlocked_label.text = "%d / %d" % [GameState.unlocked, GameState.LEVELS.size()]
	for r in _rows:
		var i: int = r.index
		(r.open as UIToggle).on = GameState.is_unlocked(i)
		(r.done as UIToggle).on = GameState.best_times.has(i)
		var edit := r.time as LineEdit
		if not edit.has_focus():
			edit.text = UIStyle.time_text(GameState.best_times[i]) if GameState.best_times.has(i) else ""


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
