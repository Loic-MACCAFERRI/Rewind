class_name LevelList
extends Control
## "Level editor" page of the title screen: your own levels, newest first,
## each with Edit, Play and Delete, and a button for a new one. It only opens
## once the whole game is beaten (GameState.game_beaten()).
##
## Edit and New open the editor scene (LevelEditor) with the level in
## GameState.editor_level. Play builds the level and plays it; "Quit to menu"
## then comes back to this page (GameState.custom_return = "levels").
##
## Export saves a level as a ".rwlevel" file in Documents/Rewind Runner/Levels
## (CustomLevels.export_file), and Import level brings such files back in:
## to move levels between computers, or to hand one over to be made part of
## the game.

signal closed

var _rows: VBoxContainer
var _confirm := ""            ## the id whose Delete was pressed once (press again to delete)
var _deleted := {}            ## the level just deleted, kept so Undo can bring it back
var _message: Label           ## how an upload went
var _uploading := false
var _account: Button          ## "Sign in to upload" / "Signed in as ..."


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UIStyle.backdrop(true))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	UIStyle.pin(col, Vector2(0, 0), Vector2(104, 96))
	col.custom_minimum_size.x = 1072      # (the screen minus its 104 px margins)
	add_child(col)
	col.add_child(UIStyle.caption("Build your own levels"))
	var top := HBoxContainer.new()
	col.add_child(top)
	var title := UIStyle.heading("Level editor", 44)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	if Online.configured():
		_account = UIStyle.back_link(_open_account)
		top.add_child(_account)
		_show_account()
	_message = UIStyle.label("", "body", 15, UIStyle.MUTED)
	_message.custom_minimum_size.y = 28
	col.add_child(_message)

	# New level, and (if online is set up) Build together beside it.
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	col.add_child(buttons)
	var create := UIMenuButton.make("New level", _new_level, "panel", "N")
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(create)
	var import := UIMenuButton.make("Import level", _pick_files, "panel", "I")
	import.custom_minimum_size.x = 290
	buttons.add_child(import)
	if Online.configured():
		var together := UIMenuButton.make("Build together", _build_together, "panel", "B")
		together.custom_minimum_size.x = 320
		buttons.add_child(together)
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 16
	col.add_child(gap2)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1072, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_fill()

	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(104, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)
	create.grab_focus.call_deferred()


func _fill() -> void:
	for c in _rows.get_children():
		c.queue_free()
	if not _deleted.is_empty():
		_rows.add_child(_undo_row())
	var levels := CustomLevels.list()
	if levels.is_empty():
		_rows.add_child(UIStyle.label("No levels yet. Make one with New level.", "body", 17, UIStyle.DIM))
		return
	for data in levels:
		_rows.add_child(_row(data))


## One level: its name and world, then Edit, Play and Delete.
func _row(data: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, UIStyle.PANEL_BORDER, 10, 1, 14))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	panel.add_child(h)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(text)
	var title := UIStyle.label(String(data.name), "body_bold", 18)
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED    # the maker's own words
	text.add_child(title)
	var world: Dictionary = GameState.WORLDS[clampi(int(data.get("world", 0)), 0, GameState.WORLDS.size() - 1)]
	# Cleared = finished in this exact version (CustomLevels.is_cleared): only
	# then can it be uploaded.
	var cleared := tr("cleared in %s") % UIStyle.time_text(CustomLevels.clear_time(data)) \
			if CustomLevels.is_cleared(data) else tr("not cleared yet")
	var online := " · " + tr("online") if data.has("online_id") else ""
	var info := UIStyle.caption("%s · %s, %s · %s%s" % [tr(world.name),
		UIStyle.count(data.blocks.size(), "%d block", "%d blocks"),
		UIStyle.count(data.items.size(), "%d thing", "%d things"), cleared, online])
	text.add_child(info)
	# With five buttons (longer in French), the name and the details give way:
	# they end in "…" rather than push the row off the screen.
	for l: Label in [title, info]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 0
		l.tooltip_text = l.text
		l.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(_small("Edit", func(): _edit(data)))
	var play := _small("Play", func(): _play(data))
	play.disabled = CustomLevels.problem(data) != ""
	play.tooltip_text = CustomLevels.problem(data)
	h.add_child(play)
	if Online.configured():
		var up := _small("Upload", func(): _upload(data))
		if data.has("online_id"):
			up.text = "UPLOADED"
			up.disabled = true
			up.tooltip_text = "To change it online: remove it on the community page, then upload again"
		elif not CustomLevels.is_cleared(data):
			up.disabled = true
			up.tooltip_text = "Finish a test run of this version first (Play, or Test in the editor)"
		h.add_child(up)
	h.add_child(_small("Export", func(): _export(data)))
	var id := String(data.id)
	h.add_child(_small("Sure?" if _confirm == id else "Delete", func(): _delete(id)))
	return panel


