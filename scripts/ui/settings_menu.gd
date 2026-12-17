class_name SettingsMenu
extends Control
## Full-screen settings page (used from the title screen and the pause menu).
## Three cards: Gameplay, Audio + Video, Key bindings. Every change is applied
## and saved immediately, so "Back" only closes the page.

signal closed

var _columns: HBoxContainer
var _clear_button: Button
var _clear_armed := false     ## the first press only arms the button; the second clears


func _ready() -> void:
	theme = UIStyle.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	add_child(UIStyle.backdrop(false))

	var title := UIStyle.heading("Settings", 52)
	UIStyle.pin(title, Vector2(0, 0), Vector2(80, 48))
	add_child(title)

	var saved := HBoxContainer.new()
	saved.add_theme_constant_override("separation", 8)
	var dot := _Dot.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	saved.add_child(dot)
	saved.add_child(UIStyle.label("Changes save automatically", "body", 14, UIStyle.MUTED))
	UIStyle.pin(saved, Vector2(1, 0), Vector2(-80, 92), Control.GROW_DIRECTION_BEGIN)
	add_child(saved)

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 24)
	UIStyle.pin(_columns, Vector2(0.5, 0), Vector2(0, 136), Control.GROW_DIRECTION_BOTH)
	add_child(_columns)
	_gameplay_card()
	_audio_video_card()
	_keys_card()

	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(80, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)

	var reset := _outline_button("Reset to defaults", 172)
	reset.pressed.connect(_reset)
	UIStyle.pin(reset, Vector2(1, 1), Vector2(-80, -28), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	add_child(reset)


## A quiet outlined button (Reset to defaults, Clear save).
func _outline_button(text: String, width: float, edge := UIStyle.KEY_BORDER, ink := UIStyle.TEXT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 44)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UIStyle.font("body_bold"))
	b.add_theme_font_size_override("font_size", 15)
	_style_outline(b, edge, ink)
	return b


func _style_outline(b: Button, edge: Color, ink: Color) -> void:
	b.add_theme_stylebox_override("normal", UIStyle.box(Color(0, 0, 0, 0), edge, 8, 1, 16))
	b.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.SURFACE, edge.lerp(UIStyle.MUTED, 0.5), 8, 1, 16))
	b.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.SURFACE, UIStyle.ACCENT, 8, 1, 16))
	b.add_theme_stylebox_override("focus", UIStyle.box(Color(0, 0, 0, 0), UIStyle.ACCENT, 8, 1, 16))
	b.add_theme_stylebox_override("disabled", UIStyle.box(Color(0, 0, 0, 0), UIStyle.PANEL_BORDER, 8, 1, 16))
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.add_theme_color_override("font_focus_color", ink)
	b.add_theme_color_override("font_disabled_color", UIStyle.DIM)


# ---------------------------------------------------------------- cards

func _card(caption: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(364, 412)
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, UIStyle.PANEL_BORDER, 12, 1, 24))
	_columns.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	v.add_child(UIStyle.caption(caption))
	return v


func _gameplay_card() -> void:
	var v := _card("Gameplay")
	_slider(v, "Mouse sensitivity", 1, 100, 1, Settings.sensitivity_steps(), "%d",
			func(x): Settings.set_sensitivity_steps(x))
	_slider(v, "Field of view", 60, 110, 1, Settings.fov, "%d°",
			func(x): Settings.fov = x)
	var cam := VBoxContainer.new()
	cam.add_theme_constant_override("separation", 12)
	cam.add_child(UIStyle.label("Starting camera", "body", 16))
	var seg := UISegmented.make(["First person", "Third person"], 0 if Settings.start_first_person else 1)
	seg.selected.connect(func(i):
		Settings.start_first_person = i == 0
		Settings.apply())
	cam.add_child(seg)
	v.add_child(cam)
	_toggle(v, "Invert mouse Y", Settings.invert_y, func(on): Settings.invert_y = on)
	_language_row(v)
	_save_section(v)


## Language: Auto (the computer's), English or Français. The names of the
## languages are written in their own language, so you can always find yours.
func _language_row(v: VBoxContainer) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UIStyle.label("Language", "body", 16))
	var choices := ["", "en", "fr"]
	var seg := UISegmented.make(["Auto", "English", "Français"], maxi(choices.find(Settings.language), 0))
	seg.selected.connect(func(i):
		Settings.language = choices[i]
		Settings.apply()
		# Labels change language by themselves; text made in code (with
		# numbers in it) is made again by rebuilding the page.
		_build.call_deferred())
	row.add_child(seg)
	v.add_child(row)


