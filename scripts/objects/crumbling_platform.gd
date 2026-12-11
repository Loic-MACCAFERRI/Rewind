@tool
class_name CrumblingPlatform
extends StaticBody3D
## Shakes when something stands on it, then falls away.
## By default it never comes back... unless you rewind time.
##
## State machine:  SOLID --(stepped on)--> SHAKING --(timer)--> FALLEN
## The whole state (enum + timer) is captured for rewind, so rewinding through
## the collapse rebuilds the platform.

enum State { SOLID, SHAKING, FALLEN }

@export var size := Vector3(2.5, 0.5, 2.5):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export var shake_time := 0.6      ## seconds between being touched and falling
@export var respawn_time := 0.0    ## 0 = never respawns on its own
## Off = standing on it is safe; only smash() breaks it (the boss arena uses
## this: there the pendulum breaks the tiles, not your feet).
@export var crumble_on_touch := true

const MAT := preload("res://materials/crumble.tres")
const FALL_DISTANCE := 6.0

@onready var rewindable = get_node_or_null("Rewindable")
@onready var mesh: MeshInstance3D = $Mesh
@onready var detector: Area3D = $Detector

var state := State.SOLID
var timer := 0.0
var _pop := 1.0     ## 0 -> 1 while a restored tile grows back in (just a look)
var _mat: Material       ## our own copy of the look (MAT, or one set by restyle())


func _ready() -> void:
	_build()
	if Engine.is_editor_hint():
		return
	add_to_group("crumbling")
	_mat = MAT.duplicate()     # our own copy, so we can tint just this platform
	mesh.material_override = _mat
	_apply_visuals()


func _build() -> void:
	var bm := BoxMesh.new()
	bm.size = size
	$Mesh.mesh = bm
	$Mesh.material_override = MAT
	var shape := BoxShape3D.new()
	shape.size = size
	$CollisionShape3D.shape = shape
	# Thin trigger volume sitting just on top of the platform.
	var dshape := BoxShape3D.new()
	dshape.size = Vector3(size.x - 0.1, 0.4, size.z - 0.1)
	$Detector/CollisionShape3D.shape = dshape
	$Detector.position.y = size.y * 0.5 + 0.2


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or rewindable.is_halted():
		return
	match state:
		State.SOLID:
			_pop = minf(_pop + delta * 3.0, 1.0)
			# Polling overlaps (instead of using body_entered) keeps this correct
			# after a rewind teleports bodies around.
			for b in detector.get_overlapping_bodies():
				if crumble_on_touch and b.is_in_group("presses_plates"):
					state = State.SHAKING
					timer = 0.0
					Sfx.play_at("shake", global_position, -4.0)
					break
		State.SHAKING:
			timer += delta
			if timer >= shake_time:
				state = State.FALLEN
				timer = 0.0
				Sfx.play_at("crumble", global_position)
		State.FALLEN:
			timer += delta
			if respawn_time > 0.0 and timer >= respawn_time:
				state = State.SOLID
				timer = 0.0
	_apply_visuals()


## Swap the look for another material (a world's own style: see Scenery).
## We keep our own copy, since each tile tints itself.
func restyle(look: Material) -> void:
	_mat = look.duplicate()
	mesh.material_override = _mat
	_apply_visuals()


## Fade the tile towards `target` by `amount` (0..1): the plain material
## changes its colour, a shader material (like the stone) has a "flash" setting.
func _tint(target: Color, amount: float) -> void:
	if _mat is ShaderMaterial:
		(_mat as ShaderMaterial).set_shader_parameter("flash", Color(target.r, target.g, target.b, amount))
	else:
		(_mat as StandardMaterial3D).albedo_color = MAT.albedo_color.lerp(target, amount)


## Break right now, skipping the shake (the boss's pendulum does this).
func smash() -> void:
	if state == State.FALLEN:
		return
	state = State.FALLEN
	timer = 0.0
	Sfx.play_at("crumble", global_position, -6.0)
	_apply_visuals()


## Back to solid at once (used when a boss is beaten). With `animate` the tile
## pops up from below instead of just appearing.
func restore(animate := false) -> void:
	if animate:   # every tile bobs, so the rebuild reads as a ripple across the floor
		_pop = 0.0
	state = State.SOLID
	timer = 0.0
	_apply_visuals()


func _apply_visuals() -> void:
	var solid := state != State.FALLEN
	$CollisionShape3D.disabled = not solid
	match state:
		State.SOLID:
			# After restore(true): rise from below, slowing down as it arrives.
			var k := 1.0 - pow(1.0 - _pop, 3.0)
			mesh.position = Vector3(0, -0.8 * (1.0 - k), 0)
			mesh.visible = true
			_tint(Color(1, 0.9, 0.6), (1.0 - _pop) * 0.8)
		State.SHAKING:
			var k := timer / shake_time
			mesh.position = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.06 * (0.5 + k)
			mesh.visible = true
			_tint(Color(0.9, 0.3, 0.2), k)
		State.FALLEN:
			# Falls and shrinks over 1 second, then hides.
			var k := clampf(timer, 0.0, 1.0)
			mesh.position = Vector3(0, -FALL_DISTANCE * k * k, 0)
			mesh.scale = Vector3.ONE * (1.0 - 0.6 * k)
			mesh.visible = k < 1.0
			return
	mesh.scale = Vector3.ONE


func _rewind_capture() -> Dictionary:
	return {"state": state, "timer": timer}


func _rewind_apply(s: Dictionary) -> void:
	state = s.state
	timer = s.timer
	_apply_visuals()
