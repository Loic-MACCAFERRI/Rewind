@tool
class_name Spikes
extends Area3D
## A bed of red spikes. Kills the player on touch.
## `size` is the footprint in metres (x, z); spikes are generated to fill it.

@export var size := Vector2(2, 2):
	set(v):
		size = v
		if is_inside_tree():
			_build()

const MAT_SPIKE := preload("res://materials/hazard.tres")
const MAT_BASE := preload("res://materials/hazard_dark.tres")
const SPACING := 0.5


func _ready() -> void:
	_build()


func _build() -> void:
	var holder := $Visual as Node3D
	for c in holder.get_children():
		c.queue_free()
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, 0.12, size.y)
	base.mesh = bm
	base.position.y = 0.06
	base.material_override = MAT_BASE
	holder.add_child(base)

	# One MultiMesh draws all the cones in a single draw call.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.18
	cone.height = 0.55
	cone.radial_segments = 8
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	var nx := maxi(1, int(size.x / SPACING))
	var nz := maxi(1, int(size.y / SPACING))
	mm.instance_count = nx * nz
	for ix in nx:
		for iz in nz:
			var p := Vector3((ix + 0.5) * size.x / nx - size.x * 0.5, 0.39,
					(iz + 0.5) * size.y / nz - size.y * 0.5)
			mm.set_instance_transform(ix * nz + iz, Transform3D(Basis(), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = MAT_SPIKE
	holder.add_child(mmi)

	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x - 0.1, 0.5, size.y - 0.1)
	$CollisionShape3D.shape = shape
	$CollisionShape3D.position.y = 0.3


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or TimeManager.is_rewinding:
		return
	for b in get_overlapping_bodies():
		if b is Player:
			b.die()
