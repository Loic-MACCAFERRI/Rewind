@tool
class_name Door
extends AnimatableBody3D
## A door that slides open while its pressure plate(s) are pressed.
##
## `open_amount` (0 = closed, 1 = open) moves towards its target at a fixed speed.
## It is recorded for rewind, so rewinding shows the door closing/opening backwards.

@export var size := Vector3(4, 4, 0.5):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export var plates: Array[NodePath] = []
@export var require_all := true          ## all plates needed (true) or any plate (false)
@export var open_offset := Vector3(0, 3.9, 0)
@export var open_speed := 1.5            ## open_amount per second when opening
@export var close_speed := 0.8           ## ...and when closing (slower = more forgiving)

const MAT_BLUE := preload("res://materials/interactive.tres")
const MAT_GOLD := preload("res://materials/gold.tres")

@onready var rewindable = get_node_or_null("Rewindable")

var open_amount := 0.0
var _origin := Vector3.ZERO
var _plates: Array[PressurePlate] = []
var _was_moving := false


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		return
	_origin = position
	for p in plates:
		var plate := get_node_or_null(p) as PressurePlate
		if plate:
			_plates.append(plate)
		else:
			push_warning("%s: plate %s not found" % [name, p])


func _build() -> void:
	var bm := BoxMesh.new()
	bm.size = size
	$Mesh.mesh = bm
	$Mesh.position.y = size.y * 0.5
	var immune: bool = has_node("Rewindable") and $Rewindable.time_immune
	$Mesh.material_override = MAT_GOLD if immune else MAT_BLUE
	var shape := BoxShape3D.new()
	shape.size = size
	$CollisionShape3D.shape = shape
	$CollisionShape3D.position.y = size.y * 0.5


func _should_open() -> bool:
	if _plates.is_empty():
		return false
	for p in _plates:
		if require_all and not p.is_pressed:
			return false
		if not require_all and p.is_pressed:
			return true
	return require_all


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or rewindable.is_halted():
		return
	var prev := open_amount
	if _should_open():
		open_amount = minf(open_amount + open_speed * delta, 1.0)
	else:
		open_amount = maxf(open_amount - close_speed * delta, 0.0)
	var moving := not is_equal_approx(prev, open_amount)
	if moving and not _was_moving:
		Sfx.play_at("door", global_position, -3.0)
	_was_moving = moving
	position = _origin + open_offset * smoothstep(0.0, 1.0, open_amount)


func _rewind_capture() -> Dictionary:
	return {"open": open_amount}


func _rewind_apply(s: Dictionary) -> void:
	open_amount = s.open
