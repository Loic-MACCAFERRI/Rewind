class_name Rewindable
extends Node
## Reusable rewind component. Add it as a CHILD of any Node3D to make that node
## rewindable. No code is needed in the parent for the basics:
##   - global transform (position + rotation) is always recorded
##   - velocity is recorded for CharacterBody3D / RigidBody3D parents
##   - an AnimationPlayer (optional export) is recorded and plays backwards
##
## For extra state (door open amount, crumble timer...), the parent can define:
##     func _rewind_capture() -> Dictionary      # return whatever you need
##     func _rewind_apply(state: Dictionary)     # put it back
##
## In its own _physics_process the parent should start with:
##     if rewindable.is_halted(): return
## so that it doesn't fight the playback.
##
## Ticking `time_immune` makes the object ignore rewind entirely and gives it a
## golden glow so the player can tell.

const GLOW_SHADER := preload("res://shaders/immune_glow.gdshader")

@export var time_immune := false
@export var animation_player: AnimationPlayer
@export var record_transform := true

var target: Node3D

# Ring buffer: a fixed-size array we write into in a circle. `_head` is where the
# next snapshot goes, `_count` how many valid snapshots there are (max MAX_FRAMES).
var _buffer: Array = []
var _head := 0
var _count := 0

static var _glow_material: ShaderMaterial


func _enter_tree() -> void:
	target = get_parent() as Node3D
	TimeManager.register(self)


func _exit_tree() -> void:
	TimeManager.unregister(self)


func _ready() -> void:
	_buffer.resize(TimeManager.MAX_FRAMES)
	TimeManager.rewind_started.connect(_on_rewind_started)
	TimeManager.rewind_stopped.connect(_on_rewind_stopped)
	if time_immune:
		_add_immune_glow()


## True when the parent should NOT run its normal logic this frame.
func is_halted() -> bool:
	if TimeManager.is_frozen and not TimeManager.is_rewinding:
		return true  # player is dead: everything waits
	return TimeManager.is_rewinding and not time_immune


func clear_history() -> void:
	_head = 0
	_count = 0


func history_size() -> int:
	return _count


# ---------------------------------------------------------------- record / playback

func record() -> void:
	if time_immune or target == null:
		return
	_buffer[_head] = _capture()
	_head = (_head + 1) % TimeManager.MAX_FRAMES
	_count = mini(_count + 1, TimeManager.MAX_FRAMES)


func rewind_step() -> void:
	if time_immune or _count == 0:
		return
	_head = (_head - 1 + TimeManager.MAX_FRAMES) % TimeManager.MAX_FRAMES
	_count -= 1
	_apply(_buffer[_head])


func _capture() -> Dictionary:
	var s := {}
	if record_transform:
		s.xf = target.global_transform
	if target is CharacterBody3D:
		s.vel = target.velocity
	elif target is RigidBody3D:
		s.vel = target.linear_velocity
		s.ang = target.angular_velocity
	if animation_player and animation_player.current_animation != "":
		s.anim = animation_player.current_animation
		s.anim_pos = animation_player.current_animation_position
	if target.has_method("_rewind_capture"):
		s.custom = target._rewind_capture()
	return s


func _apply(s: Dictionary) -> void:
	if s.has("xf"):
		target.global_transform = s.xf
	if s.has("vel"):
		if target is CharacterBody3D:
			target.velocity = s.vel
		elif target is RigidBody3D:
			target.linear_velocity = s.vel
			target.angular_velocity = s.ang
	if s.has("anim") and animation_player:
		# Seeking a paused animation frame by frame = playing it backwards.
		if animation_player.current_animation != s.anim:
			animation_player.play(s.anim)
			animation_player.pause()
		animation_player.seek(s.anim_pos, true)
	if s.has("custom"):
		target._rewind_apply(s.custom)


func _on_rewind_started() -> void:
	if animation_player and not time_immune and animation_player.is_playing():
		animation_player.pause()


func _on_rewind_stopped() -> void:
	if animation_player and not time_immune and animation_player.current_animation != "":
		animation_player.play()  # resumes from the rewound position


# ---------------------------------------------------------------- visuals

func _add_immune_glow() -> void:
	if _glow_material == null:
		_glow_material = ShaderMaterial.new()
		_glow_material.shader = GLOW_SHADER
	for mi in target.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _glow_material
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.3)
	light.light_energy = 0.8
	light.omni_range = 3.0
	light.shadow_enabled = false
	target.add_child.call_deferred(light)
