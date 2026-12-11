class_name MapMotion
extends Node3D
## Makes a world-map decoration move: spin around an axis and/or bob up and
## down. Put the shapes inside this node and they move with it.

var spin_axis := Vector3.ZERO   ## local axis to turn around (zero = no spin)
var spin_speed := 0.0           ## radians per second
var bob := 0.0                  ## metres up and down
var bob_speed := 1.0
var phase := 0.0                ## so many bobbing things don't move in sync

var _base_y := 0.0
var _t := 0.0


func _ready() -> void:
	_base_y = position.y


func _process(delta: float) -> void:
	_t += delta
	if spin_axis != Vector3.ZERO:
		rotate_object_local(spin_axis.normalized(), spin_speed * delta)
	if bob > 0.0:
		position.y = _base_y + sin(_t * bob_speed + phase) * bob
