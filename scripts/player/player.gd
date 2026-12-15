class_name Player
extends CharacterBody3D

## Emitted when Tick is back on his feet after a hard throw (knock_back with
## `recover` on): he landed, got up and dusted himself off.
signal recovered
## The player character.
##
## Scene layout (see scenes/player/player.tscn):
##   Player (CharacterBody3D, origin at the FEET, never rotates itself)
##   ├─ CollisionShape3D          capsule, 0.7 m wide, 1.2 m tall
##   ├─ BodyPivot                 rotates to face where we walk (this is what you see)
##   │   └─ Model                 Tick.glb, turned 180° (the model faces +Z, Godot's forward is -Z)
##   ├─ CameraYaw                 at head height, rotated left/right by the mouse
##   │   └─ CameraPitch           rotated up/down by the mouse
##   │       └─ SpringArm3D       length 0 = first person, ~4.5 = third person
##   │           └─ Camera3D
##   ├─ GroundMarker (Decal)      blob shadow / landing marker
##   ├─ DeathBurst (particles)
##   ├─ Rewindable                records position, velocity, body rotation, pose
##   └─ TickAnimator              animates the robot's parts in code (tick_animator.gd)
##
## KEY DESIGN CHOICE: the camera rig is a child of the player, but only the root
## transform and BodyPivot rotation are recorded for rewind. The CameraYaw/Pitch
## rotations are never recorded, so the player keeps full control of where they
## look while their body is dragged back through time.

# --- Movement tuning (tweak these in the Inspector!) ---
@export_group("Movement")
@export var max_speed := 7.0
@export var ground_accel := 70.0        ## how fast we reach max speed on the ground (m/s²)
@export var ground_decel := 60.0        ## how fast we stop on the ground
@export var air_accel := 35.0           ## air control while steering
@export var air_decel := 6.0            ## we keep momentum in the air when not steering
@export var turn_speed := 14.0          ## how fast the body turns to face movement (3rd person)
@export var push_speed := 3.2           ## speed of boxes we push

@export_group("Jump")
@export var jump_velocity := 10.5
@export var gravity_up := 26.0          ## gravity while rising...
@export var gravity_down := 40.0        ## ...and a stronger one while falling (snappier jumps)
@export var jump_cut := 0.45            ## releasing Space early multiplies upward speed by this
@export var coyote_time := 0.12         ## can still jump this long after walking off a ledge
@export var jump_buffer_time := 0.13    ## pressing jump this early before landing still counts
@export var max_fall_speed := 45.0

@export_group("Camera")
@export var third_person_distance := 4.5
@export var eye_height := 0.95            ## camera height in first person (Tick's eyes)
@export var third_person_pivot_height := 1.3  ## the third-person camera orbits around this height
@export var view_transition_time := 0.3
@export var start_in_first_person := false

@export_group("Debug fly")
@export var fly_speed := 12.0             ## m/s in fly mode (the mouse wheel changes it)

const PITCH_MIN := deg_to_rad(-85.0)
const PITCH_MAX := deg_to_rad(80.0)

@onready var body_pivot: Node3D = $BodyPivot
@onready var cam_yaw: Node3D = $CameraYaw
@onready var cam_pitch: Node3D = $CameraYaw/CameraPitch
@onready var spring_arm: SpringArm3D = $CameraYaw/CameraPitch/SpringArm3D
@onready var camera: Camera3D = $CameraYaw/CameraPitch/SpringArm3D/Camera3D
@onready var ground_marker: Decal = $GroundMarker
@onready var death_burst: CPUParticles3D = $DeathBurst
@onready var rewindable: Rewindable = $Rewindable
@onready var animator: TickAnimator = $TickAnimator

var first_person := false
var view_blend := 0.0        ## 0 = third person, 1 = first person (animated)
var dead := false

