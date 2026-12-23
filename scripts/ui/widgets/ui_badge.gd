class_name UIBadge
extends Control
## A small drawn icon: a medal (a clock face, since medals are for times) or a
## shard. Full colour when you have it, only an outline when you don't.

var color := UIStyle.GOLD
var shard := false
var on := false:
	set(v):
		on = v
		queue_redraw()


static func make(is_shard: bool, col: Color, got: bool, side := 22.0) -> UIBadge:
	var b := UIBadge.new()
	b.shard = is_shard
	b.color = col
	b.on = got
	b.custom_minimum_size = Vector2(side, side)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## The three medals of a level with their times, bronze to gold.
static func medal_row(level: int, medal: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	for m in [Medals.BRONZE, Medals.SILVER, Medals.GOLD]:
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 6)
		one.add_child(make(false, Medals.COLORS[m], medal >= m))
		var t := Medals.time_for(level, m)
		one.add_child(UIStyle.label("%d:%02d" % [t / 60, t % 60], "body", 15,
				UIStyle.TEXT if medal >= m else UIStyle.DIM))
		row.add_child(one)
	return row


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 1.0
	if shard:
		var p := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.6, 0), c + Vector2(0, r), c + Vector2(-r * 0.6, 0)])
		if on:
			draw_colored_polygon(p, color)
			draw_colored_polygon(PackedVector2Array([p[0], c, p[2], p[3]]), color.lightened(0.45))
		p.append(p[0])
		draw_polyline(p, color if on else UIStyle.DIM, 1.5, true)
		return
	if not on:
		draw_arc(c, r - 0.5, 0, TAU, 32, UIStyle.DIM, 1.5, true)
		return
	draw_circle(c, r, color, true, -1.0, true)
	draw_arc(c, r * 0.72, 0, TAU, 32, color.darkened(0.35), 1.2, true)
	draw_line(c, c + Vector2(0, -r * 0.5), color.darkened(0.6), 1.6, true)
	draw_line(c, c + Vector2(r * 0.36, r * 0.12), color.darkened(0.6), 1.6, true)
