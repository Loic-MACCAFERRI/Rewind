class_name TickAnimator
extends Node
## Procedural animation for Tick, the player robot.
##
## Tick has NO skeleton: it is a handful of separate parts (Body, Head, ArmL...)
## whose pivots already sit at the joints. So "animating" just means rotating
## those nodes from code, every physics frame, based on what the player is doing.
##
## How it works, in three layers:
##   1. POSE (_physics_process). From the player's state (on floor? speed? going
##      up or down?) we build a TARGET rotation for each part, then move the real
##      rotation a little towards it (lerp). Lerping is what blends smoothly from
##      idle to run to jump: there are no hard switches anywhere.
##   2. REWIND. The pose is saved in the player's rewind snapshots (see
##      capture_state / apply_state, called from player.gd). While rewinding we
##      don't animate at all, we just replay the saved poses, newest first, so
##      every movement plays backwards exactly.
##   3. COSMETICS (_process). The wind-up key, the clock hands and the glow
##      are NOT recorded. They react live, so they can do something special
##      during a rewind (the key and the hands spin backwards).
##
## Recover: a short scripted move (play_recover) for when Tick is thrown down:
## he lands on his hands, shakes his head, gets up winding his key, dusts
## himself off and stands ready. It's a list of key poses (RECOVER_KEYS) that
## the pose blends between, with a few wiggles added on top.
##
## Death: the parts are set "top_level" (they stop following their parents) and
## we throw them around with a tiny hand-made physics simulation. When a rewind
## revives the player, each part flies back from wherever it landed.
##
## Every number worth tweaking is an @export: select the TickAnimator node in
## the player scene and play with them in the Inspector.

# ---------------------------------------------------------------- tuning

@export_group("Blending")
@export var blend_speed := 12.0               ## how fast parts move towards their target pose (higher = snappier)

@export_group("Idle")
@export var idle_bob_height := 0.012          ## metres the body rises and falls while standing
@export var idle_bob_speed := 2.2             ## radians per second (2.2 = one breath every ~3 s)
@export_range(0, 90, 1, "radians_as_degrees") var head_look_angle := deg_to_rad(28.0)  ## how far the head turns when looking around
@export var head_look_speed := 0.45           ## how fast it looks around
@export var wind_key_idle_speed := 1.2        ## wind-up key, radians per second

@export_group("Run")
@export var stride_length := 1.7              ## metres travelled per full leg cycle (bigger = slower legs)
@export_range(0, 90, 1, "radians_as_degrees") var leg_swing_angle := deg_to_rad(42.0)
@export_range(0, 90, 1, "radians_as_degrees") var arm_swing_angle := deg_to_rad(38.0)
@export var run_bob_height := 0.035
@export_range(0, 45, 1, "radians_as_degrees") var run_lean_angle := deg_to_rad(12.0)
@export var wind_key_run_speed := 16.0

@export_group("Sneak")
@export_range(0, 90, 1, "radians_as_degrees") var sneak_lean_angle := deg_to_rad(26.0)  ## bent forward
@export_range(0, 120, 1, "radians_as_degrees") var sneak_arm_lift := deg_to_rad(50.0)   ## arms held out in front
@export var sneak_height := 0.82              ## how low he makes himself (1 = standing)
@export var sneak_stride := 0.75              ## shorter, more careful steps

@export_group("Jump and fall")
@export_range(0, 180, 1, "radians_as_degrees") var jump_arm_raise := deg_to_rad(145.0)
@export_range(0, 120, 1, "radians_as_degrees") var fall_arm_out := deg_to_rad(70.0)
@export_range(0, 45, 1, "radians_as_degrees") var fall_leg_spread := deg_to_rad(12.0)
@export var stretch_per_speed := 0.014        ## vertical stretch per m/s of upward speed
@export var max_stretch := 0.16
@export var takeoff_squash := 3.5             ## squash kick on takeoff
@export var land_squash := 4.5                ## squash kick on a hard landing
@export var squash_stiffness := 320.0         ## spring: higher = faster wobble
@export var squash_damping := 22.0            ## spring: higher = less wobble

