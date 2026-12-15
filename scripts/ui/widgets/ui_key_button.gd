class_name UIKeyButton
extends Button
## Keycap-shaped button for rebinding an input action.
## Click it, then press a key. Esc cancels.

var action := ""
var accent := false
var waiting := false
## What to do with the new key: func(action, physical key). Settings.rebind,
## unless the page says otherwise (the level editor's keys are kept apart).
var rebind := Callable()


static func make(action_name: String, accent_style := false) -> UIKeyButton:
	var b := UIKeyButton.new()
	b.action = action_name
	b.accent = accent_style
	b.custom_minimum_size = Vector2(88, 40)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UIStyle.font("body_bold"))
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(b._start)
	b.refresh()
	return b


func refresh() -> void:
	text = "…" if waiting else UIStyle.key_for(action, true)   # rebinding changes the keyboard key
	var border := UIStyle.ACCENT if (accent or waiting) else UIStyle.KEY_BORDER
	var rest := UIStyle.box(UIStyle.KEY_BG, border, 8, 1, 0)
	var hot := UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 1, 0)
	add_theme_stylebox_override("normal", rest)
	add_theme_stylebox_override("hover", hot)
	add_theme_stylebox_override("pressed", hot)
	add_theme_stylebox_override("focus", UIStyle.box(Color(0, 0, 0, 0), UIStyle.ACCENT, 8, 1, 0))
	var fg := UIStyle.ACCENT if waiting else UIStyle.TEXT
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(c, fg)


func _start() -> void:
	Sfx.play("click", -8.0, 0.0)
	waiting = true
	refresh()


func _input(event: InputEvent) -> void:
	if waiting and event is InputEventMouseButton and event.pressed:
		waiting = false          # clicked somewhere else: never mind (two can't wait at once)
		refresh()
		return
	if not waiting or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	waiting = false
	if event.physical_keycode != KEY_ESCAPE or action == "pause":
		if rebind.is_valid():
			rebind.call(action, event.physical_keycode)
		else:
			Settings.rebind(action, event.physical_keycode)
	refresh()
