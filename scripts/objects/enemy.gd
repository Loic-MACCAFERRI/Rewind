class_name PatrolEnemy
extends Node3D
## A patrol: walks back and forth between its start and start + patrol_offset,
## and touching it kills the player. If it SEES Tick it chases him.
##
## What it does, as a little "state machine" (one state at a time, `_state`):
##   PATROL  walking its route, looking ahead (can_see).
##   ALERT   it just saw Tick: a "!" pops up over its head, for ALERT_TIME,
##           so you get a moment to react.
##   CHASE   it runs at Tick (chase_speed, slower than he runs, so you can get
##           away). It never steps off a ledge or into a wall (_can_step).
##           If it hasn't seen him for LOSE_TIME, or it's LEASH metres from
##           its route, it gives up.
##   RETURN  a "?" over its head, then it walks back to where it left its
##           route and carries on patrolling from there.
##
## How it sees (can_see): Tick must be within sight_range, roughly at its
## height, in front of it (inside a cone SIGHT_ANGLE wide on each side), and
## nothing solid in between (a ray from its eyes to his chest). Closer than
## NOTICE_RANGE it notices him whichever way it faces.
##
## SNEAKING (Player.sneaking) shrinks both distances a lot: SNEAK_SIGHT in front
## and SNEAK_NOTICE from the side or behind, so Tick can slip past its back.
## Only while it hasn't seen him: once it's after him, crouching doesn't help,
## he has to get out of sight.
##
## Rewind: the Rewindable records its position (the transform) and, through
## _rewind_capture, its state and timers, so a chase plays backwards too.
##
## It also demonstrates rewinding an AnimationPlayer: the "bob" animation is
## built in code below and handed to the Rewindable, which plays it backwards.

enum State { PATROL, ALERT, CHASE, RETURN }

@export var patrol_offset := Vector3(6, 0, 0)
@export var speed := 3.0
@export_range(0.0, 1.0) var start_progress := 0.0
@export var chases := true             ## false: an old-style patrol that only walks its route
@export var sight_range := 8.0         ## metres
@export var chase_speed := 4.6         ## m/s (Tick runs at 7)

const SIGHT_ANGLE := 65.0     ## degrees each side of straight ahead
const NOTICE_RANGE := 2.2     ## this close, it notices you even from behind
const SNEAK_SIGHT := 2.4      ## the same two distances while he sneaks
const SNEAK_NOTICE := 1.2     ## (touching it is 1.05)
const EYE_HEIGHT := 0.75
const ALERT_TIME := 0.45      ## the "!" pause before it runs
const LOSE_TIME := 2.0        ## out of sight this long: it gives up
const LEASH := 12.0           ## never further than this from where it left its route
const PUZZLED_TIME := 0.7     ## the "?" pause before it walks back

@onready var rewindable: Rewindable = $Rewindable
@onready var hitbox: Area3D = $Hitbox
@onready var visual: Node3D = $Visual
@onready var anim: AnimationPlayer = $AnimationPlayer

var progress := 0.0      ## 0..2: 0->1 going out, 1->2 coming back
var _origin := Vector3.ZERO
var _state := State.PATROL
var _timer := 0.0        ## ALERT / RETURN pause, or time since it last saw Tick (CHASE)
var _left_at := Vector3.ZERO   ## where it left its route (it comes back here)
var _mark: Label3D       ## "!" or "?" over its head


func _ready() -> void:
	_origin = position
	progress = start_progress * 2.0
	_build_animation()
	rewindable.animation_player = anim
	anim.play("bob")
	_update_position(0.0)
	_mark = Label3D.new()
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.font_size = 96
	_mark.pixel_size = 0.008                 # about 0.75 m tall: readable from the camera
	_mark.outline_size = 18
	_mark.modulate = Color(1, 0.35, 0.3)
	_mark.position = Vector3(0, 2.3, 0)
	_mark.no_depth_test = true
	_mark.visible = false
	add_child(_mark)


func _physics_process(delta: float) -> void:
	if rewindable.is_halted():
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player and (player.dead or not TimeManager.enabled):
		player = null                     # nobody to chase (dead, or a cutscene)
	match _state:
		State.PATROL:
			_patrol(delta)
			if chases and player and can_see(player):
				_spot()
		State.ALERT:
			_timer -= delta
			if player:
				_face(player.global_position, delta)
			if _timer <= 0.0:
				_state = State.CHASE
				_timer = 0.0
		State.CHASE:
			_chase(player, delta)
		State.RETURN:
			_return(delta)
	_show_mark()

	for b in hitbox.get_overlapping_bodies():
		if b is Player:
			b.die()


