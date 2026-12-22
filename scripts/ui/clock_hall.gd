class_name ClockHall
extends Node3D
## Inside the Great Clock: a stone hall, the back of the clock face glowing
## with the dawn behind it, a wall of meshing gears, and the Keeper at its
## crank on the right. Both story cutscenes use it:
##   - the opening (IntroCutscene): the Keeper turns faster and faster until
##     the big gear snaps;
##   - Tick's story (TickStory): the same hall in Tick's memory, the same snap.
## Keeping the set in one class means the two can never disagree.
##
## Drive it with one number, `frenzy` (0 = calm .. 1 = about to break): the
## gears, the clock hands, the Keeper's sway and the lamp's colour all follow
## it every frame. snap() breaks the big gear.
##
## The hall is built in code (like the bosses); the Keeper is a rigged model,
## assets/characters/Keeper_rigged.glb: one skinned mesh on a skeleton. Its
## arms reach for the crank handle with inverse kinematics (TwoBoneIK3D), and
## its chest gear and pendulum turn through their bones (KeeperRig).
## Its own light lives in `environment`: put it on the camera (or a
## WorldEnvironment) while the hall is on screen.

const DAWN := Color(1.0, 0.8, 0.55)
const KEEPER_MODEL := preload("res://assets/characters/Keeper_rigged.glb")
const BAR_RADIUS := 0.12   ## the crank's bar (the grip the Keeper holds)
const CRANK_ARM := 0.4     ## how far the bar is from the crank's axle
const ARM_REACH := 1.56    ## shoulder to wrist with the arm straight (upper arm 0.85 + lower arm 0.71)
const HOLD_RADIUS := 0.15  ## the circle the fingers follow round the bar: its radius plus a finger
const KNUCKLES := 0.076    ## from the wrist to the knuckles, along the hand (from the rig)
const CRANK_SPOT := Vector3(5.6, 0.0, -3.3)   ## where the Keeper stands, at its crank
const FINGER := [0.1, 0.09] ## the two finger segments' lengths (to the next joint, to the tip)

var frenzy := 0.0                 ## 0 = calm .. 1 = about to break
var reverse := false              ## the gears and the clock's hands turn backwards (story version A)
## True: the figure at the crank is nobody we could recognise. The Keeper goes
## away and a plain dark cloak stands in its place (_build_stranger). Painting
## the Keeper black isn't enough: the sunburst crest on its hood gives it away.
var stranger := false:
	set(v):
		stranger = v
		keeper.visible = not v
		_stranger.visible = v
var environment: Environment      ## the hall's dark, warm, foggy look
var gears: GearTrain
var crown: MeshInstance3D         ## the big gear the Keeper's crank drives: it snaps
var keeper: Node3D
var lamp: OmniLight3D             ## the warm light that turns red as things go wrong

var _handle: Node3D               ## the crank handle (rides on the crank gear)
var _hands: Array[Node3D] = []    ## the clock's hands, seen from behind
var _hand_angle := 0.0
var _rig: KeeperRig               ## turns the chest gear, swings the pendulum, leans the chest
var _ik: TwoBoneIK3D              ## bends both arms so the wrists reach the bar
var _grip: KeeperGrip             ## turns the hands to the bar and closes the fingers round it
var _anim: AnimationPlayer        ## the model's own "Idle" (breathing, head, skirt)
var _chest_rest: Vector3          ## where the Keeper's chest is, to measure the reach from
var _grips: Array[Node3D] = []    ## the two points on the crank's bar the hands hold
var _wrists: Array[Node3D] = []   ## the IK targets: where each wrist must be to hold the bar
var _gear_angle := 0.0            ## the chest gear's turn
var _swing := 0.0                 ## the pendulum's phase
var _stranger: Node3D             ## the cloaked figure (see `stranger`)
var _tending: Node3D              ## what the Keeper's hand is on, away from its crank (see tend)
var _resting := false             ## the Keeper just stands somewhere (see rest)
var _pieces: Array = []           ## flying bits of the broken gear: [node, velocity, spin]


func _ready() -> void:
	_build()


