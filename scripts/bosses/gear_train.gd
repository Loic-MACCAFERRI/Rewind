class_name GearTrain
extends Node3D
## A set of gears that really mesh: each gear's teeth slot into the gaps of
## the gear next to it, and it turns the other way at the right speed.
##
## The maths (worth knowing, it's short):
##   - Two gears touching at their "pitch circles" (radius r) roll without
##     slipping, so their rims move at the same speed:  rA * wA = -rB * wB.
##     The minus is because meshing gears turn in opposite directions.
##     So each gear's angle is  ratio * drive + offset, where `drive` is one
##     number for the whole train and  ratioB = -ratioA * rA / rB.
##   - To make the teeth interleave, B's starting angle (offset) is chosen so
##     that when a tooth of A points at B, a GAP of B points back at A
##     (see _mesh_offset()).
##   - Teeth per metre of radius is the same for every gear (TEETH_PER_M), so
##     the teeth have the same size and spacing on every gear, like a real set.
##
## Gears belong to a "branch". A branch can be jammed: it stops and turns red
## from one end to the other. Its first gear stays pressed against the gear
## that drives it, which keeps turning: the two GRIND. That spot shakes and
## throws a stream of sparks (and makes a scraping noise) for as long as the
## driver turns, see _update_grind().

const TEETH_PER_M := 12.0
const THICK := 0.3
const TOOTH_DEPTH := 0.26        ## how far teeth stick out: the same on every gear, like the spacing
const MAT_BRASS := preload("res://materials/gold.tres")

var drive := 0.0                  ## the angle of the driving gear (radians)
var speed := 0.3                  ## how fast `drive` grows (radians per second)
var running := true

var _gears: Array[Dictionary] = []
var _branch_drive := {}           ## jammed branch -> the drive value it stopped at
var _copper: StandardMaterial3D
var _red: StandardMaterial3D
var _grinds: Array[Dictionary] = []  ## one per jammed branch: where it grinds, its sparks...
static var _mesh_cache := {}      ## "teeth_radius" -> ArrayMesh (shared by equal gears)


func _ready() -> void:
	_copper = StandardMaterial3D.new()
	_copper.albedo_color = Color(0.9, 0.6, 0.42)
	_copper.metallic = 0.3
	_copper.roughness = 0.45
	_red = StandardMaterial3D.new()
	_red.albedo_color = Color(0.95, 0.3, 0.25)
	_red.emission_enabled = true
	_red.emission = Color(0.95, 0.3, 0.25)
	_red.emission_energy_multiplier = 1.2


func _process(delta: float) -> void:
	if running:
		drive += speed * delta
	_update_grind(delta)
	for g in _gears:
		var d: float = _branch_drive.get(g.branch, drive)
		var angle: float = g.ratio * d + g.offset + g.jolt
		g.node.basis = g.orient * Basis(Vector3.BACK, angle)


# ---------------------------------------------------------------- building

## Add a gear. `orient` turns the gear's flat face: its axle is the basis' Z.
## Returns its index. With `mesh_with` >= 0 it meshes with that gear (they must
## lie in the same plane); otherwise it turns with `ratio`, e.g. through an axle.
func add_gear(pos: Vector3, radius: float, orient: Basis, branch: int,
		mesh_with := -1, ratio := 1.0, mat: Material = null) -> int:
	var teeth := maxi(6, roundi(radius * TEETH_PER_M))
	var node := MeshInstance3D.new()
	node.mesh = _gear_mesh(teeth, radius)
	node.material_override = mat if mat else (MAT_BRASS if _gears.size() % 2 == 0 else _copper)
	add_child(node)
	node.position = pos
	var g := {"node": node, "orient": orient, "r": radius, "n": teeth, "branch": branch,
			"ratio": ratio, "offset": 0.0, "jolt": 0.0, "pos": pos, "driver": mesh_with}
	if mesh_with >= 0:
		var a: Dictionary = _gears[mesh_with]
		g.ratio = -a.ratio * a.r / radius
		g.offset = _mesh_offset(a, g)
	_gears.append(g)
	return _gears.size() - 1


