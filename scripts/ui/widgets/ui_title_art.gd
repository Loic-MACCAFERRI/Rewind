class_name UITitleArt
extends Control
## Right-hand illustration on the title screen: a clock face with a rewind arrow,
## Tick (the player) leaving after-images, and a golden box on a ledge.
## Everything is drawn with _draw(), so it scales cleanly and needs no image files.
## The only motion: the clock's minute hand slowly turns backwards.

const LINE := Color("26365c")
const HAND := Color("8091b5")
const BACKDROP := Color("0c1224")   ## roughly the screen colour behind the art

var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x / 520.0, size.y / 520.0)     # designed on a 520 px square
	var o := (size - Vector2(520, 520) * s) * 0.5
	var c := o + Vector2(250, 250) * s                # clock centre
	var r := 215.0 * s

	# Clock face: outer ring, dotted inner ring, four ticks.
	draw_arc(c, r, 0.0, TAU, 128, LINE, 1.5 * s, true)
	for i in 90:
		var a := TAU * i / 90.0
		draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.86, 1.1 * s, Color(LINE, 0.8))
	for i in 4:
		var a := TAU * i / 4.0
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * r * 0.91, c + dir * r * 1.06, Color("3d5585"), 2.0 * s, true)

	# Hands. The minute hand turns backwards, one lap per 40 s.
	var minute := -TAU * fmod(_t / 40.0, 1.0)
	draw_line(c, c + Vector2(sin(minute), -cos(minute)) * r * 0.62, Color("c8d2e6"), 3.0 * s, true)
	var hour := deg_to_rad(-62.0)
	draw_line(c, c + Vector2(sin(hour), -cos(hour)) * r * 0.42, HAND, 3.0 * s, true)
	draw_circle(c, 6.0 * s, UIStyle.ACCENT)

	# Rewind arrow: an arc along the rim from 12 o'clock going anticlockwise.
	var a0 := -PI * 0.5
	var a1 := deg_to_rad(-138.0)
	draw_arc(c, r, a1, a0, 40, UIStyle.ACCENT, 4.5 * s, true)
	var tip := c + Vector2(cos(a1), sin(a1)) * r
	var tangent := Vector2(sin(a1), -cos(a1))         # direction of travel at the tip
	var normal := Vector2(cos(a1), sin(a1))
	draw_polyline(PackedVector2Array([
		tip - tangent * 16 * s + normal * 9 * s, tip, tip - tangent * 16 * s - normal * 9 * s]),
		UIStyle.ACCENT, 4.5 * s, true)

	# Lower platform with Tick and two after-images (where he was a moment ago).
	_slab(Rect2(o + Vector2(140, 410) * s, Vector2(230, 20) * s), s)
	var feet := o + Vector2(255, 410) * s
	# The ghosts use solid colours mixed with the background instead of
	# transparency: with see-through shapes, every spot where two parts overlap
	# (arm on body, boot on leg) would show up darker.
	for i in [2, 1]:
		var fade: float = 0.22 + 0.14 * (2 - i)
		_tick(feet + Vector2(-27.0 * i, 0) * s, s * 1.15, BACKDROP.lerp(UIStyle.ACCENT.darkened(0.25), fade))
	_tick(feet, s * 1.15)

	# Upper ledge with the time-immune box.
	_slab(Rect2(o + Vector2(395, 335) * s, Vector2(125, 18) * s), s)
	var gold := UIStyle.box(UIStyle.GOLD, Color(0, 0, 0, 0), int(5 * s), 0, 0)
	gold.shadow_color = Color(UIStyle.GOLD, 0.35)
	gold.shadow_size = int(16 * s)
	gold.draw(get_canvas_item(), Rect2(o + Vector2(438, 300) * s, Vector2(36, 35) * s))


func _slab(rect: Rect2, s: float) -> void:
	_round(rect, 3.0 * s, Color("223260"))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0 * s)), Color("3a5190"))


