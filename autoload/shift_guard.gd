extends Node
## Stops Shift from getting stuck (autoload "ShiftGuard"): without this, the
## rewind sometimes kept going after the key was let go, until Shift was
## pressed again.
##
## WHY IT HAPPENS (Godot 4.7 on Windows)
## While a key is held, Windows repeats "key pressed" about 30 times a second.
## Godot learns about a Shift RELEASE from another channel (raw input), and
## each frame it reads that channel first, then the ordinary key messages. So
## when a repeat and the release fall in the same frame:
##
##   what happened:    pressed (repeat), released
##   what Godot sees:  released, pressed (repeat)   <- Shift looks held for ever
##
## THE FIX
## Nobody can let go of a key and press it again within one frame. So a Shift
## press that arrives in the same frame as a Shift release is an old one that
## came late, and we send the release again, after it. Doing it here, on the
## key itself, repairs every action that uses Shift (the rewind, flying down in
## the level editor...), whatever the player has set it to.
##
## If a slow frame ever makes this guess wrong, the next repeat puts Shift
## back: it arrives in a later frame, so it is left alone.

var _released_frame := -1    ## the frame Shift was last let go in


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# This signal comes before any _input(), so nothing can hide an event from us.
	get_window().window_input.connect(_on_window_input)


func _on_window_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or key.physical_keycode != KEY_SHIFT:
		return
	var frame := Engine.get_process_frames()
	if not key.pressed:
		_released_frame = frame
	elif frame == _released_frame:
		# A copy of the late press, turned into a release (the copy keeps the
		# same keyboard and key, so it undoes exactly that press).
		var release := key.duplicate() as InputEventKey
		release.pressed = false
		release.echo = false
		Input.parse_input_event(release)