## A line of meshing gears from gear `from` towards each point in `path` in
## turn, ending EXACTLY on the last point. Sizes alternate big / small; near the
## end the last two are sized to land on the target. Returns their indices.
func add_chain(from: int, path: Array[Vector3], branch: int, big := 1.0, small := 0.67) -> Array[int]:
	var out: Array[int] = []
	var prev := from
	var target_i := 0
	var use_big := false
	for safety in 200:
		var p: Dictionary = _gears[prev]
		var here: Vector3 = p.pos
		var target: Vector3 = path[target_i]
		var last := target_i == path.size() - 1
		var gap: float = here.distance_to(target) - p.r     # room left for the next gear(s)
		if not last and gap < big + small:
			target_i += 1                                    # close enough: aim at the next point
			continue
		var r: float
		if last and gap <= 1.5:
			r = gap                                          # the final gear, right on target
		elif last and gap < 3.4:
			r = clampf((gap - 0.9) / 2.0, 0.5, 1.2)          # leaves ~0.9 m for the final one
		else:
			r = big if use_big else small
			use_big = not use_big
		var dir := (target - here).normalized()
		prev = add_gear(here + dir * (p.r + r), r, p.orient, branch, prev)
		out.append(prev)
		if last and gap <= 1.5:
			break
	return out


## B's starting angle so its gaps line up with A's teeth (see the top note).
func _mesh_offset(a: Dictionary, b: Dictionary) -> float:
	# Direction from A to B, measured in the gears' own plane.
	var local: Vector3 = (a.orient as Basis).inverse() * (b.pos - a.pos)
	var phi := atan2(local.y, local.x)
	var k: float = a.r / b.r
	# When A's tooth 0 points at B (A's angle = phi), B's angle must put a gap
	# at phi + PI, i.e. a tooth half a tooth further on.
	var b_angle_then: float = phi + PI + PI / b.n
	# b_angle = -k * a_angle + C   (with a_angle = a.ratio*drive + a.offset)
	var c: float = b_angle_then + k * phi
	return -k * a.offset + c


## One mesh per gear size: a disc, a raised hub, spokes cut out (dark ring)
## and the teeth, merged into a single mesh so 80 gears stay cheap to draw.
func _gear_mesh(teeth: int, r: float) -> ArrayMesh:
	var key := "%d_%.3f" % [teeth, r]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flat := Basis(Vector3.RIGHT, PI / 2)          # cylinders stand on Y: lay them on Z
	var body := CylinderMesh.new()
	body.top_radius = r - TOOTH_DEPTH * 0.4
	body.bottom_radius = r - TOOTH_DEPTH * 0.4
	body.height = THICK
	body.radial_segments = teeth * 2
	st.append_from(body, 0, Transform3D(flat, Vector3.ZERO))
	var hub := CylinderMesh.new()
	hub.top_radius = r * 0.28
	hub.bottom_radius = r * 0.28
	hub.height = THICK * 1.8
	st.append_from(hub, 0, Transform3D(flat, Vector3.ZERO))
	var rim := CylinderMesh.new()                       # a raised ring, so it reads as a wheel
	rim.top_radius = r * 0.62
	rim.bottom_radius = r * 0.62
	rim.height = THICK * 1.3
	rim.radial_segments = teeth * 2
	st.append_from(rim, 0, Transform3D(flat, Vector3.ZERO))
	var tooth := BoxMesh.new()
	tooth.size = Vector3(TOOTH_DEPTH, TAU * r / teeth * 0.5, THICK)   # radial, along the rim, thickness
	for k in teeth:
		var a := TAU * k / teeth
		st.append_from(tooth, 0, Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a), sin(a), 0) * r))
	var m := st.commit()
	_mesh_cache[key] = m
	return m


# ---------------------------------------------------------------- jamming

