class_name UIWorldTab
extends Control
## One world tab above the level cards. Drawn in _draw():
##   "WORLD 2" caption, the world's name, and one dot per level
##   (filled = beaten). The selected tab sits on a panel with an underline in
##   the world's colour. A locked world shows a small padlock instead of dots.

## With `compact` on, only the selected tab is full width; the others shrink to
## "WORLD n" and their dots, so many worlds fit in one row.

signal picked(world: int)

var world := 0
var title := ""
var accent := UIStyle.ACCENT
var done: Array[bool] = []      ## one entry per level: beaten or not
var locked := false
var compact := false
var selected := false:
	set(v):
		selected = v
		_resize()
		queue_redraw()

const FULL_W := 248.0
const COMPACT_W := 96.0     ## (narrow enough for seven worlds and the stats in one row)


func _init() -> void:
	custom_minimum_size = Vector2(FULL_W, 64)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _resize() -> void:
	var w := COMPACT_W if compact and not selected else (FULL_W - 16.0 if compact else FULL_W)
	custom_minimum_size.x = w
	size.x = w


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		picked.emit(world)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var hover := get_global_rect().has_point(get_global_mouse_position())
	if selected:
		UIStyle.box(UIStyle.PANEL, UIStyle.PANEL_BORDER, 10, 1, 0).draw(get_canvas_item(), r)
		draw_rect(Rect2(16, size.y - 3, size.x - 32, 3), accent)
	elif hover:
		UIStyle.box(Color(UIStyle.PANEL, 0.5), UIStyle.PANEL_BORDER, 10, 1, 0).draw(get_canvas_item(), r)

	var x := 16.0
	var cap_color := accent if selected else UIStyle.DIM
	draw_string(UIStyle.font("caption"), Vector2(x, 22), tr("WORLD %d") % (world + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cap_color)
	if compact and not selected:
		# Small tab: caption on top, dots (or the padlock) underneath.
		if locked:
			_draw_lock(Vector2(x + 8, 42), UIStyle.DIM)
			return
		for i in done.size():
			var d := Vector2(x + 4 + i * 12, 42)
			if done[i]:
				draw_circle(d, 4.0, UIStyle.MUTED)
			else:
				draw_arc(d, 3.5, 0, TAU, 16, UIStyle.DIM, 1.2, true)
		return
	var name_color := UIStyle.TEXT if selected else (UIStyle.DIM if locked else UIStyle.MUTED)
	# The name gets the room the dots don't use: 90 px are kept for six dots,
	# and a world with fewer (the Great Clock has one) gives the rest back.
	var room := size.x - 90.0 + maxi(6 - done.size(), 0) * 12.0
	# A long name (they're longer in French) is written smaller, not cut off.
	var font := UIStyle.font("heading")
	var letters := 21
	while letters > 14 and font.get_string_size(tr(title), HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
		letters -= 1
	draw_string(font, Vector2(x, 47), tr(title), HORIZONTAL_ALIGNMENT_LEFT, room, letters, name_color)

	# Right side: progress dots, or a padlock.
	var right := size.x - 16.0
	if locked:
		_draw_lock(Vector2(right - 8, 34), UIStyle.DIM)
		return
	for i in done.size():
		var c := Vector2(right - 4 - (done.size() - 1 - i) * 12, 34)
		if done[i]:
			draw_circle(c, 4.0, accent if selected else UIStyle.MUTED)
		else:
			draw_arc(c, 3.5, 0, TAU, 16, UIStyle.DIM, 1.2, true)


func _draw_lock(c: Vector2, col: Color) -> void:
	UIStyle.box(Color(0, 0, 0, 0), col, 3, 2, 0).draw(get_canvas_item(), Rect2(c + Vector2(-7, -2), Vector2(14, 11)))
	draw_arc(c + Vector2(0, -3), 4.5, PI, TAU, 16, col, 2.0, true)
	draw_line(c + Vector2(-4.5, -3), c + Vector2(-4.5, -2), col, 2.0)
	draw_line(c + Vector2(4.5, -3), c + Vector2(4.5, -2), col, 2.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()                    # drawn by hand: draw it again in the new language
