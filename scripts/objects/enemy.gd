class_name PatrolEnemy
extends Node3D
## A simple enemy that walks back and forth between its start and
## start + patrol_offset. Touching it kills the player.
##
## It also demonstrates rewinding an AnimationPlayer: the "bob" animation is
## built in code below and handed to the Rewindable, which plays it backwards.

@export var patrol_offset := Vector3(6, 0, 0)
@export var speed := 3.0
@export_range(0.0, 1.0) var start_progress := 0.0

@onready var rewindable: Rewindable = $Rewindable
@onready var hitbox: Area3D = $Hitbox
@onready var visual: Node3D = $Visual
@onready var anim: AnimationPlayer = $AnimationPlayer

var progress := 0.0      ## 0..2: 0->1 going out, 1->2 coming back
var _origin := Vector3.ZERO


func _ready() -> void:
	_origin = position
	progress = start_progress * 2.0
	_build_animation()
	rewindable.animation_player = anim
	anim.play("bob")
	_update_position(0.0)


func _physics_process(delta: float) -> void:
	if rewindable.is_halted():
		return
	var length := patrol_offset.length()
	if length > 0.01:
		progress = fposmod(progress + speed * delta / length, 2.0)
	_update_position(delta)

	for b in hitbox.get_overlapping_bodies():
		if b is Player:
			b.die()


func _update_position(_delta: float) -> void:
	var k := progress if progress <= 1.0 else 2.0 - progress
	var prev := position
	position = _origin + patrol_offset * k
	var moving := position - prev
	if moving.length() > 0.0001:
		rotation.y = atan2(-moving.x, -moving.z)


func _rewind_capture() -> Dictionary:
	return {"p": progress}


func _rewind_apply(s: Dictionary) -> void:
	progress = s.p


func _build_animation() -> void:
	# Equivalent to making an animation in the editor's Animation panel:
	# a looping 0.5 s "bob" that squashes and bounces the body.
	var a := Animation.new()
	a.length = 0.5
	a.loop_mode = Animation.LOOP_LINEAR
	var pos_track := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(pos_track, "Visual:position")
	a.track_insert_key(pos_track, 0.0, Vector3(0, 0.0, 0))
	a.track_insert_key(pos_track, 0.25, Vector3(0, 0.25, 0))
	a.track_insert_key(pos_track, 0.5, Vector3(0, 0.0, 0))
	var scale_track := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(scale_track, "Visual:scale")
	a.track_insert_key(scale_track, 0.0, Vector3(1.15, 0.85, 1.15))
	a.track_insert_key(scale_track, 0.25, Vector3(0.95, 1.08, 0.95))
	a.track_insert_key(scale_track, 0.5, Vector3(1.15, 0.85, 1.15))
	var lib := AnimationLibrary.new()
	lib.add_animation("bob", a)
	anim.add_animation_library("", lib)