## Everything that "goes faster" reads `frenzy`: speeds grow exponentially
## with it (pow), so it starts gentle and ends wild.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# `way` is +1 or -1: turning backwards is the same speed, negated.
	var way := -1.0 if reverse else 1.0
	if gears.running:
		gears.speed = way * 0.35 * pow(60.0, frenzy)
	_hand_angle += way * delta * 0.05 * pow(200.0, frenzy)
	# Seen from behind the face, the hands turn the "wrong" way round.
	_hands[0].rotation.z = _hand_angle / 12.0
	_hands[1].rotation.z = _hand_angle
	lamp.light_color = DAWN.lerp(Color(1.0, 0.25, 0.15), frenzy)
	_reach()
	# The Keeper's own clockwork runs with the machine: its chest gear turns
	# and its pendulum swings, faster and faster (and stops when it breaks).
	# (KeeperRig applies these to the bones.)
	if gears.running:
		var pace := pow(12.0, frenzy)
		_gear_angle += delta * 1.5 * pace
		_swing += delta * PI * pace
		_anim.speed_scale = 1.0 + frenzy * 2.0
	_rig.gear_angle = _gear_angle
	_rig.swing = sin(_swing) * 0.3 * (1.0 if gears.running else 0.2)
	_fly_pieces(delta)


