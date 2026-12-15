class_name UIMenuButton
extends Button
## Uppercase menu entry. Exactly one entry is highlighted at a time: the one
## with keyboard focus. Hovering with the mouse moves the focus, so mouse and
## keyboard never disagree about which item is selected.
##
## Variants:
##   "menu"  - title screen: transparent at rest, a ▶ marker when selected
##   "panel" - pause / complete screens: dark filled rows, optional keycap on the right

var _marker: Control
var _key: UIKeycap
var _source := ""         ## the text as written in the code (English), before translating


static func make(text: String, on_press: Callable, variant := "menu", key := "") -> UIMenuButton:
	var b := UIMenuButton.new()
	b._source = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # done by hand, below
	b._show_text()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UIStyle.font("label"))
	var menu := variant == "menu"
	b.add_theme_font_size_override("font_size", 22 if menu else 18)
	b.custom_minimum_size = Vector2(320, 56) if menu else Vector2(0, 50)

	var rest_bg := Color(0, 0, 0, 0) if menu else UIStyle.SURFACE
	var rest := UIStyle.box(rest_bg, Color(0, 0, 0, 0), 6, 0, 0)
	var lit := UIStyle.box(UIStyle.ACCENT, Color(0, 0, 0, 0), 6, 0, 0)
	var down := UIStyle.box(UIStyle.ACCENT.darkened(0.15), Color(0, 0, 0, 0), 6, 0, 0)
	for sb in [rest, lit, down]:
		sb.content_margin_left = 48 if menu else 20
		sb.content_margin_right = 16
	b.add_theme_stylebox_override("normal", rest)
	b.add_theme_stylebox_override("hover", rest)       # hover only moves focus
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_color_override("font_color", UIStyle.MUTED if menu else UIStyle.TEXT)
	for c in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, UIStyle.ON_ACCENT)

	if menu:
		b._marker = _Marker.new()
		b._marker.position = Vector2(20, 21)
		b._marker.size = Vector2(12, 14)
		b._marker.visible = false
		b.add_child(b._marker)
	if key != "":
		b._key = UIKeycap.make(key)
		b.add_child(b._key)   # positioned in _notification(RESIZED)

	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(b._on_focus.bind(true))
	b.focus_exited.connect(b._on_focus.bind(false))
	b.pressed.connect(func(): Sfx.play("click", -8.0, 0.0))
	b.pressed.connect(on_press)
	return b


## Change the key shown on it (it needs one to begin with).
func set_key(key: String) -> void:
	if _key:
		_key.set_text(key)
		_key.reset_size()
		notification(NOTIFICATION_RESIZED)       # puts it back against the right edge


func _on_focus(on: bool) -> void:
	if _marker:
		_marker.visible = on
	if _key:
		_key.set_style("on_accent" if on else "normal")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _source != "":
		_show_text()                      # the language was changed in the settings
	# Keep the keycap pinned to the right edge whatever the button's width.
	if what == NOTIFICATION_RESIZED and _key:
		_key.position = Vector2(size.x - _key.get_combined_minimum_size().x - 16,
				(size.y - _key.get_combined_minimum_size().y) * 0.5)


## The small ▶ drawn next to the selected title-screen entry.
class _Marker extends Control:
	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(11, 7), Vector2(0, 14)]),
				UIStyle.ON_ACCENT)


## Buttons have no "uppercase" setting: translate, then make it capitals.
func _show_text() -> void:
	text = tr(_source).to_upper()

