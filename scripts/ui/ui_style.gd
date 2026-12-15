class_name UIStyle
extends RefCounted
## The game's visual language for menus and HUD, in one place.
##
## Fonts come from the operating system (SystemFont), so the project still ships
## no asset files: Bahnschrift (a DIN-style face included with Windows 10/11) for
## headings and labels, Segoe UI for body text. Other systems fall back to the
## next name in each list.

# --- Palette (sampled from the menu mockups) ---
const BG := Color("070b16")            # page background
const BG_GLOW := Color("101a36")       # faint light at the top of pages
const PANEL := Color("0c1326")         # cards and panels
const PANEL_BORDER := Color("1c2742")
const SURFACE := Color("18223d")       # resting buttons inside panels
const ACCENT := Color("5cc8ff")        # the one highlight colour (focus, rewind)
const ON_ACCENT := Color("06101f")     # text drawn on top of ACCENT
const TEXT := Color("e8edf6")        # three text roles: TEXT > MUTED > DIM
const MUTED := Color("a5b3d0")
const DIM := Color("7584a6")         # captions, meta, locked text
const KEY_BG := Color("0a1122")
const KEY_BORDER := Color("37466a")
const GOLD := Color("f5b942")
const GREEN := Color("4fd9a0")
const DANGER := Color("ff7a6e")

static var _fonts := {}
static var _theme: Theme


# ---------------------------------------------------------------- fonts

## "heading": big bold titles.  "label": tracked uppercase (menus, captions).
## "body": running text.  "body_bold": numbers, values, keycaps.
static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font
	match kind:
		"heading":
			f = _system(["Bahnschrift", "DIN Alternate", "Arial Narrow", "Arial"], 700)
		"label":
			var v := FontVariation.new()
			v.base_font = _system(["Bahnschrift", "DIN Alternate", "Arial"], 600)
			v.spacing_glyph = 2       # letter-spacing for uppercase labels
			f = v
		"caption":
			var v := FontVariation.new()
			v.base_font = _system(["Bahnschrift", "DIN Alternate", "Arial"], 600)
			v.spacing_glyph = 3
			f = v
		"body_bold":
			f = _system(["Segoe UI", "Inter", "Helvetica Neue", "Arial"], 600)
		_:
			f = _system(["Segoe UI", "Inter", "Helvetica Neue", "Arial"], 400)
	_fonts[kind] = f
	return f


static func _system(names: Array, weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	return f


# ---------------------------------------------------------------- theme

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 17
	t.set_color("font_color", "Label", TEXT)

	t.set_stylebox("panel", "PanelContainer", box(PANEL, PANEL_BORDER, 12, 1, 24))

	# Sliders: thin grey track, accent fill, round accent knob.
	var track := box(PANEL_BORDER.lightened(0.08), Color(0, 0, 0, 0), 2, 0, 0)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := box(ACCENT, Color(0, 0, 0, 0), 2, 0, 0)
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", circle_texture(16, ACCENT))
	t.set_icon("grabber_highlight", "HSlider", circle_texture(18, ACCENT.lightened(0.2)))
	t.set_stylebox("focus", "HSlider", box(Color(0, 0, 0, 0), Color(ACCENT, 0.5), 4, 1, 0))
	_theme = t
	return t


# ---------------------------------------------------------------- builders

static func box(bg: Color, border: Color, radius := 8, border_w := 1, pad := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.anti_aliasing = true
	return sb


static func label(text: String, kind := "body", size := 17, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Small, tracked, uppercase section label ("GAMEPLAY", "CONTROLS"...).
static func caption(text: String, color := DIM, size := 13) -> Label:
	# Uppercase as a Label setting, not .to_upper() on the text: the text stays
	# "Settings", which the translation knows (it wouldn't know "SETTINGS").
	var l := label(text, "caption", size, color)
	l.uppercase = true
	return l


static func heading(text: String, size := 52) -> Label:
	var l := label(text, "heading", size, TEXT)
	l.uppercase = true
	return l


## A filled circle as a texture (used for the slider knob).
static func circle_texture(d: int, color: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d * 0.5
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)   # 1-pixel anti-aliased edge
			img.set_pixel(x, y, Color(color, a))
	return ImageTexture.create_from_image(img)


## "1 block", "3 blocks": a count with its word, in the game's language. The
## French has its own rule for when to use the plural (French: 0 and 1 are
## singular). Both forms are in locale/fr.po.
static func count(n: int, one: String, many: String) -> String:
	return TranslationServer.translate_plural(one, many, n) % n


## The label for a physical key on THIS keyboard layout (W shows as Z on AZERTY).
static func key_name(physical: Key) -> String:
	var k := physical
	# The headless server (used by the automated tests) has no keyboard layout to ask.
	if DisplayServer.get_name() != "headless":
		k = DisplayServer.keyboard_get_keycode_from_physical(physical)
	var s := OS.get_keycode_string(k)
	match s:
		"Escape": s = "Esc"
		"CapsLock": s = "Caps Lock"
		"": return "?"
	return TranslationServer.translate(s)        # "Space" is "Espace" in French


## Current key for an input action, e.g. key_for("jump") -> "Space". While a
## controller is in use, its button instead ("A"), if the action has one;
## `keyboard_only` always gives the key (the key-binding page needs that).
static func key_for(action: String, keyboard_only := false) -> String:
	if Settings.using_pad and not keyboard_only:
		for e in InputMap.action_get_events(action):
			var name := Settings.pad_name(e)
			if name != "":
				return name
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return key_name(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)
	return "-"


## The four movement keys as one string, e.g. "WASD" (or "ZQSD" on AZERTY).
static func move_keys(keyboard_only := false) -> String:
	if Settings.using_pad and not keyboard_only:
		return TranslationServer.translate("Left stick")
	return key_for("move_forward") + key_for("move_left") + key_for("move_back") + key_for("move_right")


## Pin a control to a point of its parent (anchor 0..1 on each axis) plus a pixel
## offset. `gh`/`gv` say which way it grows from that point:
## Control.GROW_DIRECTION_END (right/down), _BEGIN (left/up) or _BOTH (centred).
static func pin(c: Control, anchor: Vector2, offset := Vector2.ZERO,
		gh := Control.GROW_DIRECTION_END, gv := Control.GROW_DIRECTION_END) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = offset.x
	c.offset_right = offset.x
	c.offset_top = offset.y
	c.offset_bottom = offset.y
	c.grow_horizontal = gh
	c.grow_vertical = gv


## "Key  description" pair used in footers (keycap + muted text).
static func key_hint(key: String, desc: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UIKeycap.make(key))
	var l := label(desc, "body", 14, MUTED)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row


static func footer_hints(pairs: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	for p in pairs:
		row.add_child(key_hint(p[0], p[1]))
	return row


## A full-screen page background (dark navy, light from the top, optional floor grid).
static func backdrop(grid := false) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ui_backdrop.gdshader")
	m.set_shader_parameter("grid_strength", 1.0 if grid else 0.0)
	r.material = m
	return r


## "‹ BACK" text button used at the bottom-left of full-screen menus.
static func back_link(on_press: Callable) -> Button:
	var b := Button.new()
	b.text = "‹  BACK"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font("label"))
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", ACCENT)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# No padding, so the text lines up exactly with the page margin it is pinned to.
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.pressed.connect(func(): Sfx.play("click", -8.0, 0.0))
	b.pressed.connect(on_press)
	return b


## Two-digit minutes: 01:12.40
static func time_text(t: float) -> String:
	if t < 0.0 or is_inf(t):
		return "--:--.--"
	return "%02d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
