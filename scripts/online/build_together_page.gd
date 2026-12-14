class_name BuildTogetherPage
extends Control
## "Build together" page, opened from the list of your levels (LevelList):
## host a room for one of your levels, or join someone's room with its code.
## Then the editor opens, in the room (see BuildRoom and LevelEditor).
##
## Needs an account with a confirmed email (the same as for uploading): the
## room's rules check who you are, and show your name to the others.

signal closed

var _body: VBoxContainer
var _message: Label
var _levels: OptionButton
var _level_ids: Array[String] = []
var _code: LineEdit
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP           # the page under it can't be clicked
	add_child(UIStyle.backdrop(true))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.custom_minimum_size.x = 620
	UIStyle.pin(col, Vector2(0, 0), Vector2(104, 96))
	add_child(col)
	col.add_child(UIStyle.caption("Level editor"))
	col.add_child(UIStyle.heading("Build together", 44))
	var intro := UIStyle.label(tr("Up to %d players build one level at the same time. Everyone keeps a copy in their own levels.") \
			% BuildRoom.MAX_PLAYERS, "body", 16, UIStyle.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(620, 0)
	col.add_child(intro)
	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	col.add_child(gap)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	col.add_child(_body)
	_message = UIStyle.label("", "body", 16, UIStyle.MUTED)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(620, 56)
	col.add_child(_message)

	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(104, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)
	_show()


## The page for where you are: not set up, not signed in, already in a room,
## or ready to host or join.
func _show() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	if not Online.configured():
		_say("Online building isn't set up in this copy of the game yet. FIREBASE_SETUP.md explains how.", UIStyle.MUTED)
		return
	if not Online.signed_in():
		_say("You need an account to build with others (the same one as for uploading).", UIStyle.MUTED)
		_body.add_child(_wide("Sign in", _open_account))
		return
	if Online.room != null and Online.room.active:
		_body.add_child(_wide(tr("Back to room %s") % Online.room.code, _enter))
		return

	# Host: one of your levels.
	_body.add_child(UIStyle.label("Host a room", "body_bold", 18))
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	_body.add_child(host_row)
	_levels = OptionButton.new()
	_levels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_levels.custom_minimum_size.y = 44
	_level_ids.clear()
	for data in CustomLevels.list():
		_levels.add_item(String(data.name))
		_level_ids.append(String(data.id))
	host_row.add_child(_levels)
	var host := _small("Host", _host)
	host_row.add_child(host)
	if _level_ids.is_empty():
		_levels.add_item("No levels yet: make one first")
		_levels.disabled = true
		host.disabled = true

	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	_body.add_child(gap)

	# Join: a code from a friend.
	_body.add_child(UIStyle.label("Join a room", "body_bold", 18))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_body.add_child(join_row)
	_code = LineEdit.new()
	_code.placeholder_text = "Room code"
	_code.max_length = BuildRoom.CODE_LENGTH
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.custom_minimum_size.y = 44
	_code.text_submitted.connect(func(_t): _join())
	join_row.add_child(_code)
	join_row.add_child(_small("Join", _join))
	_say(tr("Signed in as %s") % Online.account_name, UIStyle.DIM)


func _host() -> void:
	if _busy or _levels.selected < 0 or _level_ids.is_empty():
		return
	var data := CustomLevels.load_level(_level_ids[_levels.selected])
	if data.is_empty():
		return
	await _open_room(func(room: BuildRoom): return await room.create(data), "Opening a room…")


func _join() -> void:
	if _busy:
		return
	await _open_room(func(room: BuildRoom): return await room.join(_code.text), "Joining…")


## Make the room, let `start` host or join it, and go to the editor.
func _open_room(start: Callable, waiting: String) -> void:
	_busy = true
	_say(waiting, UIStyle.MUTED)
	var room := BuildRoom.new()
	Online.add_child(room)
	var r: Dictionary = await start.call(room)
	_busy = false
	if not r.ok:
		room.queue_free()
		if is_inside_tree():
			_say(r.error, UIStyle.DANGER)
		return
	Online.room = room
	_enter()


func _enter() -> void:
	GameState.editor_level = Online.room.level
	get_tree().change_scene_to_file(CustomLevels.EDITOR_SCENE)


func _open_account() -> void:
	var page := AccountPage.new()
	add_child(page)
	page.closed.connect(_show)


func _small(text: String, on_press: Callable) -> Button:
	var b := UIMenuButton.make(text, on_press, "panel")
	b.custom_minimum_size = Vector2(120, 44)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


func _wide(text: String, on_press: Callable) -> Button:
	var b := UIMenuButton.make(text, on_press, "panel")
	b.custom_minimum_size = Vector2(620, 50)
	return b


func _say(text: String, color: Color) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", color)


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()
