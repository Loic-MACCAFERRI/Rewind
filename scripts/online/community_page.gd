class_name CommunityPage
extends Control
## "Community levels" page of the title screen: the newest levels people have
## uploaded, with Play, Report and (for your own) Remove. Anyone can browse
## and play without an account; reporting needs one.
##
## Playing downloads the level (Online.get_level, which checks it with
## CustomLevels.sanitize), builds it and plays it; quitting comes back here
## (GameState.custom_return = "community").

signal closed

var _rows: VBoxContainer
var _message: Label
var _account: Button
var _confirm := ""                ## the id whose Remove was pressed once
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UIStyle.backdrop(true))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.custom_minimum_size.x = 820
	UIStyle.pin(col, Vector2(0, 0), Vector2(104, 64))
	add_child(col)
	col.add_child(UIStyle.caption("Levels made by players"))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 28)
	col.add_child(top)
	var title := UIStyle.heading("Community levels", 44)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_account = UIStyle.back_link(_open_account)
	top.add_child(_account)
	var refresh := UIStyle.back_link(_load)
	refresh.text = "Refresh"
	top.add_child(refresh)

	_message = UIStyle.label("", "body", 16, UIStyle.MUTED)
	_message.custom_minimum_size.y = 32
	col.add_child(_message)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(820, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)

	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(104, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)
	Online.account_changed.connect(_show_account)
	_show_account()
	_load()


func _show_account() -> void:
	_account.text = (tr("Signed in as %s") % Online.account_name) if Online.signed_in() else tr("Sign in")
	_account.visible = Online.configured()


func _load() -> void:
	if _busy:
		return
	if not Online.configured():
		_say("Online levels aren't set up in this copy of the game yet. FIREBASE_SETUP.md explains how.", UIStyle.MUTED)
		return
	_busy = true
	_say("Loading…", UIStyle.MUTED)
	var r := await Online.list_levels()
	_busy = false
	if not is_inside_tree():
		return
	for c in _rows.get_children():
		c.queue_free()
	if not r.ok:
		_say(r.error, UIStyle.DANGER)
		return
	_say("" if not r.levels.is_empty() else "No levels yet. Make one in the level editor and upload it!", UIStyle.MUTED)
	for info in r.levels:
		_rows.add_child(_row(info))


func _row(info: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, UIStyle.PANEL_BORDER, 10, 1, 14))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	panel.add_child(h)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(text)
	var title := UIStyle.label(info.name, "body_bold", 18)
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED    # the maker's own words
	text.add_child(title)
	var world: Dictionary = GameState.WORLDS[info.world]
	text.add_child(UIStyle.caption(tr("by %s · %s · cleared in %s") % [info.author, tr(world.name), UIStyle.time_text(info.clear_time)]))
	h.add_child(_small("Play", func(): _play(info.id)))
	if info.owner == Online.uid and Online.signed_in():
		h.add_child(_small("Sure?" if _confirm == info.id else "Remove", func(): _remove(info.id)))
	else:
		h.add_child(_small("Report", func(): _report(info.id)))
	return panel


func _small(text: String, on_press: Callable) -> Button:
	var b := UIMenuButton.make(text, on_press, "panel")
	b.custom_minimum_size = Vector2(112, 44)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


func _play(id: String) -> void:
	if _busy:
		return
	_busy = true
	_say("Downloading…", UIStyle.MUTED)
	var r := await Online.get_level(id)
	_busy = false
	if not is_inside_tree():
		return
	if not r.ok:
		_say(r.error, UIStyle.DANGER)
		return
	CustomLevels.play(r.level, "community")


func _report(id: String) -> void:
	if not Online.signed_in():
		_open_account()
		return
	var r := await Online.report(id)
	if is_inside_tree():
		_say("Reported. Thanks" if r.ok else r.error, UIStyle.GREEN if r.ok else UIStyle.DANGER)


## Remove asks once ("Sure?"), then takes your level off the internet.
func _remove(id: String) -> void:
	if _confirm != id:
		_confirm = id
		_load()
		return
	_confirm = ""
	var r := await Online.delete_level(id)
	if is_inside_tree():
		_say("Removed" if r.ok else r.error, UIStyle.MUTED if r.ok else UIStyle.DANGER)
		_load()


func _open_account() -> void:
	var page := AccountPage.new()
	add_child(page)
	page.closed.connect(func(): _show_account(); _load())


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
