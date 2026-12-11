class_name TimedSwitch
extends PressurePlate
## A clock switch: step on it and it stays "pressed" for `duration` seconds
## after you step off, counting down above it. Doors list it in `plates` like
## any pressure plate (it IS a PressurePlate, with a different rule for
## `is_pressed`), so a door linked to it opens for a limited time.
##
## The countdown is rewound, so rewinding gives you back exactly the time you
## rewound, no more: the race stays fair. Pair it with a gold door (which does
## not close when you rewind) for a puzzle where rewinding helps.

@export var duration := 5.0

@onready var rewindable: Rewindable = $Rewindable
@onready var countdown: Label3D = $Countdown
@onready var ring: MeshInstance3D = $Ring

var remaining := 0.0
var _last_whole := 0


func _ready() -> void:
	super()
	countdown.font = UIStyle.font("heading")
	countdown.visible = false


func _physics_process(delta: float) -> void:
	if rewindable.is_halted():
		_show()
		return
	var standing := false
	for b in get_overlapping_bodies():
		if b.is_in_group("presses_plates"):
			standing = true
			break
	if standing:
		remaining = duration      # refilled while something stands on it
	else:
		remaining = maxf(remaining - delta, 0.0)
	var pressed := remaining > 0.0
	if pressed != is_pressed:
		is_pressed = pressed
		Sfx.play_at("plate_down" if pressed else "plate_up", global_position)
		changed.emit(pressed)
	# A tick every whole second of the countdown.
	var whole := ceili(remaining)
	if whole != _last_whole and not standing and pressed:
		Sfx.play_at("tick", global_position, -6.0)
	_last_whole = whole
	_show()


func _show() -> void:
	is_pressed = remaining > 0.0
	top.material_override = MAT_LIT if is_pressed else MAT_IDLE
	top.position.y = lerpf(top.position.y, 0.03 if is_pressed else 0.1, 0.4)
	countdown.visible = is_pressed
	countdown.text = "%.1f" % remaining
	# The ring shrinks as time runs out.
	var f := remaining / duration
	ring.scale = Vector3(f, 1.0, f) if f > 0.0 else Vector3(0.001, 1.0, 0.001)


func _rewind_capture() -> Dictionary:
	return {"remaining": remaining}


func _rewind_apply(s: Dictionary) -> void:
	remaining = s.remaining
