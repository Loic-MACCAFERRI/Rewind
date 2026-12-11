@tool
class_name PhaseBlock
extends StaticBody3D
## A platform that blinks in and out on a fixed rhythm: solid for `on_time`
## seconds, gone for `off_time`. It flickers for the last half second before it
## vanishes, so you know to jump. While gone it shows a faint outline.
##
## Its state is a pure function of `t`, which is rewound: rewinding brings a
## vanished block back. A gold block ignores the rewind and keeps its rhythm.

@export var size := Vector3(3, 0.5, 3):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export var on_time := 2.0
@export var off_time := 1.5
@export_range(0.0, 1.0) var phase := 0.0   ## start offset within the cycle (0..1)

const MAT := preload("res://materials/phase.tres")
const MAT_GOLD := preload("res://materials/gold.tres")
const WARN_TIME := 0.5

@onready var rewindable = get_node_or_null("Rewindable")

var t := 0.0
var solid := true
var _mat: StandardMaterial3D


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		return
	t = phase * (on_time + off_time)
	_mat = ((MAT_GOLD if rewindable.time_immune else MAT) as StandardMaterial3D).duplicate()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	$Mesh.material_override = _mat
	_update(true)


func _build() -> void:
	var bm := BoxMesh.new()
	bm.size = size
	$Mesh.mesh = bm
	$Mesh.material_override = MAT
	var shape := BoxShape3D.new()
	shape.size = size
	$CollisionShape3D.shape = shape


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not rewindable.is_halted():
		t += delta
	_update()


func _update(force := false) -> void:
	var c := fposmod(t, on_time + off_time)
	var now_solid := c < on_time
	if now_solid != solid or force:
		solid = now_solid
		$CollisionShape3D.set_deferred("disabled", not solid)
		if not force and not TimeManager.is_rewinding:
			Sfx.play_at("plate_up" if solid else "plate_down", global_position, -10.0)
	var alpha := 1.0
	if not solid:
		alpha = 0.12
	elif c > on_time - WARN_TIME:
		alpha = 0.35 if fmod(c * 12.0, 2.0) < 1.0 else 1.0   # flicker before vanishing
	_mat.albedo_color.a = alpha
	_mat.emission_energy_multiplier = 0.5 * alpha


func _rewind_capture() -> Dictionary:
	return {"t": t}


func _rewind_apply(s: Dictionary) -> void:
	t = s.t
