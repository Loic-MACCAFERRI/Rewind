@tool
class_name PushableBox
extends CharacterBody3D
## A box the player can push by walking into it. Presses pressure plates.
##
## It's a CharacterBody3D (not a RigidBody3D) on purpose: kinematic boxes move
## exactly as we tell them, which makes puzzles predictable and rewind trivial.
## Tick "Time Immune" on the Rewindable child to make it a golden box.

@export var size := 1.2:
	set(v):
		size = v
		if is_inside_tree():
			_build()

const MAT_BLUE := preload("res://materials/interactive.tres")
const MAT_GOLD := preload("res://materials/gold.tres")
const GRAVITY := 30.0
const FRICTION := 30.0

# Untyped on purpose: in @tool scripts the editor only sees a placeholder.
@onready var rewindable = get_node_or_null("Rewindable")

var _push := Vector3.ZERO
var _spawn: Transform3D
var _push_sound_cd := 0.0
## true while the box flies through the air after launch(): no friction slows
## it down until it lands. It's part of the rewind snapshot (_rewind_capture),
## so a box rewound back into the air flies on the same way when time resumes.
var _flying := false
## 1 = full size, less = squashed flat (by the Foreman's hammer): the box is
## that fraction of its height, standing on the same floor. It's part of the
## rewind snapshot, so rewinding a crushed box makes it grow back.
var squash := 1.0:
	set(v):
		squash = v
		if is_inside_tree():
			_apply_squash()
var _shape: BoxShape3D


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		return
	add_to_group("presses_plates")
	_spawn = global_transform


func _build() -> void:
	var mesh := $Mesh as MeshInstance3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	mesh.mesh = bm
	mesh.position.y = size * 0.5
	var immune: bool = has_node("Rewindable") and $Rewindable.time_immune
	mesh.material_override = MAT_GOLD if immune else MAT_BLUE
	_shape = BoxShape3D.new()
	$CollisionShape3D.shape = _shape
	_apply_squash()


## Mesh and collision at `squash` of the full height, still sitting on the floor.
func _apply_squash() -> void:
	if _shape == null:
		return
	var mesh := $Mesh as MeshInstance3D
	mesh.scale.y = squash
	mesh.position.y = size * 0.5 * squash
	_shape.size = Vector3(size - 0.02, (size - 0.02) * squash, size - 0.02)
	$CollisionShape3D.position.y = size * 0.5 * squash


## Called by the player every frame it walks into us.
func push(v: Vector3) -> void:
	if is_on_floor():
		_push = v


## Throw the box (used by the Regulator, whose gears spit boxes out). It
## flies with this velocity, under gravity only, until it lands.
func launch(v: Vector3) -> void:
	velocity = v
	_flying = true


func is_flying() -> bool:
	return _flying


func _rewind_capture() -> Dictionary:
	return {"fly": _flying, "sq": squash}


func _rewind_apply(s: Dictionary) -> void:
	_flying = s.fly
	if s.sq != squash:
		squash = s.sq


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or rewindable.is_halted():
		_push = Vector3.ZERO
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	if _push != Vector3.ZERO:
		velocity.x = _push.x
		velocity.z = _push.z
		_push_sound_cd -= delta
		if _push_sound_cd <= 0.0:
			Sfx.play_at("push", global_position, -6.0)
			_push_sound_cd = 0.2
	elif not _flying:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)
	_push = Vector3.ZERO
	move_and_slide()
	if _flying and is_on_floor() and velocity.y <= 0.0:
		_flying = false          # landed: friction stops it from here

	# Fell into the void: put it back where it started.
	if global_position.y < GameState.kill_y:
		global_transform = _spawn
		velocity = Vector3.ZERO
		_flying = false