var _coyote := 0.0
var _jump_buffer := 0.0
var _jumping := false        ## true while rising from a jump (so a jump-cut can apply)
var _shake := 0.0            ## camera shake "trauma", 0..1 (see shake_camera)
var _shake_strength := 0.0
var _shake_fade := 1.0       ## how much of the trauma fades per second
var _thrown := false         ## in the air from a knock_back that ends in the recover move
var _recover_left := 0.0     ## seconds left of the recover move (no control meanwhile)
var _knocked := 0.0          ## seconds left of being thrown (see knock_back): no steering
var _fall_speed := 0.0       ## remembered for the landing sound
var _view_tween: Tween
var _visual_meshes: Array[GeometryInstance3D] = []

## SNEAKING: hold the sneak key and Tick walks slowly, crouched. Patrols then
## only notice him up close (PatrolEnemy.can_see). It's quiet feet that do it, so
## jumping gives him away.
var sneaking := false
var _sneak_blend := 0.0      ## 0..1, follows `sneaking` smoothly: the camera goes down with him
const SNEAK_SPEED := 3.5     ## m/s: half his running speed

## DEBUG FLY MODE (F4, only in debug builds, e.g. when run from the editor).
## You fly where the camera looks, through walls, and nothing can kill you.
##
## How "noclip" works here: a CharacterBody3D only bumps into what its
## collision_MASK lists, while Areas (checkpoints, the goal, hints, plates)
## notice it through its collision_LAYER. So we empty the mask and keep the
## layer: you pass through every wall, yet the goal still finishes the level
## and checkpoints still save. die() refuses while flying (spikes, enemies,
## bosses, falling below kill_y), and knock_back() is ignored.
var flying := false
## True while a cutscene holds the controls (a LevelCutscene): Tick ignores the keys
## and the mouse, but still stands, falls and animates normally.
var locked := false
## While `locked`, a cutscene can still walk Tick: a world direction whose
## length is the fraction of his top speed (0 = stand still). It goes through
## the normal movement below, so he accelerates, turns and animates as usual.
var auto_walk := Vector3.ZERO
var _walk_mask := 0          ## collision_mask to restore when we land again


func _ready() -> void:
	add_to_group("player")
	add_to_group("presses_plates")
	spring_arm.add_excluded_object(get_rid())
	ground_marker.texture_albedo = _make_marker_texture()
	for n in body_pivot.find_children("*", "GeometryInstance3D", true, false):
		_visual_meshes.append(n)
	# Starting view: the one you had before a respawn, else the Settings choice.
	if GameState.remembered_view >= 0:
		first_person = GameState.remembered_view == 1
	else:
		first_person = start_in_first_person or Settings.start_first_person
	view_blend = 1.0 if first_person else 0.0
	cam_pitch.rotation.x = deg_to_rad(-18.0)
	_apply_view_blend()
	Settings.changed.connect(_on_settings_changed)
	_on_settings_changed()
	_walk_mask = collision_mask
	# Fly mode survives respawns and restarts (they rebuild the player).
	if GameState.debug_fly and OS.is_debug_build():
		set_flying(true, false)


