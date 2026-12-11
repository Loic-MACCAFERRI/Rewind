@tool
class_name BouncePad
extends StaticBody3D
## A spring pad that throws the player high into the air.
##
## It has no state worth rewinding: whether you bounce depends only on where
## you are, and your position and velocity are already rewound by the player's
## own Rewindable. The squash of the spring is pure decoration.
##
## Launch height: a launch speed v reaches about v² / (2 × gravity_up) metres.
## With the player's gravity_up of 26: 16 m/s ≈ 4.9 m, 13 m/s ≈ 3.2 m.

@export var launch_speed := 16.0   ## upward speed given to the player (m/s)

const MAT_TOP := preload("res://materials/bounce.tres")
const MAT_BASE := preload("res://materials/metal.tres")

@onready var top: MeshInstance3D = $Top
@onready var detector: Area3D = $Detector

var _squash := 0.0     ## 1 just after a bounce, springs back to 0


func _ready() -> void:
	$Top.material_override = MAT_TOP
	$Base.material_override = MAT_BASE


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_squash = maxf(_squash - delta * 4.0, 0.0)
	# The spring pops up again with a little overshoot.
	top.position.y = 0.22 - 0.12 * sin(_squash * PI) + 0.04 * sin(_squash * 3.0 * PI) * _squash
	if TimeManager.is_rewinding or TimeManager.is_frozen:
		return
	for b in detector.get_overlapping_bodies():
		# Only while landing or standing, so jumping up through it doesn't stack.
		if b is Player and not b.dead and b.velocity.y <= 0.5:
			b.launch(launch_speed)
			_squash = 1.0
			Sfx.play_at("bounce", global_position, -4.0)