## The big gear breaks: it vanishes into flying pieces and sparks, the whole
## machine stops dead, the light flashes red and the Keeper staggers back.
## (The caller plays the sounds and handles `frenzy`.)
func snap() -> void:
	gears.running = false
	var centre := crown.global_position
	crown.visible = false
	var mat := crown.material_override
	for i in 14:
		var bit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.4, 1.2), randf_range(0.3, 0.9), 0.3)
		bit.mesh = box
		bit.material_override = mat
		var a := TAU * i / 14.0
		var out := Vector3(cos(a), sin(a), 0.0)
		bit.position = to_local(centre) + out * randf_range(0.5, 2.0)
		add_child(bit)
		_pieces.append([bit, out * randf_range(5.0, 12.0) + Vector3(0, 4.0, randf_range(2.0, 6.0)),
				Vector3(randf(), randf(), randf()) * 12.0])
	burst(self, centre, Color(1.0, 0.7, 0.3), 90, 14.0, 0.25)
	lamp.light_energy = 6.0
	create_tween().tween_property(lamp, "light_energy", 1.4, 1.2)
	var stagger := create_tween()
	stagger.tween_property(keeper, "position:z", keeper.position.z + 1.2, 0.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var recoil := create_tween()
	recoil.tween_property(_stranger, "position:z", _stranger.position.z + 1.2, 0.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# It lets go of the crank: fading the IK's influence to 0 hands the arms
	# back to the Idle animation, so they fall to its sides; it straightens up.
	create_tween().tween_property(_ik, "influence", 0.0, 0.35)
	create_tween().tween_property(_rig, "lean", -0.12, 0.4)
	create_tween().tween_property(_grip, "influence", 0.0, 0.3)


## Send the Keeper away from its crank, to stand at `at` (hall space), turned by
## `yaw`, with its right hand on `target` (a node it follows every frame).
## tend(null) puts it back at the crank. TickStory uses it: the Keeper winding
## the key on Tick's back.
func tend(target: Node3D, at := CRANK_SPOT, yaw := PI) -> void:
	_tending = target
	_resting = false
	_ik.influence = 1.0
	keeper.position = at
	keeper.rotation = Vector3(0, yaw, 0)
	_grip.influence = 0.0 if target else 1.0     # the fingers were bent for the crank's bar


## Send the Keeper to stand at `at` (hall space), turned by `yaw`, with its arms
## at its sides: the IK and the grip let go, so its Idle animation moves them.
func rest(at: Vector3, yaw: float) -> void:
	_tending = null
	_resting = true
	_ik.influence = 0.0
	_grip.influence = 0.0
	keeper.position = at
	keeper.rotation = Vector3(0, yaw, 0)


## A one-off burst of little cubes flying out from `at` (sparks, or debris),
## added under `parent`. Static, so the cutscenes can use it outside the hall.
static func burst(parent: Node3D, at: Vector3, colour: Color, count: int, speed: float, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = 2.5
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -18.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	m.disable_fog = true
	cube.material = m
	p.mesh = cube
	parent.add_child(p)
	p.global_position = at
	p.emitting = true


## How the hands hold the bar. We decide the grip first, then put the wrist
## where that grip needs it. The grip is an overhand one, and it stays the
## same relative to the Keeper all the way round (a crank's bar rolls inside
## the hands; the hands don't roll with it):
##   - `palm` faces down onto the bar: the hand rests on top of it;
##   - `fingers` point inwards, across the bar (the left hand's to the
##     Keeper's right, the right hand's to its left), then curl down over it.
## A hand's rotation is then: +Z (palm side) = palm, +Y (fingers) = fingers,
## and +X = Y x Z. Both are made square to the bar (`slide` takes away any
## part along it), so the fingers really go round the bar. The knuckles must
## sit HOLD_RADIUS from the bar's centre, straight above it, so the wrist is
## HOLD_RADIUS above the bar and KNUCKLES back from the knuckles. The IK
## brings the wrists there; KeeperGrip turns the hands and bends the fingers.
##
## (A first version turned the hands with the crank. The wrists then twisted
## a whole turn round the forearms on every turn of the crank:
## tests/keeper_arm_log.tscn showed them at up to 237 degrees.)
##
## Then the Keeper's chest leans into each turn: the further the handle is
## from its chest, the more it bends forward, plus a little sway.
func _reach() -> void:
	if not gears.running:
		return
	if _resting:
		_rig.lean = 0.0
		return
	if _tending:
		# The right hand on what it's tending, the left one resting in front.
		# (Grip 0 is the left, 1 the right.)
		_wrists[1].global_position = _tending.global_position + Vector3(0, 0.1, 0)
		_wrists[0].global_position = keeper.to_global(Vector3(0.45, 1.5, 0.75))
		_rig.lean = 0.22
		return
	var along := _handle.global_basis.z.normalized()      # the bar's direction
	var palm := Vector3.DOWN.slide(along).normalized()
	for i in _grips.size():
		var inwards := -keeper.global_basis.x if i == 0 else keeper.global_basis.x
		var fingers := inwards.slide(along).slide(palm).normalized()
		_grip.hands[i] = Basis(fingers.cross(palm), fingers, palm)
		_wrists[i].global_position = _grips[i].global_position - palm * HOLD_RADIUS - fingers * KNUCKLES
	var far := _handle.global_position.distance_to(_chest_rest)
	_rig.lean = clampf((far - 1.3) * 0.5, 0.0, 0.3) + 0.08
	# (Kept small: a bigger sway carries a shoulder out of reach of the bar.)
	keeper.rotation.z = sin(gears.drive * 2.0) * 0.02 * (1.0 + frenzy)


## Bits of the snapped gear fly off and fall (a simple hand-made physics:
## velocity, gravity, spin).
func _fly_pieces(delta: float) -> void:
	for p: Array in _pieces:
		var node := p[0] as Node3D
		p[1] += Vector3(0, -22.0, 0) * delta
		node.position += p[1] * delta
		node.rotate(p[2].normalized(), p[2].length() * delta)


# ================================================================= building

func _build() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.02, 0.018, 0.022)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.4, 0.32, 0.26)
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.12, 0.08, 0.06)
	environment.fog_density = 0.012

	# Floor and back wall, in the game's stone (shaders/stone.gdshader).
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://shaders/stone.gdshader")
	stone.set_shader_parameter("stone", Color(0.34, 0.3, 0.3))
	stone.set_shader_parameter("joint", Color(0.16, 0.14, 0.15))
	stone.set_shader_parameter("cell_size", 2.0)
	add_child(MapProps.box(Vector3(44, 0.5, 16), stone, Vector3(0, -0.25, 1.5)))
	add_child(MapProps.box(Vector3(44, 40, 1), stone, Vector3(0, 18, -6.5)))
	for x in [-14.0, 14.0]:
		add_child(MapProps.box(Vector3(2.4, 40, 2.4), stone, Vector3(x, 18, -4.8)))

	# The clock face, from behind: a disc lit by the dawn outside, with dark
	# hour marks, a brass rim and two hands on pivots.
	var face_at := Vector3(0, 14, -5.8)
	var face := MapProps.cyl(6.5, 0.2, MapProps.mat(Color(1.0, 0.86, 0.64), 1.6), face_at)
	face.rotation.x = PI / 2.0
	add_child(face)
	var rim := MapProps.ring(6.6, 0.35, MapProps.mat(Color(0.7, 0.52, 0.28), 0.0, 0.6, 0.35), face_at + Vector3(0, 0, 0.1))
	rim.rotation.x = PI / 2.0
	add_child(rim)
	var dark := MapProps.mat(Color(0.08, 0.06, 0.06))
	for k in 12:
		var a := k * TAU / 12.0
		var mark := MapProps.box(Vector3(0.3, 1.1 if k % 3 == 0 else 0.6, 0.1), dark,
				face_at + Vector3(sin(a), cos(a), 0.0) * 5.4 + Vector3(0, 0, 0.15))
		mark.rotation.z = -a
		add_child(mark)
	for h in 2:
		var pivot := Node3D.new()
		pivot.position = face_at + Vector3(0, 0, 0.25 + h * 0.08)
		var length := 3.6 if h == 0 else 5.4
		pivot.add_child(MapProps.box(Vector3(0.4 if h == 0 else 0.24, length, 0.08), dark, Vector3(0, length * 0.42, 0)))
		add_child(pivot)
		_hands.append(pivot)

	# The gears: a big crown gear under the face, chains of gears climbing the
	# wall on both sides, and one running right to the Keeper's crank. They're
	# a GearTrain (scripts/bosses/gear_train.gd), so they really mesh.
	gears = GearTrain.new()
	add_child(gears)
	gears.speed = 0.35
	var flat := Basis()                       # in the wall's plane, axles along Z
	var big := gears.add_gear(Vector3(0, 4.0, -5.0), 2.4, flat, 0)
	crown = gears._gears[big].node
	gears.add_chain(big, [Vector3(-6, 6, -5), Vector3(-10, 12, -5), Vector3(-9, 21, -5)], 0, 1.6, 1.0)
	gears.add_chain(big, [Vector3(7, 8, -5), Vector3(10, 15, -5), Vector3(8, 23, -5)], 0, 1.6, 1.0)
	var to_crank := gears.add_chain(big, [Vector3(5.6, 2.6, -5)], 0)
	var crank: Dictionary = gears._gears[to_crank[-1]]
	# The handle sticks out of the crank gear towards us, and turns with it.
	# Its circle (CRANK_ARM from the axle), the Keeper's distance and the two
	# grip points are chosen together so that each wrist always stays within
	# the Keeper's reach (ARM_REACH): if a target is further than the arm is
	# long, the IK can only point the arm straight at it, and the elbow
	# snaps as the arm goes from straight to bent. Measured over a whole
	# turn, the wrists stay about 0.8 to 1.43 m from the shoulders, so the
	# elbows always keep a bend (tests/keeper_arm_log.tscn prints them).
	var brass := MapProps.mat(Color(0.75, 0.56, 0.3), 0.0, 0.6, 0.35)
	_handle = Node3D.new()
	_handle.position = Vector3(CRANK_ARM, 0, 0.9)
	(crank.node as Node3D).add_child(_handle)
	var grip := MapProps.cyl(0.12, 0.9, brass)
	grip.rotation.x = PI / 2.0
	grip.position.z = -0.45
	_handle.add_child(grip)

	_build_keeper(CRANK_SPOT)
	_build_stranger()

	# Light: a warm lamp in front (it turns red as things go wrong), and the
	# glow of the face on the gears around it.
	lamp = OmniLight3D.new()
	lamp.position = Vector3(2, 9, 6)
	lamp.omni_range = 34
	lamp.light_energy = 1.4
	lamp.light_color = DAWN
	lamp.shadow_enabled = true
	add_child(lamp)
	# A cool light from the right picks the Keeper out of the dark.
	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(10, 5, -1)
	rim_light.omni_range = 9
	rim_light.light_energy = 4.0
	rim_light.light_color = Color(0.6, 0.7, 1.0)
	add_child(rim_light)
	var glow := OmniLight3D.new()
	glow.position = face_at + Vector3(0, 0, 3)
	glow.omni_range = 16
	glow.light_energy = 2.0
	glow.light_color = DAWN
	add_child(glow)


