class_name EditorKeysPage
extends Control
## The level editor's "Keys" page: every key of the editor that can be changed,
## over the level. Click a key, then press the new one. Saved at once, in
## Settings.editor_keys: apart from the game's own keys, so Shift can go down
## here and still rewind in the game.
##
## Two things never share a key: giving one a key that's already used SWAPS the
## two, so nothing is ever left without a key.

signal closed

## The rows, in two columns: [what it does, its action in Settings.EDITOR_KEYS].
const ROWS := [
	[["Fly forward", "editor_forward"], ["Fly back", "editor_back"], ["Fly left", "editor_left"],
		["Fly right", "editor_right"], ["Fly up", "editor_up"], ["Fly down", "editor_down"],
		["Fly faster (hold)", "editor_fast"]],
	[["Turn", "editor_turn"], ["Block height", "editor_block_height"], ["Height of block", "editor_pick_height"],
		["Erase", "editor_erase"], ["Next tab", "editor_tab"], ["Back to the start", "editor_home"],
		["Test the level", "editor_test"]],
]
## Keys with a fixed job in the editor, which can't be given to anything else.
const FIXED := [KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9,
	KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN, KEY_DELETE, KEY_CTRL, KEY_ESCAPE]

var _buttons: Array[UIKeyButton] = []
var _note: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP          # clicks and the wheel stay on this page
	var dark := ColorRect.new()
	dark.color = Color(UIStyle.BG, 0.7)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, UIStyle.PANEL_BORDER, 12, 1, 24))
	middle.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	v.add_child(UIStyle.label("Editor keys", "heading", 28))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 48)
	v.add_child(columns)
	for rows in ROWS:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		columns.add_child(column)
		for r in rows:
			column.add_child(_row(r[0], r[1]))

	_note = UIStyle.label("", "body", 14, UIStyle.MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 640
	v.add_child(_note)
	_say("Click a key, then press the new one")

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(foot)
	foot.add_child(_button("Reset to defaults", _reset))
	foot.add_child(_button("Done", close))


func _row(text: String, action: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(310, 44)
	var l := UIStyle.label(text, "body", 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b := UIKeyButton.make(action)
	b.custom_minimum_size.x = 112
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.rebind = change
	row.add_child(b)
	_buttons.append(b)
	return row


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(160, 40)
	b.pressed.connect(on_press)
	return b


## Give `action` this key (a physical key: its place on the keyboard).
func change(action: String, key: Key) -> void:
	if key in FIXED:
		_say(tr("%s already has a fixed job in the editor") % UIStyle.key_name(key), true)
		return
	var old := Settings.editor_key(action)
	var swapped := ""
	for other in Settings.EDITOR_KEYS:
		if other != action and Settings.editor_key(other) == key:
			Settings.rebind_editor(other, old)
			swapped = other
	Settings.rebind_editor(action, key)
	if swapped == "":
		_say("Click a key, then press the new one")
	else:
		_say(tr("%s was used: \"%s\" now has %s") % [UIStyle.key_name(key), tr(_name_of(swapped)), UIStyle.key_name(old)])
	for b in _buttons:
		b.refresh()


func _name_of(action: String) -> String:
	for rows in ROWS:
		for r in rows:
			if r[1] == action:
				return r[0]
	return action


func _say(text: String, wrong := false) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", UIStyle.DANGER if wrong else UIStyle.MUTED)


func _reset() -> void:
	Settings.reset_editor_keys()
	for b in _buttons:
		b.refresh()
	_say("Click a key, then press the new one")


func close() -> void:
	closed.emit()
	queue_free()
