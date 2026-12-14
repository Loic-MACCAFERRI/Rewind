extends Node
## Global player settings (autoload "Settings").
##
## Anything that wants to react to a change (e.g. the player camera's FOV)
## connects to `changed`. Every change is saved straight away to
## user://settings.cfg (on Windows: %APPDATA%/Godot/app_userdata/Rewind Runner/).

signal changed

const SAVE_PATH := "user://settings.cfg"
const SENSITIVITY_PER_STEP := 0.006   ## degrees per pixel for each point on the 1-100 slider

## Keys that can be rebound, with their defaults (physical keys, so they sit in
## the same place on QWERTY and AZERTY keyboards).
const DEFAULT_KEYS := {
	"jump": KEY_SPACE,
	"rewind": KEY_SHIFT,
	"toggle_view": KEY_V,
	"respawn": KEY_R,
	"restart": KEY_U,
	"pause": KEY_ESCAPE,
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
## The game's language: "" follows the computer's (French if it's in French,
## English otherwise), or "en" / "fr". The French text is in locale/fr.po.
var language := ""
const LANGUAGES := ["en", "fr"]   ## the languages the game has


func _ready() -> void:
	load_settings()
	apply()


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
	cfg.set_value("gameplay", "start_first_person", start_first_person)
	cfg.set_value("gameplay", "language", language)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.save(SAVE_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	mouse_sensitivity = cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity)
	invert_y = cfg.get_value("input", "invert_y", invert_y)
	keys = cfg.get_value("input", "keys", {})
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
