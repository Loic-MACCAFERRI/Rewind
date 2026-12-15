extends Node
## Global player settings (autoload "Settings").
##
## Anything that wants to react to a change (e.g. the player camera's FOV)
## connects to `changed`. Every change is saved straight away to
## user://settings.cfg (on Windows: %APPDATA%/Godot/app_userdata/Rewind Runner/).

signal changed
## The player switched between keyboard + mouse and a game controller: the
## key hints on screen change to match (UIStyle.key_for).
signal device_changed

var save_path := "user://settings.cfg"   ## (the tests save somewhere else, to leave yours alone)
const SENSITIVITY_PER_STEP := 0.006   ## degrees per pixel for each point on the 1-100 slider

## Keys that can be rebound, with their defaults (physical keys, so they sit in
## the same place on QWERTY and AZERTY keyboards).
const DEFAULT_KEYS := {
	"jump": KEY_SPACE,
	"rewind": KEY_SHIFT,
	# Not Ctrl, the usual sneak key: sneaking and then rewinding would press
	# Ctrl + Shift, which switches the keyboard layout in Windows.
	"sneak": KEY_C,
	"toggle_view": KEY_V,
	"respawn": KEY_R,
	"restart": KEY_U,
	"pause": KEY_ESCAPE,
}

## The level editor's keys, changed on its own "Keys" page. They're input
## actions like the others, but kept apart from the game's: the same key can do
## one thing in the editor and another in the game (Shift: down / rewind).
const EDITOR_KEYS := {
	"editor_forward": KEY_W,
	"editor_back": KEY_S,
	"editor_left": KEY_A,
	"editor_right": KEY_D,
	"editor_up": KEY_CAPSLOCK,
	"editor_down": KEY_SHIFT,
	"editor_fast": KEY_SPACE,
	"editor_turn": KEY_R,
	"editor_block_height": KEY_H,
	"editor_pick_height": KEY_G,
	"editor_erase": KEY_X,
	"editor_tab": KEY_TAB,
	"editor_home": KEY_F,
	"editor_test": KEY_T,
}

var mouse_sensitivity := 0.3      ## degrees of rotation per pixel of mouse movement
var fov := 80.0                   ## camera vertical field of view in degrees
var invert_y := false
var start_first_person := false
var master_volume := 0.8          ## all volumes 0..1
var music_volume := 0.6
var sfx_volume := 0.85
var fullscreen := false
var vsync := true
var keys := {}                    ## action -> physical keycode (only rebound ones)
var editor_keys := {}             ## the same, for EDITOR_KEYS
## The game's language: "" follows the computer's (French if it's in French,
## English otherwise), or "en" / "fr". The French text is in locale/fr.po.
var language := ""
const LANGUAGES := ["en", "fr"]   ## the languages the game has

## True while a game controller is what the player is using (the last thing
## they touched was the pad, not the keyboard or the mouse).
var using_pad := false
const PAD_LOOK_SPEED := 3.0       ## radians per second, right stick all the way, at the default sensitivity


func _ready() -> void:
	_add_pad_controls()
	for action in EDITOR_KEYS:
		InputMap.add_action(action)
		_apply_key(action, EDITOR_KEYS[action])
	load_settings()
	apply()


# ---------------------------------------------------------------- game controllers

## A game controller works everywhere, as well as the keyboard: these are
## added to the actions in project.godot when the game starts. (In code rather
## than in project.godot so they're all in one readable place, and so
## rebinding a key, which only replaces keyboard keys, never touches them.)
## Xbox names; a PlayStation or Switch pad has the same buttons in the same
## places (A is Cross on PlayStation, B on Switch...).
##   left stick / D-pad   move              A      jump
##   right stick          look around       RT, RB rewind (hold)
##   LT                   sneak (hold)
##   Y                    switch camera     View   last checkpoint
##   Menu                 pause             B      back, in menus
func _add_pad_controls() -> void:
	var pad := {
		"move_left": [_axis(JOY_AXIS_LEFT_X, -1.0), _button(JOY_BUTTON_DPAD_LEFT)],
		"move_right": [_axis(JOY_AXIS_LEFT_X, 1.0), _button(JOY_BUTTON_DPAD_RIGHT)],
		"move_forward": [_axis(JOY_AXIS_LEFT_Y, -1.0), _button(JOY_BUTTON_DPAD_UP)],
		"move_back": [_axis(JOY_AXIS_LEFT_Y, 1.0), _button(JOY_BUTTON_DPAD_DOWN)],
		"jump": [_button(JOY_BUTTON_A)],
		"rewind": [_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), _button(JOY_BUTTON_RIGHT_SHOULDER)],
		"sneak": [_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"toggle_view": [_button(JOY_BUTTON_Y)],
		"respawn": [_button(JOY_BUTTON_BACK)],
		"pause": [_button(JOY_BUTTON_START)],
		# Looking around: new actions, only for the right stick.
		"look_left": [_axis(JOY_AXIS_RIGHT_X, -1.0)],
		"look_right": [_axis(JOY_AXIS_RIGHT_X, 1.0)],
		"look_up": [_axis(JOY_AXIS_RIGHT_Y, -1.0)],
		"look_down": [_axis(JOY_AXIS_RIGHT_Y, 1.0)],
		# Menus: Godot's ui_ actions have the D-pad already; the stick too.
		"ui_left": [_axis(JOY_AXIS_LEFT_X, -1.0)],
		"ui_right": [_axis(JOY_AXIS_LEFT_X, 1.0)],
		"ui_up": [_axis(JOY_AXIS_LEFT_Y, -1.0)],
		"ui_down": [_axis(JOY_AXIS_LEFT_Y, 1.0)],
	}
	for action: String in pad:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for e: InputEvent in pad[action]:
			var known := false
			for had in InputMap.action_get_events(action):
				known = known or had.is_match(e)
			if not known:
				InputMap.action_add_event(action, e)