@export_group("Death")
@export var explode_speed := 3.5              ## how hard the parts fly apart
@export var explode_spin := 9.0               ## radians per second
@export var debris_gravity := 22.0
@export var debris_bounce := 0.35
@export var reassemble_time := 0.3            ## seconds for the parts to fly back together

@export_group("Rewind")
@export var wind_key_rewind_speed := 20.0
@export var hands_rewind_speed := 14.0        ## clock hands, radians per second (backwards)

@export_group("Time glow")
@export var glow_energy := 3.0
@export var rewind_glow_energy := 6.0
@export var low_color := Color("ff8a5c")
@export_range(0, 1) var low_threshold := 0.25
@export var blink_speed := 1.4                ## blinks per second when low
@export_range(0, 1) var rewind_flicker := 0.4 ## 0 = steady, 1 = strong flicker

@export_group("First-person arm")
@export var fp_arm_offset := Vector3(0.32, -0.36, -0.24)          ## shoulder position, in camera space
@export var fp_arm_rotation_deg := Vector3(96.0, 12.0, 0.0)      ## points the arm forward and inward

# ---------------------------------------------------------------- parts

## The parts we pose, and the index of each in the arrays below.
const PARTS := ["Body", "Head", "ArmL", "ArmR", "LegL", "LegR"]
enum { BODY, HEAD, ARM_L, ARM_R, LEG_L, LEG_R }

var player: Player
var _root: Node3D                 ## Tick's root node: we scale it to squash/stretch
var _nodes: Array[Node3D] = []
var _rest: Array[Transform3D] = []    ## each part's transform as imported
var _wind_key: Node3D
var _hands: Node3D
var _glow: StandardMaterial3D     ## our own copy of "TimeGlow"
var _glow_color: Color
var _fp_arm: Node3D

# Pose state (recorded for rewind).
var _rot := PackedVector3Array()  ## current rotation of each part (euler angles)
var _bob := 0.0
var _squash := 1.0
var _squash_vel := 0.0
var _phase := 0.0                 ## where we are in the run cycle (0..TAU)
var _t := 0.0                     ## animation clock (for idle motion)
var _run := 0.0                   ## smoothed 0..1 "how much are we running"
var _prev_vy := 0.0
var _was_on_floor := true
var _act_t := -1.0                ## time into the "recover" move (< 0 = not playing it)

# Live-only state (not recorded).
var _wind_rate := 0.0
var _hands_angle := 0.0
var _glow_energy_now := 0.0
var _fp_raise := 0.0

# Death.
var _exploded := false
var _debris_vel: Array[Vector3] = []
var _debris_spin: Array[Vector3] = []
var _reassemble_from: Array[Transform3D] = []
var _reassemble_t := -1.0         ## < 0 means "not reassembling"
var _reassemble_len := 0.3        ## how long this reassembly takes (reassemble_time, or a cutscene's)


func _ready() -> void:
	player = get_parent() as Player
	# Run after the player has moved this frame, but before the rewind recorder.
	process_physics_priority = 10

	var model := player.get_node("BodyPivot/Model") as Node3D
	_root = model.find_child("Tick", true, false) as Node3D
	for part_name in PARTS:
		var n := model.find_child(part_name, true, false) as Node3D
		_nodes.append(n)
		_rest.append(n.transform)
	_wind_key = model.find_child("WindKey", true, false)
	if GameState.shards.size() >= GameState.shard_total():
		TimeShard.gild(model)
	_hands = model.find_child("ClockHands", true, false)
	_rot.resize(PARTS.size())
	_debris_vel.resize(PARTS.size())
	_debris_spin.resize(PARTS.size())
	_reassemble_from.resize(PARTS.size())

	# Layer 2 = "player": the landing-marker decal skips it.
	for m in model.find_children("*", "MeshInstance3D", true, false):
		m.layers = 2
	_make_glow_unique(model)
	_build_fp_arm()
	_write_pose()


## Give this player its own copy of the TimeGlow material. Without this,
## changing its colour would also change every other Tick in the game
## (they all share the material loaded from the .glb).
func _make_glow_unique(model: Node3D) -> void:
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			if mat and mat.resource_name == "TimeGlow":
				if _glow == null:
					_glow = mat.duplicate()
					_glow.emission_enabled = true
					_glow_color = _glow.emission
					_glow_energy_now = glow_energy
				m.set_surface_override_material(i, _glow)


