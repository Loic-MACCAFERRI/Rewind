class_name EchoGhost
extends Node3D
## A dark copy of Tick that replays moments he lived (see echo.gd, World 6's
## boss). It's the same model as Tick, painted black, and it doesn't animate by
## itself: each frame it's given a MOMENT, and takes the place and the pose Tick
## had then. So it runs, jumps, sneaks and hesitates exactly like he did.
##
## Two kinds:
##   an ECHO    black, with gold eyes and a broken gold ring behind its head.
##              Gold, like every boss: rewinding doesn't touch it.
##   a SHADE    see-through and pink: a few seconds Tick undid.

const TICK := preload("res://assets/characters/Tick.glb")
const PINK := Color(1.0, 0.35, 0.6)
const GOLD := Color(1.0, 0.78, 0.3)

## It can't hurt while this is above 0 (it has just appeared), or while `apart`
## is false (it was already touching Tick when it got dangerous: it has to get
## clear of him first, or letting go of a rewind could kill on the spot).
var harmless := 1.0
var apart := false

var body: StandardMaterial3D      ## the black (or pink) of its whole body
var _shade := false
var _nodes: Array[Node3D] = []    ## its parts, in TickAnimator.PARTS order
var _rest: Array[Transform3D] = []
var _root: Node3D
var _glow: StandardMaterial3D
var _smoke: CPUParticles3D
var _aura: OmniLight3D


static func make(shade := false) -> EchoGhost:
	var g := EchoGhost.new()
	g._shade = shade
	return g


func _ready() -> void:
	var model := TICK.instantiate() as Node3D
	model.rotation.y = PI                  # Tick.glb looks at +Z, the game's "forward" is -Z
	add_child(model)
	_root = model.find_child("Tick", true, false) as Node3D
	for part_name in TickAnimator.PARTS:
		var n := model.find_child(part_name, true, false) as Node3D
		_nodes.append(n)
		_rest.append(n.transform)
	if _shade:
		body = MapProps.mat(Color(PINK, 0.3), 0.5)
		body.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow = MapProps.mat(Color(1.0, 0.7, 0.85, 0.8), 1.5)
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		body = MapProps.mat(Color(0.035, 0.015, 0.03), 0.0, 0.3, 0.35)
		body.rim_enabled = true            # its edge catches the light, or it'd be a hole
		body.rim = 1.0
		# A thin pink outline, or it would melt into the dark floor: the same
		# shape again, a little fatter, with only its far side drawn.
		var outline := MapProps.mat(PINK)
		outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outline.cull_mode = BaseMaterial3D.CULL_FRONT
		outline.grow = true
		outline.grow_amount = 0.022
		body.next_pass = outline
		_glow = MapProps.mat(GOLD, 4.0)
	# Tick's eyes, gauge and clock are the "TimeGlow" material: gold on an echo.
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if _shade:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			m.set_surface_override_material(i, _glow if mat and mat.resource_name == "TimeGlow" else body)
	if not _shade:
		_build_halo()
		_build_smoke()
		var light := OmniLight3D.new()
		light.light_color = PINK
		light.light_energy = 1.2
		light.omni_range = 3.5
		light.position.y = 0.8
		add_child(light)
		_aura = light


## The broken ring: pieces of a gold circle behind its head, like a clock with
## hours missing.
func _build_halo() -> void:
	var halo := MapProps.motion(Vector3.BACK, 0.5)
	halo.position = Vector3(0, 1.05, 0.32)
	var m := MapProps.mat(GOLD, 1.2, 0.8, 0.3)
	for k in 12:
		if k in [2, 5, 6, 9]:
			continue
		var a := k * TAU / 12.0
		var piece := MapProps.box(Vector3(0.22, 0.05, 0.05), m, Vector3(sin(a), cos(a), 0) * 0.5)
		piece.rotation.z = -a
		halo.add_child(piece)
	add_child(halo)


func _build_smoke() -> void:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 0.9
	p.position.y = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.direction = Vector3.UP
	p.spread = 40.0
	p.gravity = Vector3(0, 0.8, 0)
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.13
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	m.material = MapProps.mat(Color(0.25, 0.04, 0.14), 0.6)
	p.mesh = m
	add_child(p)
	_smoke = p


## Remember how Tick is right now: one moment, to be replayed later.
static func moment_of(p: Player) -> Dictionary:
	var pose := p.animator.capture_state()
	return {"at": p.global_position, "yaw": p.body_pivot.rotation.y,
			"rot": pose.rot, "bob": pose.bob, "sq": pose.sq}


## Take the place and the pose of a moment.
func show_moment(m: Dictionary) -> void:
	global_position = m.at
	rotation.y = m.yaw
	pose(m.rot, m.bob, m.sq)


## Turn the parts, the way TickAnimator does it (see TickAnimator._write_pose).
func pose(rot: PackedVector3Array, bob: float, squash: float) -> void:
	for i in _nodes.size():
		var xf := _rest[i]
		xf.basis = _rest[i].basis * Basis.from_euler(rot[i])
		if i == TickAnimator.BODY:
			xf.origin.y += bob
		_nodes[i].transform = xf
	var side := 1.0 / sqrt(squash)
	_root.scale = Vector3(side, squash, side)


## The end of the fight: no more smoke, pink outline or pink light.
func calm_down() -> void:
	_smoke.emitting = false
	body.next_pass = null
	create_tween().tween_property(_aura, "light_color", Color(1.0, 0.95, 0.82), 1.0)


## Is it touching Tick, and allowed to hurt him? Called every frame.
func catches(p: Player, delta: float) -> bool:
	harmless -= delta
	var d := p.global_position - global_position
	var touching := Vector2(d.x, d.z).length() < 0.7 and absf(d.y) < 1.1
	if not touching:
		apart = true
	return touching and apart and harmless <= 0.0


## Not dangerous for `seconds`, and then only once it's been clear of Tick.
func make_harmless(seconds: float) -> void:
	harmless = maxf(harmless, seconds)
	apart = false
