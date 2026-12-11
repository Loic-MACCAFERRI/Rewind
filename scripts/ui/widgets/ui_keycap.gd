class_name UIKeycap
extends PanelContainer
## A small keyboard-key badge: [Esc], [Space], [V]...
## Styles: "normal", "accent" (cyan outline, for Rewind) and "on_accent"
## (dark outline, used inside a highlighted cyan button).

var _label: Label


static func make(text: String, style := "normal") -> UIKeycap:
	var k := UIKeycap.new()
	k._label = UIStyle.label(text, "body_bold", 13, UIStyle.TEXT)
	k._label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	k.add_child(k._label)
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	k.set_style(style)
	return k


func set_text(t: String) -> void:
	_label.text = t


func set_style(style: String) -> void:
	var bg := UIStyle.KEY_BG
	var border := UIStyle.KEY_BORDER
	var fg := UIStyle.TEXT
	match style:
		"accent":
			border = UIStyle.ACCENT
			fg = UIStyle.ACCENT
		"on_accent":
			bg = Color(0, 0, 0, 0)
			border = Color(UIStyle.ON_ACCENT, 0.55)
			fg = UIStyle.ON_ACCENT
	var sb := UIStyle.box(bg, border, 4, 1, 0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	add_theme_stylebox_override("panel", sb)
	_label.add_theme_color_override("font_color", fg)
