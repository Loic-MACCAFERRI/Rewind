class_name CutsceneScreen
extends CanvasLayer
## What a story cutscene puts over the picture: black letterbox bars, the
## narration (subtitles in the bottom bar), an "Esc Skip" hint in the top bar,
## and two full-screen colours to fade through (white and black).
## IntroCutscene and TickStory both use it, so they look the same.
##
## The black starts opaque: a cutscene opens by fading it out.

var subtitle: Label
var white: ColorRect
var black: ColorRect
var _bars: Array[ColorRect] = []
var _skip: Control


func _ready() -> void:
	layer = 20                           # above the game's HUD (layer 10)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	add_child(root)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 0.89
		bar.anchor_bottom = 0.11 if top else 1.0
		root.add_child(bar)
		_bars.append(bar)
	subtitle = UIStyle.label("", "body", 24, UIStyle.TEXT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# In the bottom bar, like film subtitles: they never cover the picture.
	subtitle.anchor_left = 0.15
	subtitle.anchor_right = 0.85
	subtitle.anchor_top = 0.89
	subtitle.anchor_bottom = 1.0
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.add_theme_constant_override("outline_size", 8)
	subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	subtitle.modulate.a = 0.0
	_skip = UIStyle.key_hint("Esc", "Skip")
	UIStyle.pin(_skip, Vector2(1, 0), Vector2(-32, 24), Control.GROW_DIRECTION_BEGIN)   # in the top bar
	_skip.modulate.a = 0.6
	root.add_child(_skip)
	# Draw order = child order. The subtitle goes over the white flash (a
	# line can land on a flash and stay readable: "...too late."), but under
	# the black, which hides everything.
	white = _full_screen(root, Color(1, 1, 1, 0))
	root.add_child(subtitle)
	black = _full_screen(root, Color(0, 0, 0, 1))      # starts black, fades in


## Show a line of narration, keep it up for `hold` seconds, then hide it.
## Await it to wait until the line is gone.
func say(text: String, hold: float) -> void:
	subtitle.text = text
	var t := create_tween()
	t.tween_property(subtitle, "modulate:a", 1.0, 0.35)
	t.tween_interval(hold)
	t.tween_property(subtitle, "modulate:a", 0.0, 0.35)
	await t.finished


## Fade a full-screen colour (`white` or `black`) to `alpha` over `time`.
func fade(rect: ColorRect, alpha: float, time: float) -> void:
	var t := create_tween()
	t.tween_property(rect, "color:a", alpha, time)
	await t.finished


## Slide the letterbox bars off the screen (and fade the skip hint): the end of
## a cutscene that hands over to the game without a cut.
func open_bars(time: float) -> void:
	var t := create_tween().set_parallel()
	t.tween_property(_bars[0], "anchor_bottom", 0.0, time).set_trans(Tween.TRANS_SINE)
	t.tween_property(_bars[1], "anchor_top", 1.0, time).set_trans(Tween.TRANS_SINE)
	t.tween_property(_skip, "modulate:a", 0.0, time * 0.5)
	await t.finished


func _full_screen(parent: Control, colour: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = colour
	parent.add_child(r)
	return r