func _round(rect: Rect2, radius: float, color: Color) -> void:
	var sb := UIStyle.box(color, Color(0, 0, 0, 0), int(radius), 0, 0)
	sb.draw(get_canvas_item(), rect)


## Tick seen from the side, running to the right, drawn flat: the same rounded
## shapes as the rest of the picture, no outlines. `feet` is the point on the
## ground under him. With a `ghost` colour he is one plain silhouette in that
## colour (an after-image): no face, no key.
## Parts go back to front, so later shapes simply cover earlier ones: first the
## arm and leg on his far side (a little darker), then the body, then the near side.
func _tick(feet: Vector2, s: float, ghost := Color(0, 0, 0, 0)) -> void:
	var g := ghost.a > 0.0    # the default colour is fully transparent = "not a ghost"
	var shell := ghost if g else UIStyle.TEXT        # white plastic: head, body, boots
	var limb := ghost if g else Color("5a6f9c")      # arms, legs, antenna
	var far := ghost if g else limb.darkened(0.35)   # limbs on the far side, in shade
	var dark := Color("16203c")                      # visor and hands
	var at := func(x: float, y: float) -> Vector2: return feet + Vector2(x, y) * s
	var box := func(x: float, y: float, w: float, h: float, rad: float, col: Color) -> void:
		_round(Rect2(at.call(x, y), Vector2(w, h) * s), rad * s, col)

	# Far side, mid-stride: this leg pushes off behind, this arm swings forward.
	_rod(at.call(-1, -16), at.call(-8, -6), 6.0 * s, far)
	box.call(-15, -9, 11, 7, 3, shell.darkened(0.15) if not g else ghost)
	_rod(at.call(2, -37), at.call(14, -29), 5.0 * s, far)
	draw_circle(at.call(14, -29), 3.6 * s, ghost if g else dark)

	# Wind-up key on his back: a short stem and a figure-8 grip.
	if not g:
		draw_line(at.call(-12, -32), at.call(-20, -32), limb, 3.0 * s, true)
		for y in [-37.0, -27.0]:
			draw_arc(at.call(-23, y), 4.0 * s, 0.0, TAU, 24, HAND, 2.5 * s, true)
	# Antenna with its glowing tip.
	draw_line(at.call(-2, -67), at.call(-2, -75), limb, 2.0 * s, true)
	draw_circle(at.call(-2, -77), 3.2 * s, shell if g else UIStyle.ACCENT)
	# Body, neck, head (the head sits a touch forward: he leans into the run).
	box.call(-13, -42, 26, 27, 7, shell)
	box.call(-3, -46, 8, 5, 1, limb)
	box.call(-14, -68, 32, 24, 8, shell)

	# Near side: this leg reaches forward, this arm swings back.
	_rod(at.call(1, -16), at.call(9, -6), 6.0 * s, limb)
	box.call(5, -7, 12, 7, 3, shell)
	_rod(at.call(-1, -37), at.call(-9, -26), 5.0 * s, limb)
	draw_circle(at.call(-9, -26), 3.6 * s, ghost if g else dark)
	if g:
		return
	# Face: the visor wraps round the front of the head, so from the side we
	# see its edge and one glowing eye looking ahead.
	box.call(4, -63, 14, 13, 4, dark)
	box.call(10, -60, 4, 7, 2, UIStyle.ACCENT)
	# The cyan band on his wrist, as on the model.
	draw_circle(at.call(-7.5, -28), 2.2 * s, UIStyle.ACCENT)
	draw_circle(at.call(-9, -26), 3.6 * s, dark)


## A limb: a thick line with round ends, so it can point any way.
func _rod(a: Vector2, b: Vector2, width: float, col: Color) -> void:
	draw_line(a, b, col, width, true)
	draw_circle(a, width * 0.5, col)
	draw_circle(b, width * 0.5, col)