## Instantly place the player (used for checkpoints). Yaw is taken from `xf`.
func teleport(xf: Transform3D) -> void:
	global_position = xf.origin
	velocity = Vector3.ZERO
	var yaw := xf.basis.get_euler().y
	cam_yaw.rotation.y = yaw
	body_pivot.rotation.y = yaw


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := deg_to_rad(Settings.mouse_sensitivity)
		var y_sign := -1.0 if Settings.invert_y else 1.0
		cam_yaw.rotation.y -= event.relative.x * s
		cam_pitch.rotation.x = clampf(cam_pitch.rotation.x - event.relative.y * s * y_sign,
				PITCH_MIN, PITCH_MAX)
	elif event.is_action_pressed("toggle_view"):
		toggle_view()
	elif event is InputEventKey and event.pressed and not event.echo 			and event.physical_keycode == KEY_F4 and OS.is_debug_build():
		set_flying(not flying)
	elif flying and event is InputEventMouseButton and event.pressed:
		# Mouse wheel: faster / slower, from a slow 2 m/s up to 80 m/s.
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			fly_speed = minf(fly_speed * 1.25, 80.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			fly_speed = maxf(fly_speed / 1.25, 2.0)


## Turn debug fly mode on or off (see `flying`). `announce` shows a hint.
func set_flying(on: bool, announce := true) -> void:
	flying = on
	GameState.debug_fly = on
	if on:
		# This run no longer counts: complete_level() won't save its time.
		GameState.flew_this_run = true
	collision_mask = 0 if on else _walk_mask
	velocity = Vector3.ZERO
	_thrown = false
	_knocked = 0.0
	_recover_left = 0.0
	if announce:
		Sfx.play("toggle_view", -4.0)
		GameState.hint_requested.emit(
				"Fly mode: WASD to fly where you look, Space up, Ctrl down, mouse wheel for speed. F4 to land."
				if on else "Fly mode off")


func toggle_view() -> void:
	first_person = not first_person
	GameState.remembered_view = 1 if first_person else 0
	Sfx.play("toggle_view", -4.0)
	# A Tween animates a property over time. We animate one number (view_blend)
	# and derive everything else from it in _apply_view_blend().
	if _view_tween:
		_view_tween.kill()
	_view_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_view_tween.tween_property(self, "view_blend", 1.0 if first_person else 0.0,
			view_transition_time)


# ---------------------------------------------------------------- physics

func _physics_process(delta: float) -> void:
	_apply_view_blend()

	# While rewinding (or dead) the Rewindable drives our transform: do nothing.
	if dead or rewindable.is_halted():
		_update_ground_marker()
		return

	if flying:
		sneaking = false
		_fly(delta)
		return

	var on_floor := is_on_floor()
	# In the air he keeps sneaking if he was (stepping down a ledge isn't loud),
	# but can't start, and a jump ends it (see below).
	sneaking = Input.is_action_pressed("sneak") and not locked and (on_floor or sneaking)
	_sneak_blend = move_toward(_sneak_blend, 1.0 if sneaking else 0.0, delta * 6.0)

	# --- Input direction relative to the camera ---
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if locked:
		input = Vector2.ZERO
	# Getting back up after a throw: the controls wait for the animation.
	if _thrown and is_on_floor() and velocity.y <= 0.0:
		_thrown = false
		_recover_left = animator.RECOVER_TIME
		animator.play_recover()
		Sfx.play("land", 2.0)
	if _recover_left > 0.0:
		input = Vector2.ZERO
		_recover_left -= delta
		if _recover_left <= 0.0:
			recovered.emit()
	var dir := Basis(Vector3.UP, cam_yaw.rotation.y) * Vector3(input.x, 0.0, input.y)
	if locked:
		dir = auto_walk

	# --- Horizontal velocity: accelerate towards the target speed ---
	var hv := Vector2(velocity.x, velocity.z)
	var target := Vector2(dir.x, dir.z) * (SNEAK_SPEED if sneaking else max_speed)
	var steering := dir.length() > 0.05
	var accel: float
	if on_floor:
		accel = ground_accel if steering else ground_decel
	else:
		accel = air_accel if steering else air_decel
	# Thrown (knock_back): you fly where you were thrown until you land or the
	# time runs out, so you can't steer straight back.
	_knocked = 0.0 if on_floor and velocity.y <= 0.0 else _knocked - delta
	if _knocked > 0.0:
		accel = 0.0
	hv = hv.move_toward(target, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.y

	# --- Jumping: coyote time + jump buffer + variable height ---
	_coyote = coyote_time if on_floor else _coyote - delta
	var jump_pressed := Input.is_action_just_pressed("jump") and not locked
	_jump_buffer = jump_buffer_time if jump_pressed else _jump_buffer - delta

	if _jump_buffer > 0.0 and _coyote > 0.0 and _knocked <= 0.0 and _recover_left <= 0.0:
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
		_jumping = true
		sneaking = false
		Sfx.play("jump", -6.0)

	if _jumping and velocity.y > 0.0 and (locked or not Input.is_action_pressed("jump")):
		velocity.y *= jump_cut  # released early: short hop
		_jumping = false
	if velocity.y <= 0.0:
		_jumping = false

	# --- Gravity (stronger when falling) ---
	if not on_floor:
		var g := gravity_up if velocity.y > 0.0 else gravity_down
		velocity.y = maxf(velocity.y - g * delta, -max_fall_speed)
		_fall_speed = -velocity.y

	move_and_slide()

	if is_on_floor() and not on_floor and _fall_speed > 6.0:
		Sfx.play("land", lerpf(-14.0, -4.0, clampf(_fall_speed / 30.0, 0.0, 1.0)))
	if is_on_floor():
		_fall_speed = 0.0

	_push_boxes()
	_face_direction(dir, delta)
	_update_ground_marker()

	if global_position.y < GameState.kill_y:
		die()


## One physics step of fly mode: no gravity, no floor, no jumping. "Forward"
## is where the camera points, up or down included, so you can dive and climb
## just by looking.
func _fly(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# CameraPitch's basis holds both turns (left/right from CameraYaw, up/down
	# from itself), so it turns a "forward" key into the direction you're looking.
	var dir := cam_pitch.global_basis * Vector3(input.x, 0.0, input.y)
	if Input.is_action_pressed("jump"):
		dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL):
		dir += Vector3.DOWN
	# Speed up and slow down quickly but not instantly, so it doesn't feel jerky.
	var target := dir.limit_length(1.0) * fly_speed
	velocity = velocity.move_toward(target, fly_speed * 6.0 * delta)
	move_and_slide()   # the mask is empty, so this never hits anything
	_face_direction(Vector3(dir.x, 0.0, dir.z), delta)
	_update_ground_marker()


func _push_boxes() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var box := c.get_collider() as PushableBox
		if box == null:
			continue
		var n := c.get_normal()
		if absf(n.y) > 0.5:
			continue  # standing on it / hitting it from below
		# Push along the box's dominant axis only: makes puzzles predictable.
		var d := -Vector3(n.x, 0.0, n.z)
		d = Vector3(signf(d.x), 0, 0) if absf(d.x) > absf(d.z) else Vector3(0, 0, signf(d.z))
		box.push(d * push_speed)


func _face_direction(dir: Vector3, delta: float) -> void:
	if view_blend > 0.5:
		# First person: the body simply looks where the camera looks.
		body_pivot.rotation.y = cam_yaw.rotation.y
	elif dir.length() > 0.1:
		# Third person: turn smoothly towards the movement direction.
		# Godot's "forward" is -Z, hence atan2(-x, -z).
		var target_yaw := atan2(-dir.x, -dir.z)
		body_pivot.rotation.y = lerp_angle(body_pivot.rotation.y, target_yaw, turn_speed * delta)


# ---------------------------------------------------------------- camera / visuals

func _apply_view_blend() -> void:
	spring_arm.spring_length = lerpf(third_person_distance, 0.0, view_blend)
	cam_yaw.position.y = lerpf(third_person_pivot_height, eye_height, view_blend) - 0.25 * _sneak_blend
	# Hide the body in first person but keep its shadow (helps judging jumps).
	# When dead, show the parts flying apart even in first person.
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
			if view_blend > 0.75 and not dead else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for m in _visual_meshes:
		m.cast_shadow = shadow_mode


func _process(delta: float) -> void:
	_pad_look(delta)
	# A small FOV kick while rewinding sells the effect.
	var kick := 8.0 if TimeManager.is_rewinding else 0.0
	camera.fov = lerpf(camera.fov, Settings.fov + kick, 0.15)
	_update_shake(delta)


## The right stick of a game controller turns the camera, like the mouse:
## a speed (all the way = PAD_LOOK_SPEED radians a second), not a distance,
## so it's turned every frame by delta. The sensitivity slider scales it too.
func _pad_look(delta: float) -> void:
	if locked:
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look == Vector2.ZERO:
		return
	var speed := Settings.PAD_LOOK_SPEED * Settings.mouse_sensitivity / 0.3 * delta
	var y_sign := -1.0 if Settings.invert_y else 1.0
	cam_yaw.rotation.y -= look.x * speed
	cam_pitch.rotation.x = clampf(cam_pitch.rotation.x - look.y * speed * 0.7 * y_sign, PITCH_MIN, PITCH_MAX)


## Shake the camera (a boss hit, something heavy breaking). `strength` is how
## far the view jumps at most, in metres; it fades out over about `time` seconds.
## Calling it again while shaking keeps the stronger of the two.
func shake_camera(strength: float, time := 0.6) -> void:
	_shake_strength = maxf(strength, _shake_strength * _shake * _shake)
	_shake = 1.0
	_shake_fade = 1.0 / time


## The shake moves the camera's h_offset / v_offset: they slide the picture
## sideways and up/down without moving the camera node, so the spring arm, the
## first-person view and the rewind are not disturbed. Squaring the fading
## "trauma" makes the shake die out smoothly instead of stopping dead.
func _update_shake(delta: float) -> void:
	if _shake <= 0.0:
		return
	_shake = maxf(_shake - delta * _shake_fade, 0.0)
	var amount := _shake_strength * _shake * _shake
	camera.h_offset = randf_range(-1.0, 1.0) * amount
	camera.v_offset = randf_range(-1.0, 1.0) * amount
	if _shake == 0.0:
		_shake_strength = 0.0


func _update_ground_marker() -> void:
	# Raycast straight down and put the decal where we would land.
	var from := global_position + Vector3.UP * 0.2
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	# No marker while Tick lies in pieces (dead, or in TickStory's opening).
	if hit.is_empty() or dead or animator.is_exploded():
		ground_marker.visible = false
		return
	ground_marker.visible = true
	ground_marker.global_position = hit.position + Vector3.UP * 0.3
	var height: float = from.y - hit.position.y
	# Fades a little with height, but never disappears (you still need it when high up).
	ground_marker.modulate.a = clampf(1.0 - height / 20.0, 0.55, 1.0)


func _make_marker_texture() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 0.72, 0.82, 1.0])
	g.colors = PackedColorArray([
		Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.45),
		Color(0.4, 0.85, 1.0, 0.95), Color(0.4, 0.85, 1.0, 0.0), Color(0, 0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _on_settings_changed() -> void:
	camera.fov = Settings.fov


# ---------------------------------------------------------------- death

## Thrown upwards by a bounce pad: like a jump, but stronger and not cut
## short when you let go of Space.
func launch(up_speed: float) -> void:
	velocity.y = up_speed
	_jumping = false
	sneaking = false
	_coyote = 0.0
	_jump_buffer = 0.0


## Thrown by something (a boss): `vel` replaces our velocity, and for `time`
## seconds (or until we land) the controls can't steer against it, and Space
## doesn't jump. With `recover`, the landing plays the recover move (Tick
## catches himself, gets up, dusts off) and `recovered` is emitted at its end.
func knock_back(vel: Vector3, time := 0.8, recover := false) -> void:
	if flying:
		return
	velocity = vel
	_knocked = time
	_thrown = recover
	_jumping = false
	_coyote = 0.0
	_jump_buffer = 0.0


func die() -> void:
	if dead or flying or TimeManager.is_rewinding or not TimeManager.enabled:
		return
	dead = true
	sneaking = false
	velocity = Vector3.ZERO
	animator.explode()
	death_burst.restart()
	Sfx.play("death", -2.0, 0.0)
	TimeManager.notify_player_died()


func _revive() -> void:
	dead = false
	TimeManager.notify_player_revived()


# ---------------------------------------------------------------- rewind hooks

func _rewind_capture() -> Dictionary:
	return {"body_yaw": body_pivot.rotation.y, "jumping": _jumping, "pose": animator.capture_state(),
			"thrown": _thrown, "recover": _recover_left, "knocked": _knocked}


func _rewind_apply(s: Dictionary) -> void:
	body_pivot.rotation.y = s.body_yaw
	_jumping = s.jumping
	_thrown = s.get("thrown", false)
	_recover_left = s.get("recover", 0.0)
	_knocked = s.get("knocked", 0.0)
	animator.apply_state(s.pose)   # also flies the parts back together after a death
	# Snapshots are only ever recorded while alive, so applying one means we're alive.
	if dead:
		_revive()