## "Save data": how much progress there is, and a button to erase it.
## Erasing can't be undone, so the button needs two presses: the first turns it
## red and asks again, and it calms down by itself after a few seconds.
func _save_section(v: VBoxContainer) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	v.add_child(UIStyle.caption("Save data"))
	var row := HBoxContainer.new()
	var done := GameState.best_times.size()
	var info := UIStyle.label(tr("%d of %d levels completed") % [done, GameState.shown_level_count()], "body", 15, UIStyle.MUTED)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	_clear_button = _outline_button("Clear save", 120)
	_clear_button.disabled = done == 0 and GameState.unlocked <= 1
	_clear_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_button.pressed.connect(_on_clear_pressed)
	row.add_child(_clear_button)
	v.add_child(row)


func _audio_video_card() -> void:
	var v := _card("Audio")
	_slider(v, "Master volume", 0, 100, 5, Settings.master_volume * 100.0, "%d%%",
			func(x): Settings.master_volume = x / 100.0)
	_slider(v, "Music", 0, 100, 5, Settings.music_volume * 100.0, "%d%%",
			func(x): Settings.music_volume = x / 100.0)
	_slider(v, "Sound effects", 0, 100, 5, Settings.sfx_volume * 100.0, "%d%%",
			func(x): Settings.sfx_volume = x / 100.0)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	v.add_child(UIStyle.caption("Video"))
	_toggle(v, "Fullscreen", Settings.fullscreen, func(on): Settings.fullscreen = on)
	_toggle(v, "V-Sync", Settings.vsync, func(on): Settings.vsync = on)


func _keys_card() -> void:
	var v := _card("Key bindings")
	v.add_theme_constant_override("separation", 4)
	_key_row(v, "Move", "", false)
	_key_row(v, "Jump", "jump", false)
	_key_row(v, "Rewind", "rewind", true)
	_key_row(v, "Sneak", "sneak", false)
	_key_row(v, "Switch camera", "toggle_view", false)
	_key_row(v, "Last checkpoint", "respawn", false)
	_key_row(v, "Restart level", "restart", false)
	_key_row(v, "Pause", "pause", false)
	var note := UIStyle.label("Click a key, then press the new one", "body", 13, UIStyle.DIM)
	v.add_child(note)


# ---------------------------------------------------------------- rows

func _slider(parent: VBoxContainer, title: String, lo: float, hi: float, step: float,
		value: float, fmt: String, setter: Callable) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	var name_label := UIStyle.label(title, "body", 16)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var value_label := UIStyle.label(fmt % value, "body_bold", 16, UIStyle.ACCENT)
	row.add_child(value_label)
	box.add_child(row)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size.y = 20
	s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	s.value_changed.connect(func(x):
		setter.call(x)
		value_label.text = fmt % x
		Settings.apply())
	box.add_child(s)
	parent.add_child(box)


func _toggle(parent: VBoxContainer, title: String, value: bool, setter: Callable) -> void:
	var row := HBoxContainer.new()
	var l := UIStyle.label(title, "body", 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var t := UIToggle.new()
	t.on = value
	t.toggled.connect(func(on):
		setter.call(on)
		Settings.apply())
	row.add_child(t)
	parent.add_child(row)


func _key_row(parent: VBoxContainer, title: String, action: String, accent: bool) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 44
	var l := UIStyle.label(title, "body", 16, UIStyle.ACCENT if accent else UIStyle.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	if action == "":
		# Movement uses four keys, so it is shown but not rebindable.
		var fixed := UIKeycap.make(UIStyle.move_keys(true))
		fixed.custom_minimum_size = Vector2(88, 40)
		row.add_child(fixed)
	else:
		var b := UIKeyButton.make(action, accent)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	parent.add_child(row)


# ---------------------------------------------------------------- actions

func _reset() -> void:
	Sfx.play("click", -8.0, 0.0)
	Settings.reset_to_defaults()
	_build.call_deferred()   # rebuild so every control shows the default value


func _on_clear_pressed() -> void:
	Sfx.play("click", -8.0, 0.0)
	if not _clear_armed:
		# First press: ask again, in red.
		_clear_armed = true
		_clear_button.text = "Press again"
		_style_outline(_clear_button, UIStyle.DANGER, UIStyle.DANGER)
		get_tree().create_timer(3.0, true).timeout.connect(_disarm_clear)
		return
	GameState.clear_save()
	_build.call_deferred()   # rebuild: the row now shows 0 levels completed


func _disarm_clear() -> void:
	if not is_instance_valid(_clear_button) or not _clear_armed:
		return
	_clear_armed = false
	_clear_button.text = "Clear save"
	_style_outline(_clear_button, UIStyle.KEY_BORDER, UIStyle.TEXT)


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()


class _Dot extends Control:
	func _draw() -> void:
		draw_circle(size * 0.5, 4.0, UIStyle.GREEN)
