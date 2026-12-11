class_name UIToggle
extends Control
## Square checkbox drawn by hand: accent with a check mark when on, plain light
## square when off. Click it or press Enter/Space while it has focus.

signal toggled(on: bool)

var on := false:
	set(v):
		on = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(22, 22)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT
	if click or event.is_action_pressed("ui_accept"):
		on = not on
		Sfx.play("click", -8.0, 0.0)
		toggled.emit(on)
		accept_event()


func _draw() -> void:
	var r := Rect2(Vector2(1, 1), size - Vector2(2, 2))
	var sb := UIStyle.box(UIStyle.ACCENT if on else UIStyle.TEXT, Color(0, 0, 0, 0), 4, 0, 0)
	if has_focus():
		sb.border_color = Color.WHITE
		sb.set_border_width_all(2)
	sb.draw(get_canvas_item(), r)
	if on:
		var s := r.size
		draw_polyline(PackedVector2Array([
			r.position + Vector2(s.x * 0.24, s.y * 0.52),
			r.position + Vector2(s.x * 0.43, s.y * 0.7),
			r.position + Vector2(s.x * 0.77, s.y * 0.32)]), UIStyle.ON_ACCENT, 2.2, true)
