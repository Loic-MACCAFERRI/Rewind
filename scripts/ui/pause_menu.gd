class_name PauseMenu
extends Control
## Pause screen: blurred game behind, actions on the left, controls on the right.

signal resume_requested

var _buttons: VBoxContainer


static func blur_layer() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/blur_dim.gdshader")
	r.material = m
	return r


func _ready() -> void:
	theme = UIStyle.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(blur_layer())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	UIStyle.pin(row, Vector2(0.5, 0.5), Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	add_child(row)
	row.add_child(_actions_panel())
	row.add_child(_controls_panel())
	_buttons.get_child(0).grab_focus.call_deferred()


func _panel(width: float, pad: int) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = width
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.PANEL, 0.97), UIStyle.PANEL_BORDER, 14, 1, pad))
	var v := VBoxContainer.new()
	p.add_child(v)
	return v


func _actions_panel() -> Control:
	var v := _panel(440, 32)
	v.add_theme_constant_override("separation", 0)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var icon := _PauseIcon.new()
	icon.custom_minimum_size = Vector2(16, 24)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(icon)
	head.add_child(UIStyle.heading("Paused", 44))
	v.add_child(head)

	var where := "%s · %s · %s" % [GameState.level_label(), GameState.level_name(tr("Test room")),
			UIStyle.time_text(GameState.run_time)]
	if GameState.current_level < 0:
		where = "%s · %s" % [GameState.level_name(tr("Test room")), UIStyle.time_text(GameState.run_time)]
	v.add_child(UIStyle.label(where, "body", 15, UIStyle.MUTED))

	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	v.add_child(gap)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 8)
	v.add_child(_buttons)
	_buttons.add_child(UIMenuButton.make("Resume", func(): resume_requested.emit(), "panel",
			UIStyle.key_for("pause")))
	_buttons.add_child(UIMenuButton.make("Last checkpoint", GameState.respawn_at_checkpoint, "panel",
			UIStyle.key_for("respawn")))
	_buttons.add_child(UIMenuButton.make("Restart level", GameState.restart_level, "panel",
			UIStyle.key_for("restart")))
	_buttons.add_child(UIMenuButton.make("Settings", _open_settings, "panel"))
	_buttons.add_child(UIMenuButton.make(GameState.quit_label(), GameState.goto_title, "panel"))
	return v.get_parent()


func _controls_panel() -> Control:
	var v := _panel(320, 24)
	v.add_theme_constant_override("separation", 12)
	v.add_child(UIStyle.caption("Controls"))
	_control_row(v, "Move", UIStyle.move_keys())
	_control_row(v, "Jump", UIStyle.key_for("jump"))
	_control_row(v, "Rewind", tr("hold %s") % UIStyle.key_for("rewind"), true)
	_control_row(v, "Sneak", tr("hold %s") % UIStyle.key_for("sneak"))
	_control_row(v, "Switch camera", UIStyle.key_for("toggle_view"))
	_control_row(v, "Last checkpoint", UIStyle.key_for("respawn"))
	_control_row(v, "Restart level", UIStyle.key_for("restart"))

	var line := ColorRect.new()
	line.color = UIStyle.PANEL_BORDER
	line.custom_minimum_size.y = 1
	v.add_child(line)

	var note := HBoxContainer.new()
	note.add_theme_constant_override("separation", 12)
	var swatch := ColorRect.new()
	swatch.color = UIStyle.GOLD
	swatch.custom_minimum_size = Vector2(8, 8)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var swatch_box := MarginContainer.new()
	swatch_box.add_theme_constant_override("margin_top", 6)
	swatch_box.add_child(swatch)
	note.add_child(swatch_box)
	var text := UIStyle.label("Gold objects are time-immune: they keep moving while you rewind",
			"body", 14, UIStyle.MUTED)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.custom_minimum_size.x = 240
	note.add_child(text)
	v.add_child(note)
	return v.get_parent()


func _control_row(v: VBoxContainer, what: String, key: String, accent := false) -> void:
	var row := HBoxContainer.new()
	var l := UIStyle.label(what, "body", 15, UIStyle.ACCENT if accent else UIStyle.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UIKeycap.make(key, "accent" if accent else "normal"))
	v.add_child(row)


func _open_settings() -> void:
	var s := SettingsMenu.new()
	add_child(s)
	s.closed.connect(func(): _buttons.get_child(3).grab_focus())


class _PauseIcon extends Control:
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 6, size.y), UIStyle.ACCENT)
		draw_rect(Rect2(10, 0, 6, size.y), UIStyle.ACCENT)