## The Keeper: the rigged model in assets/characters/Keeper_rigged.glb. It
## faces the gears (-Z), so we see its back: the pendulum in its slot, and the
## dawn crest behind its hood.
##
## Three things move it, in this order every frame:
##   1. its AnimationPlayer plays "Idle" (breathing, head, skirt), looped;
##   2. KeeperRig (a skeleton modifier) turns the chest gear, swings the
##      pendulum and leans the chest;
##   3. a TwoBoneIK3D bends each arm (upper arm + lower arm) so the hand lands
##      on the crank handle.
## The modifiers are children of the Skeleton3D, and run in child order.
func _build_keeper(at: Vector3) -> void:
	keeper = KEEPER_MODEL.instantiate()
	keeper.name = "Keeper"
	keeper.position = at
	keeper.rotation.y = PI                    # the model faces +Z; the gears are at -Z
	add_child(keeper)
	var skel := keeper.find_child("Skeleton3D", true, false) as Skeleton3D
	_chest_rest = skel.to_global(skel.get_bone_global_rest(skel.find_bone("Chest")).origin + Vector3(0, 0.6, 0))

	_anim = keeper.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# The animation is imported as "play once"; we want it to repeat. (This
	# changes the imported resource in memory only, for every Keeper; fine.)
	_anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
	_anim.play("Idle")

	_rig = KeeperRig.new()
	skel.add_child(_rig)

	# Inverse kinematics: we say where the wrist must go (a target node) and
	# which way the elbow should point (a pole node), and the IK works out the
	# two arm rotations. "Two bone" = upper arm + lower arm; the hand (the end
	# bone) is carried along. _reach() moves the targets every frame.
	_ik = TwoBoneIK3D.new()
	skel.add_child(_ik)
	_ik.set_setting_count(2)
	# Two grip points along the bar (it runs back towards the gear, along the
	# handle's -Z), one per hand. They ride on the handle, so they go round
	# with the crank.
	var grips := [-0.08, -0.28]
	for i in 2:
		var side := "Left" if i == 0 else "Right"
		_ik.set_root_bone_name(i, side + "UpperArm")
		_ik.set_middle_bone_name(i, side + "LowerArm")
		_ik.set_end_bone_name(i, side + "Hand")
		var grip := Node3D.new()
		grip.name = side + "Grip"
		grip.position = Vector3(0, 0, grips[i])
		_handle.add_child(grip)
		_grips.append(grip)
		var wrist := Node3D.new()
		wrist.name = side + "Wrist"
		add_child(wrist)
		_wrists.append(wrist)
		_ik.set_target_node(i, _ik.get_path_to(wrist))
		# The elbows point out to the sides and a little down and back, like
		# someone leaning on a heavy crank. Model space: +X is its left, +Z
		# its front.
		var pole := Node3D.new()
		pole.name = side + "Elbow"
		pole.position = Vector3(1.6 if i == 0 else -1.6, 1.4, -0.6)
		keeper.add_child(pole)
		_ik.set_pole_node(i, _ik.get_path_to(pole))

	# The hands, last: after the IK has placed the wrists.
	_grip = KeeperGrip.new()
	skel.add_child(_grip)
	_finger_curls()
	_reach()           # so the very first frame already has the grip


