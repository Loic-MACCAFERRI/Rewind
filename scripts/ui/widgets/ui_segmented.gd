class_name UISegmented
extends PanelContainer
## Two-or-more option switch ("First person | Third person").

signal selected(index: int)

var _buttons: Array[Button] = []
var _index := 0


static func make(options: Array, index: int) -> UISegmented:
	var s := UISegmented.new()
	s.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.BG, UIStyle.PANEL_BORDER, 8, 1, 4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	s.add_child(row)
	for i in options.size():
		var b := Button.new()
		b.text = options[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 38
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UIStyle.font("body_bold"))
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(s._choose.bind(i))
		row.add_child(b)
		s._buttons.append(b)
	s._index = index
	s._refresh()
	return s


func _choose(i: int) -> void:
	if i == _index:
		return
	_index = i
	Sfx.play("click", -8.0, 0.0)
	_refresh()
	selected.emit(i)


func _refresh() -> void:
	for i in _buttons.size():
		var b := _buttons[i]
		var active := i == _index
		var sb := UIStyle.box(UIStyle.ACCENT if active else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0, 0)
		var focus := sb.duplicate()
		focus.border_color = Color.WHITE if active else Color(UIStyle.ACCENT, 0.6)
		focus.set_border_width_all(1)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_stylebox_override("focus", focus)
		var fg := UIStyle.ON_ACCENT if active else UIStyle.MUTED
		for c in ["font_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, fg)
		b.add_theme_color_override("font_hover_color", UIStyle.ON_ACCENT if active else UIStyle.TEXT)