# ---------------------------------------------------------------- the states

func _patrol(delta: float) -> void:
	var length := patrol_offset.length()
	if length > 0.01:
		progress = fposmod(progress + speed * delta / length, 2.0)
	_update_position(delta)


## It has seen Tick: remember where it left its route, and get ready to run.
func _spot() -> void:
	_state = State.ALERT
	_timer = ALERT_TIME
	_left_at = global_position
	Sfx.play_at("spotted", global_position, -6.0)
	# The "!" pops up. (Not a hop of the body: the bob animation owns that.)
	_mark.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_mark, "scale", Vector3.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _chase(player: Player, delta: float) -> void:
	if player and can_see(player):
		_timer = 0.0
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() > 0.05:
			var step := to.normalized() * minf(chase_speed * delta, to.length())
			if _can_step(step):
				global_position += step
		_face(player.global_position, delta)
	else:
		_timer += delta
	var far := Vector2(global_position.x - _left_at.x, global_position.z - _left_at.z).length()
	if _timer >= LOSE_TIME or far > LEASH or player == null:
		_state = State.RETURN
		_timer = PUZZLED_TIME


func _return(delta: float) -> void:
	if _timer > 0.0:
		_timer -= delta                   # stands there puzzled for a moment
		return
	var to := _left_at - global_position
	to.y = 0.0
	if to.length() < 0.05:
		global_position = _left_at
		_state = State.PATROL
		return
	global_position += to.normalized() * minf(speed * delta, to.length())
	_face(_left_at, delta)


# ---------------------------------------------------------------- seeing and moving

## Can it see Tick right now? (See the note at the top.)
func can_see(player: Player) -> bool:
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	var target := player.global_position + Vector3(0, 0.9, 0)
	var to := target - eye
	if absf(player.global_position.y - global_position.y) > 2.0:
		return false
	var flat := Vector2(to.x, to.z)
	var unseen := player.sneaking and _state != State.ALERT and _state != State.CHASE
	if flat.length() > (minf(SNEAK_SIGHT, sight_range) if unseen else sight_range):
		return false
	if flat.length() > (SNEAK_NOTICE if unseen else NOTICE_RANGE):
		var ahead := -global_basis.z          # it faces -Z (see _update_position)
		if absf(Vector2(ahead.x, ahead.z).angle_to(flat)) > deg_to_rad(SIGHT_ANGLE):
			return false                      # behind it, or too far to the side
	# Anything solid in between? (Layer 1, the world; Tick himself is left out.)
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Is it safe to move by `step`? Not into a wall, and not off a ledge: there
## must be floor under the new spot, at most a small step down.
func _can_step(step: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.6, 0)
	var ahead := step.normalized() * 0.65            # its body's edge, a bit ahead
	var wall := PhysicsRayQueryParameters3D.create(from, from + step + ahead, 1)
	if not space.intersect_ray(wall).is_empty():
		return false
	var spot := global_position + step + ahead
	var down := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 0.6, 0), spot + Vector3(0, -0.6, 0), 1)
	return not space.intersect_ray(down).is_empty()


## Turn smoothly to face a point.
func _face(at: Vector3, delta: float) -> void:
	var to := at - global_position
	if Vector2(to.x, to.z).length() < 0.01:
		return
	var want := atan2(-to.x, -to.z)
	rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-12.0 * delta))


func _update_position(_delta: float) -> void:
	var k := progress if progress <= 1.0 else 2.0 - progress
	var prev := position
	position = _origin + patrol_offset * k
	var moving := position - prev
	if moving.length() > 0.0001:
		rotation.y = atan2(-moving.x, -moving.z)


## "!" while it's alert or chasing, "?" while it's puzzled.
func _show_mark() -> void:
	match _state:
		State.ALERT, State.CHASE:
			_mark.text = "!"
			_mark.modulate = Color(1, 0.35, 0.3)
			_mark.visible = true
		State.RETURN:
			_mark.text = "?"
			_mark.modulate = Color(1, 0.85, 0.45)
			_mark.visible = _timer > 0.0
		_:
			_mark.visible = false


func _rewind_capture() -> Dictionary:
	return {"p": progress, "state": _state, "t": _timer, "left": _left_at}


func _rewind_apply(s: Dictionary) -> void:
	progress = s.p
	_state = s.get("state", State.PATROL)
	_timer = s.get("t", 0.0)
	_left_at = s.get("left", _left_at)
	_show_mark()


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
