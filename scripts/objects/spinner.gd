@tool
class_name Spinner
extends Node3D
## A sweeper: a red bar turning around a metal hub. Touching the bar kills.
## Jump over it as it comes round (it sits at knee height).
##
## Like the moving platform, its angle is a pure function of a time value `t`,
## so rewinding only has to restore `t`. A gold (time-immune) spinner keeps
## turning while you rewind, so the gap you rewound towards may be gone.

@export var length := 3.0:              ## from the hub to the tip of the bar
	set(v):
		length = v
		if is_inside_tree():
			_build()
@export var two_sided := false:         ## a bar through both sides of the hub
	set(v):
		two_sided = v
		if is_inside_tree():
			_build()
@export var turn_speed := 90.0          ## degrees per second (negative = clockwise)
@export var start_angle := 0.0          ## degrees
@export var bar_height := 0.55          ## centre of the bar above the floor

const MAT_BAR := preload("res://materials/hazard.tres")
const MAT_HUB := preload("res://materials/metal.tres")
const THICK := 0.32

@onready var rewindable = get_node_or_null("Rewindable")

var t := 0.0


func _ready() -> void:
	_build()
	_apply_angle()


func _build() -> void:
	var hub := CylinderMesh.new()
	hub.top_radius = 0.35
	hub.bottom_radius = 0.45
	hub.height = bar_height + 0.45
	$Hub.mesh = hub
	$Hub.position.y = hub.height / 2
	$Hub.material_override = MAT_HUB
	var hub_shape := CylinderShape3D.new()
	hub_shape.radius = 0.42
	hub_shape.height = hub.height
	$HubBody/CollisionShape3D.shape = hub_shape
	$HubBody/CollisionShape3D.position.y = hub.height / 2

	# The bar runs along the arm's local +X (and -X too when two-sided).
	var reach := length * (2.0 if two_sided else 1.0)
	var bar := BoxMesh.new()
	bar.size = Vector3(reach, THICK, THICK)
	$Arm/Bar.mesh = bar
	$Arm/Bar.material_override = MAT_BAR
	var centre_x := 0.0 if two_sided else length / 2
	$Arm/Bar.position = Vector3(centre_x, bar_height, 0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(reach, THICK + 0.1, THICK + 0.1)
	$Arm/Hazard/CollisionShape3D.shape = shape
	$Arm/Hazard/CollisionShape3D.position = $Arm/Bar.position


func _apply_angle() -> void:
	$Arm.rotation.y = deg_to_rad(start_angle + turn_speed * t)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not rewindable.is_halted():
		t += delta
	_apply_angle()
	if TimeManager.is_rewinding:
		return
	for b in $Arm/Hazard.get_overlapping_bodies():
		if b is Player:
			b.die()


func _rewind_capture() -> Dictionary:
	return {"t": t}


func _rewind_apply(s: Dictionary) -> void:
	t = s.t