## "<name> deleted" with an Undo button, at the top of the list. Only the
## last deleted level can come back, and only until you leave this page.
func _undo_row() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.SURFACE, UIStyle.PANEL_BORDER, 10, 1, 14))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	panel.add_child(h)
	var text := UIStyle.label(tr("\"%s\" deleted") % String(_deleted.name), "body", 17, UIStyle.MUTED)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(text)
	h.add_child(_small("Undo", _undo_delete))
	return panel


func _undo_delete() -> void:
	if _deleted.is_empty():
		return
	CustomLevels.save(_deleted)     # the same id: it's back where it was in the list
	_deleted = {}
	_fill()


func _small(text: String, on_press: Callable) -> Button:
	var b := UIMenuButton.make(text, on_press, "panel")
	b.custom_minimum_size = Vector2(100, 44)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


## Upload to the community levels: needs an account (the page opens if
## you're not signed in) and a cleared level; Online.upload does the rest.
func _upload(data: Dictionary) -> void:
	if _uploading:
		return
	if not Online.signed_in():
		_open_account()
		return
	_uploading = true
	_say("Uploading…", UIStyle.MUTED)
	var r := await Online.upload(data)
	_uploading = false
	if not is_inside_tree():
		return
	_say("Uploaded! It's on the community page now" if r.ok else r.error, UIStyle.GREEN if r.ok else UIStyle.DANGER)
	_fill()


func _open_account() -> void:
	var page := AccountPage.new()
	add_child(page)
	page.closed.connect(func():
		_fill()
		_show_account())


func _show_account() -> void:
	_account.text = (tr("Signed in as %s") % Online.account_name) if Online.signed_in() else tr("Sign in to upload")


func _say(text: String, color: Color) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", color)


## Save the level as a file, and show it in the file explorer (so you can
## copy it somewhere: a USB stick, an email...).
func _export(data: Dictionary) -> void:
	var path := CustomLevels.export_file(data)
	if path == "":
		_say("Couldn't save the file", UIStyle.DANGER)
		return
	_say(tr("Saved to %s") % path, UIStyle.GREEN)
	if DisplayServer.get_name() != "headless":
		OS.shell_show_in_file_manager(path)


## Windows' own "Open" window, to pick one or more level files.
func _pick_files() -> void:
	DirAccess.make_dir_recursive_absolute(CustomLevels.export_dir)
	var dialog := FileDialog.new()
	dialog.use_native_dialog = true
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	dialog.title = tr("Import level")
	dialog.filters = PackedStringArray(["*.%s ; %s" % [CustomLevels.FILE_EXT, tr("Rewind Runner level")],
			"*.json ; JSON"])
	dialog.current_dir = CustomLevels.export_dir
	dialog.files_selected.connect(func(paths: PackedStringArray) -> void:
		import_files(paths)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


## Add the levels in these files to your list (each as a new level).
func import_files(paths: PackedStringArray) -> void:
	var added := 0
	for p in paths:
		if not CustomLevels.import_file(p).is_empty():
			added += 1
	if added == paths.size():
		_say(UIStyle.count(added, "Imported %d level", "Imported %d levels"), UIStyle.GREEN)
	elif added > 0:
		_say(tr("Imported %d of %d files (the others aren't levels)") % [added, paths.size()], UIStyle.DANGER)
	else:
		_say("That file isn't a Rewind Runner level", UIStyle.DANGER)
	_fill()


## Host or join a room, to build a level with other players.
func _build_together() -> void:
	var page := BuildTogetherPage.new()
	add_child(page)
	page.closed.connect(_fill)


func _new_level() -> void:
	var data := CustomLevels.new_level()
	CustomLevels.save(data)
	_edit(data)


func _edit(data: Dictionary) -> void:
	GameState.editor_level = data
	get_tree().change_scene_to_file(CustomLevels.EDITOR_SCENE)


func _play(data: Dictionary) -> void:
	if CustomLevels.problem(data) == "":
		CustomLevels.play(data, "levels")


## Delete asks once ("Sure?"), then deletes on the second press.
func _delete(id: String) -> void:
	if _confirm == id:
		_deleted = CustomLevels.load_level(id)   # kept in memory, for Undo
		CustomLevels.delete(id)
		_confirm = ""
	else:
		_confirm = id
	_fill()


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()
	elif event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode == KEY_Z:
		get_viewport().set_input_as_handled()
		_undo_delete()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_N:
		get_viewport().set_input_as_handled()
		_new_level()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_I:
		get_viewport().set_input_as_handled()
		_pick_files()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B \
			and Online.configured():
		get_viewport().set_input_as_handled()
		_build_together()