## The first-person arm is a copy of ArmR (with its WristGauge) stuck to the
## camera, like a weapon in a shooter. The real body is hidden in first person
## (only its shadow stays), so this copy is all you see of yourself.
func _build_fp_arm() -> void:
	_fp_arm = _nodes[ARM_R].duplicate() as Node3D
	var cam := player.get_node("CameraYaw/CameraPitch/SpringArm3D/Camera3D") as Node3D
	cam.add_child(_fp_arm)
	for m: MeshInstance3D in [_fp_arm] + _fp_arm.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = 2
	_fp_arm.visible = false


# ---------------------------------------------------------------- recover move

## Key poses of the recover move: at `t` seconds, each part's rotation (the same
## euler angles as the normal pose: x = forward/back, z = sideways), how far
## the body dips (`bob`, metres) and the squash (below 1 = crouched).
## Sign reminders: body x > 0 leans forward, head x > 0 looks down,
## arm x < 0 swings forward/up, ArmL z > 0 / ArmR z < 0 lift sideways,
## leg x < 0 brings the knee up.
const RECOVER_KEYS := [
	# Landing: thrown onto hands and knees.
	{"t": 0.0, "sq": 0.68, "bob": -0.12, "body": Vector3(0.85, 0, 0), "head": Vector3(-0.35, 0, 0),
		"arm_l": Vector3(-1.25, 0, 0.25), "arm_r": Vector3(-1.25, 0, -0.25),
		"leg_l": Vector3(-0.9, 0, 0.1), "leg_r": Vector3(0.4, 0, -0.1)},
	# Still down, catching his breath (the head shake is added on top).
	{"t": 0.7, "sq": 0.72, "bob": -0.1, "body": Vector3(0.75, 0, 0), "head": Vector3(-0.2, 0, 0),
		"arm_l": Vector3(-1.15, 0, 0.2), "arm_r": Vector3(-1.15, 0, -0.2),
		"leg_l": Vector3(-0.85, 0, 0.1), "leg_r": Vector3(0.35, 0, -0.1)},
	# Pushing himself up.
	{"t": 1.05, "sq": 0.85, "bob": -0.05, "body": Vector3(0.45, 0, 0), "head": Vector3(-0.1, 0, 0),
		"arm_l": Vector3(-0.6, 0, 0.3), "arm_r": Vector3(-0.6, 0, -0.3),
		"leg_l": Vector3(-0.35, 0, 0.05), "leg_r": Vector3(0.1, 0, -0.05)},
	# Standing, looking down at himself, ready to dust off.
	{"t": 1.4, "sq": 1.0, "bob": 0.0, "body": Vector3(0.12, 0, 0), "head": Vector3(0.4, 0, 0),
		"arm_l": Vector3(-0.35, 0, 0.15), "arm_r": Vector3(-0.9, 0, 0.25),
		"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO},
	# Dusting the chest with the right hand...
	{"t": 1.9, "sq": 1.0, "bob": 0.0, "body": Vector3(0.12, 0, 0), "head": Vector3(0.4, 0.2, 0),
		"arm_l": Vector3(-0.35, 0, 0.15), "arm_r": Vector3(-0.9, 0, 0.25),
		"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO},
	# ...then the legs with the left.
	{"t": 2.15, "sq": 1.0, "bob": 0.0, "body": Vector3(0.3, 0, 0), "head": Vector3(0.45, -0.2, 0),
		"arm_l": Vector3(-0.25, 0, -0.1), "arm_r": Vector3(0.1, 0, -0.15),
		"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO},
	{"t": 2.6, "sq": 1.0, "bob": 0.0, "body": Vector3(0.3, 0, 0), "head": Vector3(0.45, -0.2, 0),
		"arm_l": Vector3(-0.25, 0, -0.1), "arm_r": Vector3(0.1, 0, -0.15),
		"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO},
	# Straightens up, chin up: ready.
	{"t": 2.95, "sq": 1.04, "bob": 0.0, "body": Vector3(-0.08, 0, 0), "head": Vector3(-0.15, 0, 0),
		"arm_l": Vector3(0.0, 0, 0.12), "arm_r": Vector3(0.0, 0, -0.12),
		"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO},
	{"t": 3.2, "sq": 1.0, "bob": 0.0, "body": Vector3.ZERO, "head": Vector3.ZERO,
		"arm_l": Vector3(0.0, 0, 0.08), "arm_r": Vector3(0.0, 0, -0.08),
		"leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO},
]
const RECOVER_TIME := 3.2     ## = the last key's time


## Start the recover move (the player calls this when a throw lands).
func play_recover() -> void:
	_act_t = 0.0
	_squash_vel -= land_squash      # a hard landing


func is_recovering() -> bool:
	return _act_t >= 0.0


## The target pose at `time` seconds into the recover move: find the two keys
## around it and blend between them (smoothstep eases in and out of each key).
## Writes into `tg` and returns [bob, squash].
func _recover_pose(time: float, tg: PackedVector3Array) -> Array:
	var a: Dictionary = RECOVER_KEYS[0]
	var b: Dictionary = RECOVER_KEYS[0]
	for i in RECOVER_KEYS.size() - 1:
		if time >= RECOVER_KEYS[i].t:
			a = RECOVER_KEYS[i]
			b = RECOVER_KEYS[i + 1]
	var w := smoothstep(0.0, 1.0, clampf((time - a.t) / maxf(b.t - a.t, 0.001), 0.0, 1.0))
	var keys := ["body", "head", "arm_l", "arm_r", "leg_l", "leg_r"]
	var parts := [BODY, HEAD, ARM_L, ARM_R, LEG_L, LEG_R]
	for j in keys.size():
		tg[parts[j]] = (a[keys[j]] as Vector3).lerp(b[keys[j]], w)
	# Wiggles on top of the keys:
	if time > 0.25 and time < 1.0:     # dazed: shakes his head
		tg[HEAD].y += sin((time - 0.25) * 22.0) * 0.35 * (1.0 - (time - 0.25) / 0.75)
	if time > 1.45 and time < 2.0:     # right hand brushes across the chest
		tg[ARM_R].z += sin((time - 1.45) * 26.0) * 0.32
		tg[ARM_R].x += sin((time - 1.45) * 26.0) * 0.12
	if time > 2.15 and time < 2.65:    # left hand pats the legs
		tg[ARM_L].x += sin((time - 2.15) * 30.0) * 0.18
		tg[BODY].x += sin((time - 2.15) * 30.0) * 0.03
	return [lerpf(a.bob, b.bob, w), lerpf(a.sq, b.sq, w)]


# ---------------------------------------------------------------- pose (physics rate)

func _physics_process(delta: float) -> void:
	# Dead or rewinding: the pose comes from the snapshots, not from us.
	if _exploded or player.dead or player.rewindable.is_halted():
		return
	_t += delta
	var on_floor := player.is_on_floor()
	var vy := player.velocity.y
	var hspeed := Vector2(player.velocity.x, player.velocity.z).length()

	# --- Events: a sudden jump in upward speed = takeoff; touching down = landing.
	if vy - _prev_vy > 4.0:
		_squash_vel -= takeoff_squash
	if on_floor and not _was_on_floor and _prev_vy < -3.0:
		_squash_vel -= land_squash * clampf(-_prev_vy / 25.0, 0.3, 1.0)
	_prev_vy = vy
	_was_on_floor = on_floor

	# --- How much are we running (0 = standing still, 1 = full speed)?
	var k := 1.0 - exp(-blend_speed * delta)   # frame-rate independent lerp factor
	var run := clampf(hspeed / player.max_speed, 0.0, 1.0) if on_floor else 0.0
	_run = lerpf(_run, run, k)
	if on_floor:
		# Advance the leg cycle by distance travelled, so feet match the speed.
		var stride := stride_length * (sneak_stride if player.sneaking else 1.0)
		_phase = fmod(_phase + hspeed * delta * TAU / stride, TAU)

	# --- Target pose for this frame.
	var tg := PackedVector3Array()
	tg.resize(PARTS.size())   # all zero = standing straight
	var bob := 0.0
	if on_floor:
		var idle := 1.0 - _run
		var s := sin(_phase)
		var breath := sin(_t * idle_bob_speed)
		var lean := run_lean_angle * _run
		bob = idle * breath * idle_bob_height + _run * (0.5 - 0.5 * cos(2.0 * _phase)) * run_bob_height
		tg[BODY] = Vector3(lean, 0.0, 0.0)
		# Head: counters the lean, and looks around slowly when idle (two
		# sine waves at odd speeds never repeat in an obvious way).
		var look := sin(_t * head_look_speed) + 0.35 * sin(_t * head_look_speed * 2.3)
		tg[HEAD] = Vector3(-lean * 0.6 + idle * 0.06 * sin(_t * head_look_speed * 1.7),
				idle * look * head_look_angle * 0.75, 0.0)
		# Legs swing opposite each other; each arm swings opposite its own leg.
		tg[LEG_L] = Vector3(s * leg_swing_angle * _run, 0.0, 0.0)
		tg[LEG_R] = Vector3(-s * leg_swing_angle * _run, 0.0, 0.0)
		tg[ARM_L] = Vector3(-s * arm_swing_angle * _run, 0.0, 0.08 + idle * breath * 0.03)
		tg[ARM_R] = Vector3(s * arm_swing_angle * _run, 0.0, -0.08 - idle * breath * 0.03)
		if player.sneaking:
			# Tiptoeing: bent forward with his head up, hands out in front. He's
			# also made lower, with the squash spring (target_s, below).
			tg[BODY].x += sneak_lean_angle
			tg[HEAD].x -= sneak_lean_angle * 0.8
			tg[ARM_L].x = tg[ARM_L].x * 0.4 - sneak_arm_lift
			tg[ARM_R].x = tg[ARM_R].x * 0.4 - sneak_arm_lift
	elif vy > 0.0:
		# Going up: arms raised, one knee up.
		tg[BODY] = Vector3(0.08, 0.0, 0.0)
		tg[ARM_L] = Vector3(-jump_arm_raise, 0.0, 0.35)
		tg[ARM_R] = Vector3(-jump_arm_raise, 0.0, -0.35)
		tg[LEG_L] = Vector3(-0.6, 0.0, 0.05)
		tg[LEG_R] = Vector3(0.35, 0.0, -0.05)
	else:
		# Falling: arms out for balance, legs apart, looking down.
		tg[HEAD] = Vector3(0.15, 0.0, 0.0)
		tg[ARM_L] = Vector3(-0.3, 0.0, fall_arm_out)
		tg[ARM_R] = Vector3(-0.3, 0.0, -fall_arm_out)
		tg[LEG_L] = Vector3(0.1, 0.0, fall_leg_spread)
		tg[LEG_R] = Vector3(-0.1, 0.0, -fall_leg_spread)

	# --- The recover move replaces the pose while it plays.
	var target_s := 1.0
	if _act_t >= 0.0:
		_act_t += delta
		var r := _recover_pose(_act_t, tg)
		bob = r[0]
		target_s = r[1]
		if _act_t >= RECOVER_TIME:
			_act_t = -1.0
	elif player.sneaking:
		target_s = sneak_height
	elif not on_floor:
		target_s = 1.0 + clampf(vy * stretch_per_speed, -0.05, max_stretch)

	for i in PARTS.size():
		_rot[i] = _rot[i].lerp(tg[i], k)
	_bob = lerpf(_bob, bob, k)

	# --- Squash and stretch: a spring pulled towards a target height.
	_squash_vel += (target_s - _squash) * squash_stiffness * delta
	_squash_vel *= exp(-squash_damping * delta)
	_squash = clampf(_squash + _squash_vel * delta, 0.6, 1.4)

	_write_pose()


## The local transform of a part for the current pose (rest pose + our rotation).
func _local_xf(i: int) -> Transform3D:
	var xf := _rest[i]
	xf.basis = _rest[i].basis * Basis.from_euler(_rot[i])
	if i == BODY:
		xf.origin.y += _bob
	return xf


func _write_pose() -> void:
	for i in PARTS.size():
		_nodes[i].transform = _local_xf(i)
	# Keep the volume constant: taller means thinner. The origin is at the
	# feet, so squashing keeps the feet on the ground.
	var side := 1.0 / sqrt(_squash)
	_root.scale = Vector3(side, _squash, side)


# ---------------------------------------------------------------- rewind

## Called by player.gd when a snapshot is recorded.
func capture_state() -> Dictionary:
	return {"rot": _rot.duplicate(), "bob": _bob, "sq": _squash, "sqv": _squash_vel,
			"ph": _phase, "t": _t, "run": _run, "vy": _prev_vy, "fl": _was_on_floor, "act": _act_t}


## Called by player.gd when a snapshot is replayed during a rewind.
func apply_state(s: Dictionary) -> void:
	if _exploded:
		_begin_reassemble()
	_rot = s.rot.duplicate()
	_bob = s.bob
	_squash = s.sq
	_squash_vel = s.sqv
	_phase = s.ph
	_t = s.t
	_run = s.run
	_prev_vy = s.vy
	_was_on_floor = s.fl
	_act_t = s.get("act", -1.0)
	_write_pose()


# ---------------------------------------------------------------- death

func explode() -> void:
	if _exploded:
		return
	_exploded = true
	_reassemble_t = -1.0
	var center := _nodes[BODY].global_position
	for i in PARTS.size():
		var n := _nodes[i]
		var xf := n.global_transform
		xf.basis = xf.basis.orthonormalized()   # drop any squash
		n.top_level = true                      # stop following the parent
		n.global_transform = xf
		var out := n.global_position - center
		out.y = 0.0
		if out.length() < 0.05:
			out = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
		_debris_vel[i] = out.normalized() * explode_speed * randf_range(0.6, 1.0) \
				+ Vector3.UP * explode_speed * randf_range(0.8, 1.3)
		_debris_spin[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * explode_spin


## For cutscenes (TickStory): the parts lie scattered at `places` (world
## transforms, in the order of PARTS) instead of flying off at random. Random
## is right in the game, but a filmed shot needs to know where they end up:
## thrown near an edge, Tick's chest could roll off it, camera and all.
func scatter(places: Array[Transform3D]) -> void:
	_exploded = true
	_reassemble_t = -1.0
	for i in PARTS.size():
		_nodes[i].top_level = true
		_nodes[i].global_transform = places[i]
		_debris_vel[i] = Vector3.ZERO
		_debris_spin[i] = Vector3.ZERO


## For cutscenes (TickStory): fly the scattered parts back together, slowly.
## Throw them apart first with explode().
func reassemble(time: float) -> void:
	if _exploded:
		_begin_reassemble(time)


func is_exploded() -> bool:
	return _exploded


func _begin_reassemble(time := reassemble_time) -> void:
	_reassemble_len = time
	_exploded = false
	for i in PARTS.size():
		_reassemble_from[i] = _nodes[i].global_transform
		_nodes[i].top_level = false
	_reassemble_t = 0.0


func _update_debris(delta: float) -> void:
	var space := player.get_world_3d().direct_space_state
	for i in PARTS.size():
		var n := _nodes[i]
		var v := _debris_vel[i]
		v.y -= debris_gravity * delta
		var p := n.global_position + v * delta
		# Find the ground under the part and bounce off it.
		var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 0.3,
				n.global_position + Vector3.DOWN * 3.0, 1 | 4, [player.get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and p.y < hit.position.y + 0.1 and v.y < 0.0:
			p.y = hit.position.y + 0.1
			v.y = -v.y * debris_bounce
			v.x *= 0.6
			v.z *= 0.6
			_debris_spin[i] *= 0.6
		_debris_vel[i] = v
		n.global_position = p
		var spin := _debris_spin[i]
		if spin.length() > 0.001:
			n.global_rotate(spin.normalized(), spin.length() * delta)


func _update_reassemble(delta: float) -> void:
	_reassemble_t += delta
	var w := smoothstep(0.0, 1.0, _reassemble_t / _reassemble_len)
	# Body first: Head and the arms hang off it, so it must be in place first.
	for i in PARTS.size():
		var n := _nodes[i]
		var target := (n.get_parent() as Node3D).global_transform * _local_xf(i)
		n.global_transform = _reassemble_from[i].interpolate_with(target, w)
	if _reassemble_t >= _reassemble_len:
		_reassemble_t = -1.0
		_write_pose()


# ---------------------------------------------------------------- live cosmetics

func _process(delta: float) -> void:
	if _exploded:
		_update_debris(delta)
	elif _reassemble_t >= 0.0:
		_update_reassemble(delta)

	var rewinding := TimeManager.is_rewinding
	var ratio := TimeManager.meter_ratio()

	# Wind-up key: slow when idle, fast when running, backwards when rewinding.
	var rate := lerpf(wind_key_idle_speed, wind_key_run_speed, _run)
	if rewinding:
		rate = -wind_key_rewind_speed
	elif _act_t > 0.8 and _act_t < 1.6:
		rate = wind_key_run_speed * 1.6     # getting up: he winds himself back up
	elif _exploded:
		rate = 0.0
	_wind_rate = lerpf(_wind_rate, rate, 1.0 - exp(-6.0 * delta))
	_wind_key.rotate_object_local(Vector3.BACK, _wind_rate * delta)

	# Clock hands show the meter: 12 o'clock = empty, almost a full turn
	# clockwise = full. While rewinding they spin backwards instead.
	if rewinding:
		_hands_angle += hands_rewind_speed * delta
	else:
		_hands_angle = lerp_angle(_hands_angle, -ratio * TAU * 0.92, 1.0 - exp(-8.0 * delta))
	_hands.rotation.z = _hands_angle

	_update_glow(delta, ratio, rewinding)
	_update_fp_arm(delta, rewinding)


func _update_glow(delta: float, ratio: float, rewinding: bool) -> void:
	if _glow == null:
		return
	var col := _glow_color
	var energy := glow_energy
	if rewinding:
		col = _glow_color.lightened(0.35)
		energy = rewind_glow_energy
	elif ratio <= 0.001:
		energy = 0.0
	elif ratio < low_threshold:
		col = low_color
	var k := 1.0 - exp(-8.0 * delta)
	_glow.emission = _glow.emission.lerp(col, k)
	_glow_energy_now = lerpf(_glow_energy_now, energy, k)
	# Blink and flicker go on top of the smoothed value, so they stay crisp.
	var e := _glow_energy_now
	if rewinding:
		e *= 1.0 - rewind_flicker * randf()
	elif ratio < low_threshold and ratio > 0.001:
		e *= 0.25 + 0.75 * (0.5 + 0.5 * cos(Time.get_ticks_msec() * 0.001 * TAU * blink_speed))
	_glow.emission_energy_multiplier = e
	# With the glow off, the glass goes dark too.
	_glow.albedo_color = Color(0.05, 0.07, 0.1).lerp(_glow.emission, clampf(_glow_energy_now / glow_energy, 0.0, 1.0))


func _update_fp_arm(delta: float, rewinding: bool) -> void:
	var show := smoothstep(0.6, 1.0, player.view_blend) * (0.0 if player.dead else 1.0)
	_fp_arm.visible = show > 0.01
	if not _fp_arm.visible:
		return
	# While rewinding, lift the wrist a little to look at the gauge.
	_fp_raise = lerpf(_fp_raise, 1.0 if rewinding else 0.0, 1.0 - exp(-8.0 * delta))
	var s := sin(_phase)
	var sway := Vector3(cos(_phase) * 0.012, -absf(s) * 0.018, 0.0) * _run \
			+ Vector3(0.0, sin(_t * idle_bob_speed) * 0.004, 0.0)
	_fp_arm.position = fp_arm_offset + sway + Vector3(0.0, -0.35 * (1.0 - show) + 0.05 * _fp_raise, 0.0)
	var r := fp_arm_rotation_deg * (PI / 180.0)
	_fp_arm.rotation = r + Vector3(s * 0.06 * _run + 0.25 * _fp_raise, 0.0, 0.0)
