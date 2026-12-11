@tool
class_name Conveyor
extends StaticBody3D
## A conveyor belt: carries whatever stands on it along its local -Z.
##
## Godot does the carrying for us: a StaticBody3D's `constant_linear_velocity`
## doesn't move the body itself, but a CharacterBody3D standing on it (the
## player, a box) gets that velocity added by move_and_slide(). So the belt has
## no state to rewind: rewinding moves you back, and the belt keeps rolling.
## While time runs backwards the chevrons scroll backwards too (just for show).

@export var size := Vector3(3, 0.5, 8):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export var speed := 3.5:          ## metres per second along local -Z (negative = +Z)
	set(v):
		speed = v
		if is_inside_tree():
			_update_velocity()

const SHADER := preload("res://shaders/conveyor.gdshader")
static var _material: ShaderMaterial

var _offset := 0.0


func _ready() -> void:
	_build()
	_update_velocity()


func _build() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	var bm := BoxMesh.new()
	bm.size = size
	$Mesh.mesh = bm
	$Mesh.material_override = _material
	var shape := BoxShape3D.new()
	shape.size = size
	$CollisionShape3D.shape = shape


func _update_velocity() -> void:
	# Local -Z turned into a world direction (the belt may be rotated).
	constant_linear_velocity = global_basis * Vector3(0, 0, -speed) if is_inside_tree() else Vector3.ZERO


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var dir := -1.0 if TimeManager.is_rewinding else (0.0 if TimeManager.is_frozen else 1.0)
	_offset += speed * delta * dir
	$Mesh.set_instance_shader_parameter("offset", _offset)
