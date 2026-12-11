@tool
class_name MovingPlatform
extends AnimatableBody3D
## A platform that moves back and forth between its start position and
## start + move_offset.
##
## AnimatableBody3D is the right node for this: when moved in _physics_process
## with "Sync to Physics" on, a CharacterBody3D standing on it is carried along
## automatically (move_and_slide reads the platform's velocity).
##
## Its position is a pure function of the time value `t`, so rewinding only needs
## to restore `t` (plus the transform, which Rewindable records anyway).

@export var size := Vector3(3, 0.5, 3):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export var move_offset := Vector3(0, 0, -6)  ## where it travels to, relative to its start
@export var period := 5.0                     ## seconds for a full there-and-back trip
@export_range(0.0, 1.0) var phase := 0.0      ## start offset within the cycle (0..1)
@export var hold_at_ends := 0.6               ## fraction of easing (0 = linear, 1 = smooth stops)

const MAT_BLUE := preload("res://materials/interactive.tres")
const MAT_GOLD := preload("res://materials/gold.tres")

@onready var rewindable = get_node_or_null("Rewindable")

var t := 0.0
var speed_scale := 1.0        ## 1 = normal; tween it to 0 to make the platform glide to a stop
var _origin := Vector3.ZERO


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		return
	_origin = position
	t = phase * period
	position = _origin + move_offset * _curve()


func _build() -> void:
	var bm := BoxMesh.new()
	bm.size = size
	$Mesh.mesh = bm
	var immune: bool = has_node("Rewindable") and $Rewindable.time_immune
	$Mesh.material_override = MAT_GOLD if immune else MAT_BLUE
	var shape := BoxShape3D.new()
	shape.size = size
	$CollisionShape3D.shape = shape


func _curve() -> float:
	# 0 -> 1 -> 0 over one period. Mix of linear and cosine easing.
	var x := fposmod(t / period, 1.0)
	var tri := 1.0 - absf(x * 2.0 - 1.0)
	var smooth := 0.5 - 0.5 * cos(TAU * x)
	return lerpf(tri, smooth, hold_at_ends)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or rewindable.is_halted():
		return
	t += delta * speed_scale
	position = _origin + move_offset * _curve()


func _rewind_capture() -> Dictionary:
	return {"t": t}


func _rewind_apply(s: Dictionary) -> void:
	t = s.t