## Stop a branch: it freezes, a red "jam" runs along it from its far end
## (the plate) to where it's driven, every gear jolts as the jam reaches it,
## and then its first gear grinds against its driver. Returns how long the
## jam takes to run along the branch.
func jam(branch: int) -> float:
	_branch_drive[branch] = drive
	var members: Array[Dictionary] = []
	for g in _gears:
		if g.branch == branch:
			members.append(g)
	members.reverse()                                 # the plate end was added last
	var step := 0.06
	for i in members.size():
		var g := members[i]
		var tw := create_tween()
		tw.tween_interval(i * step)
		tw.tween_callback(func():
			g.node.material_override = _red
			if i % 3 == 0:
				Sfx.play_at("tick", g.node.global_position, -2.0))
		# A jolt: kicks back a little, then settles.
		tw.tween_method(func(v: float): g.jolt = v, 0.0, -0.18 * signf(g.ratio), 0.08)
		tw.tween_method(func(v: float): g.jolt = v, -0.18 * signf(g.ratio), 0.0, 0.25)
	# The gear the jam reaches last is still pressed against its (running)
	# driver: once the jam gets there, they start grinding.
	var first: Dictionary = members[members.size() - 1]
	if first.driver >= 0 and _gears[first.driver].branch != branch:
		get_tree().create_timer(members.size() * step, false).timeout.connect(
				func(): _start_grind(first, _gears[first.driver]))
	return members.size() * step + 0.25


## The gears of one branch (for placing effects).
func branch_end(branch: int) -> Vector3:
	var last := Vector3.ZERO
	for g in _gears:
		if g.branch == branch:
			last = g.node.global_position
	return last


func gear_count() -> int:
	return _gears.size()


## How fast gear `i` turns compared with the drive (negative = the other way).
func ratio_of(i: int) -> float:
	return _gears[i].ratio


# ---------------------------------------------------------------- grinding

## Sparks and a light where a stopped gear touches a turning one.
func _start_grind(stuck: Dictionary, driver: Dictionary) -> void:
	# Where the two pitch circles touch, and which way the driver's rim moves
	# there (it turns around its own Z axis, so the rim moves along Z x radius).
	var to_stuck: Vector3 = (stuck.pos - driver.pos).normalized()
	var contact: Vector3 = driver.pos + to_stuck * driver.r
	var local: Vector3 = (driver.orient as Basis).inverse() * to_stuck
	var rim_dir: Vector3 = (driver.orient as Basis) * Vector3(-local.y, local.x, 0.0)

	var sparks := CPUParticles3D.new()
	var streak := BoxMesh.new()
	streak.size = Vector3(0.06, 0.34, 0.06)       # long and thin: a streak of light
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true             # so the colour ramp below shows
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak.material = m
	sparks.mesh = streak
	sparks.amount = 90
	sparks.lifetime = 0.55
	sparks.particle_flag_align_y = true             # each streak points where it flies
	sparks.spread = 22.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 9.0
	sparks.gravity = Vector3(0, -16, 0)
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.3
	var ramp := Gradient.new()                      # white-hot -> orange -> gone
	ramp.set_color(0, Color(1, 0.78, 0.32))
	ramp.set_color(1, Color(0.95, 0.25, 0.0, 0.0))
	ramp.add_point(0.2, Color(1, 0.45, 0.08))
	sparks.color_ramp = ramp
	add_child(sparks)
	sparks.position = contact + (driver.orient as Basis).z * 0.25   # on the front face

	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.6, 0.25)
	glow.omni_range = 6.0
	add_child(glow)
	glow.position = sparks.position + (driver.orient as Basis).z * 0.4

	_grinds.append({"gear": stuck, "sparks": sparks, "glow": glow, "rim_dir": rim_dir,
			"pos": sparks.position, "sound": 0.0})


func _update_grind(delta: float) -> void:
	var moving := running and absf(speed) > 0.03
	for gr in _grinds:
		var sparks: CPUParticles3D = gr.sparks
		sparks.emitting = moving
		# Sparks fly the way the driver's teeth are moving (backwards when it
		# runs backwards), faster when it turns faster.
		sparks.direction = gr.rim_dir * signf(speed)
		sparks.speed_scale = clampf(absf(speed) / 0.4, 0.6, 2.5)
		(gr.glow as OmniLight3D).light_energy = randf_range(1.5, 3.5) if moving else 0.0
		# The stuck gear trembles against the teeth hitting it.
		gr.gear.jolt = randf_range(-0.025, 0.025) if moving else 0.0
		gr.sound -= delta
		if moving and gr.sound <= 0.0:
			gr.sound = 0.16
			Sfx.play_at("grind", global_transform * gr.pos, -8.0)