static func _button(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.device = -1                            # any controller
	return e


static func _axis(axis: JoyAxis, way: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = way
	e.device = -1
	return e


## Notice which one the player is using: a button or a real stick push means
## the controller; a key, a click or a real mouse move means the keyboard.
## (Small stick wobbles and mouse jitter don't count.)
func _input(event: InputEvent) -> void:
	var pad := using_pad
	if event is InputEventJoypadButton and event.pressed:
		pad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		pad = true
	elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		pad = false
	elif event is InputEventMouseMotion and event.relative.length() > 6.0:
		pad = false
	if pad != using_pad:
		using_pad = pad
		device_changed.emit()


## The name of a controller button or stick, as printed on an Xbox pad.
static func pad_name(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		match e.button_index:
			JOY_BUTTON_A: return "A"
			JOY_BUTTON_B: return "B"
			JOY_BUTTON_X: return "X"
			JOY_BUTTON_Y: return "Y"
			JOY_BUTTON_LEFT_SHOULDER: return "LB"
			JOY_BUTTON_RIGHT_SHOULDER: return "RB"
			JOY_BUTTON_BACK: return "View"
			JOY_BUTTON_START: return "Menu"
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
				return TranslationServer.translate("D-pad")
	elif e is InputEventJoypadMotion:
		match e.axis:
			JOY_AXIS_TRIGGER_LEFT: return "LT"
			JOY_AXIS_TRIGGER_RIGHT: return "RT"
			JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y: return TranslationServer.translate("Left stick")
			JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y: return TranslationServer.translate("Right stick")
	return ""


## Push the current values to the engine, save them, and tell listeners.
func apply() -> void:
	_apply_language()
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("Sfx", sfx_volume)
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(
				DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	save_settings()
	changed.emit()


## Tell Godot which language to use. Every Label and Button then shows the
## French for its text by itself (that's Godot's "auto translate"); text put
## together in code (with numbers or names in it) goes through tr() first.
func _apply_language() -> void:
	var lang := language
	if lang == "":
		lang = OS.get_locale_language()           # the computer's: "fr", "en", "de"...
	if lang not in LANGUAGES:
		lang = "en"
	if TranslationServer.get_locale() != lang:
		TranslationServer.set_locale(lang)


## The language actually in use ("en" or "fr").
func current_language() -> String:
	return TranslationServer.get_locale().left(2)


func _set_bus(bus_name: String, volume: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus != -1:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))


## Mouse sensitivity as shown in the menu (1..100).
func sensitivity_steps() -> int:
	return roundi(mouse_sensitivity / SENSITIVITY_PER_STEP)


func set_sensitivity_steps(steps: float) -> void:
	mouse_sensitivity = steps * SENSITIVITY_PER_STEP


# ---------------------------------------------------------------- key bindings

## Replace the keyboard key of `action` (mouse buttons bound to it are kept).
func rebind(action: String, physical: Key) -> void:
	keys[action] = physical
	_apply_key(action, physical)
	apply()


## The key an editor action has now.
func editor_key(action: String) -> Key:
	return editor_keys.get(action, EDITOR_KEYS[action])


func rebind_editor(action: String, physical: Key) -> void:
	editor_keys[action] = physical
	_apply_key(action, physical)
	apply()


func reset_editor_keys() -> void:
	editor_keys.clear()
	for action in EDITOR_KEYS:
		_apply_key(action, EDITOR_KEYS[action])
	apply()


func _apply_key(action: String, physical: Key) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	var ev := InputEventKey.new()
	ev.physical_keycode = physical
	InputMap.action_add_event(action, ev)


func reset_to_defaults() -> void:
	mouse_sensitivity = 0.3
	fov = 80.0
	invert_y = false
	start_first_person = false
	master_volume = 0.8
	music_volume = 0.6
	sfx_volume = 0.85
	fullscreen = false
	vsync = true
	keys.clear()
	for action in DEFAULT_KEYS:
		_apply_key(action, DEFAULT_KEYS[action])
	apply()


# ---------------------------------------------------------------- save / load

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("input", "keys", keys)
	cfg.set_value("input", "editor_keys", editor_keys)
	cfg.set_value("gameplay", "start_first_person", start_first_person)
	cfg.set_value("gameplay", "language", language)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.save(save_path)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	mouse_sensitivity = cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity)
	invert_y = cfg.get_value("input", "invert_y", invert_y)
	keys = cfg.get_value("input", "keys", {})
	editor_keys = cfg.get_value("input", "editor_keys", {})
	start_first_person = cfg.get_value("gameplay", "start_first_person", start_first_person)
	language = cfg.get_value("gameplay", "language", language)
	fov = cfg.get_value("video", "fov", fov)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	vsync = cfg.get_value("video", "vsync", vsync)
	master_volume = cfg.get_value("audio", "master_volume", master_volume)
	music_volume = cfg.get_value("audio", "music_volume", music_volume)
	sfx_volume = cfg.get_value("audio", "sfx_volume", sfx_volume)
	for action in keys:
		if InputMap.has_action(action):
			_apply_key(action, keys[action])
	for action in editor_keys.keys():
		if EDITOR_KEYS.has(action):
			_apply_key(action, editor_keys[action])
		else:
			editor_keys.erase(action)        # an action from another version of the game