## The stranger: a tall black cloak with a hood, and two sleeves out to the
## crank. Unlit, so no lamp can show a face: it's a shape, not a someone.
func _build_stranger() -> void:
	_stranger = Node3D.new()
	_stranger.name = "Stranger"
	_stranger.position = CRANK_SPOT
	add_child(_stranger)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.01, 0.008, 0.012)
	_stranger.add_child(MapProps.cyl(0.95, 2.9, black, Vector3(0, 1.45, 0), 0.42))
	_stranger.add_child(MapProps.ball(0.46, black, Vector3(0, 3.0, -0.1)))
	_stranger.add_child(MapProps.cyl(0.46, 0.7, black, Vector3(0, 3.45, 0.05), 0.02))
	for x in [-0.42, 0.42]:
		var sleeve := MapProps.box(Vector3(0.26, 0.26, 1.1), black, Vector3(x * 0.8, 2.45, -0.6))
		_stranger.add_child(sleeve)
	# A dull red glow on the wall behind, so the dark shape shows against it.
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.35, 0.2)
	glow.light_energy = 5.0
	glow.omni_range = 6.0
	glow.position = Vector3(2.2, 2.4, -0.4)
	_stranger.add_child(glow)
	_stranger.visible = false


## How far to bend each finger joint so the finger runs round the bar. Picture
## the circle of radius HOLD_RADIUS round the bar's centre: the knuckle is on
## it, and so should the next joint and the fingertip be. A straight segment
## of length L between two points of a circle of radius R (a "chord") spans an
## angle of 2 * asin(L / 2R) round it, and leans half that angle in from the
## circle's direction at its start. So:
##   - the first segment leans in by half its own angle;
##   - the second leans in by the rest of the first one's angle, plus half of
##     its own (each bend is measured from the segment before it).
func _finger_curls() -> void:
	var first := 2.0 * asin(FINGER[0] / (2.0 * HOLD_RADIUS))
	var second := 2.0 * asin(FINGER[1] / (2.0 * HOLD_RADIUS))
	_grip.curl_proximal = first / 2.0
	_grip.curl_intermediate = first / 2.0 + second / 2.0
