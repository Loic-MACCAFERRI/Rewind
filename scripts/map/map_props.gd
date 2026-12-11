class_name MapProps
## Builds the world map's decorations out of Godot's primitive meshes (boxes,
## cylinders, spheres, prisms, tori). No model files: every prop is a handful
## of shapes put together in code, the same way the levels are built from
## blocks. Each function returns a Node3D you can position and add to the map.
##
## Moving props (gears, clock hands, bobbing rocks) use MapMotion, a tiny
## script that spins and/or bobs its node.

const GRID_SHADER := preload("res://shaders/grid.gdshader")


# ------------------------------------------------------------- materials

static func mat(color: Color, glow := 0.0, metal := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


## The same world-space grid the levels use, in any colour.
static func grid_mat(base: Color, line: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GRID_SHADER
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("line_color", line)
	m.set_shader_parameter("grid_size", 1.0)
	m.set_shader_parameter("line_width", 0.025)
	m.set_shader_parameter("roughness_value", 0.85)
	m.set_shader_parameter("emission_color", Color.BLACK)
	return m


# ------------------------------------------------------------- shapes

static func box(size: Vector3, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _inst(mesh, m, pos)


static func cyl(radius: float, height: float, m: Material, pos := Vector3.ZERO,
		top := -1.0, sides := 32) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _inst(mesh, m, pos)


static func ball(radius: float, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return _inst(mesh, m, pos)


static func ring(radius: float, thickness: float, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius
	mesh.rings = 48
	mesh.ring_segments = 8
	return _inst(mesh, m, pos)


static func _inst(mesh: Mesh, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	return mi


static func motion(spin_axis := Vector3.ZERO, spin_speed := 0.0, bob := 0.0, bob_speed := 1.0) -> MapMotion:
	var n := MapMotion.new()
	n.spin_axis = spin_axis
	n.spin_speed = spin_speed
	n.bob = bob
	n.bob_speed = bob_speed
	n.phase = randf() * TAU
	return n


# ------------------------------------------------------------- props

## A clock face looking towards +Z (the camera), with 12 marks and two hands.
## `speed` turns the minute hand (radians per second); the hour hand follows
## at 1/12 of that, like a real clock.
static func clock(radius: float, face: Material, rim: Material, hands: Material, speed := 0.6) -> Node3D:
	var root := Node3D.new()
	var disc := cyl(radius, 0.12, face)
	disc.rotation.x = PI / 2
	root.add_child(disc)
	var edge := ring(radius + 0.06, 0.14, rim)
	edge.rotation.x = PI / 2
	root.add_child(edge)
	for k in 12:
		var a := k * TAU / 12.0
		var long := k % 3 == 0
		var mark := box(Vector3(0.05, 0.22 if long else 0.12, 0.04) * radius, hands)
		mark.position = Vector3(sin(a), cos(a), 0.0) * radius * 0.8 + Vector3(0, 0, 0.07)
		mark.rotation.z = -a
		root.add_child(mark)
	for h in 2:
		var pivot := motion(Vector3.BACK, -speed / (12.0 if h == 0 else 1.0))
		pivot.phase = 0.0
		pivot.rotation.z = -1.1 if h == 0 else -4.2
		pivot.position.z = 0.09 + h * 0.03
		var length := radius * (0.48 if h == 0 else 0.72)
		var hand := box(Vector3(0.07 * radius, length, 0.03), hands, Vector3(0, length * 0.4, 0))
		pivot.add_child(hand)
		root.add_child(pivot)
	root.add_child(ball(0.07 * radius, hands, Vector3(0, 0, 0.13)))
	return root


## A cog wheel lying in the XY plane, turning around Z.
static func gear(radius: float, teeth: int, thick: float, m: Material, speed := 0.4) -> MapMotion:
	var g := motion(Vector3.BACK, speed)
	g.phase = 0.0
	var body := cyl(radius, thick, m, Vector3.ZERO, -1.0, teeth * 2)
	body.rotation.x = PI / 2
	g.add_child(body)
	for k in teeth:
		var a := k * TAU / teeth
		var t := box(Vector3(radius * 0.32, radius * 0.3, thick), m)
		t.position = Vector3(sin(a), cos(a), 0.0) * (radius + radius * 0.1)
		t.rotation.z = -a
		g.add_child(t)
	return g


## A clock tower: a stone column, a clock on its front, and a pointed roof.
static func tower(width: float, height: float, stone: Material, roof: Material, face: Material, metal: Material) -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(width, height, width), stone, Vector3(0, height / 2, 0)))
	root.add_child(box(Vector3(width + 0.4, 0.4, width + 0.4), stone, Vector3(0, height, 0)))
	var top := PrismMesh.new()
	top.size = Vector3(width + 0.2, width * 0.9, width + 0.2)
	var r := _inst(top, roof, Vector3(0, height + 0.2 + width * 0.45, 0))
	root.add_child(r)
	var c := clock(width * 0.38, face, metal, metal, 0.5)
	c.position = Vector3(0, height - width * 0.55, width / 2 + 0.02)
	root.add_child(c)
	return root


## A sundial: a round slab with hour marks and a slanted triangular blade.
static func sundial(radius: float, stone: Material, blade: Material) -> Node3D:
	var root := Node3D.new()
	root.add_child(cyl(radius, 0.5, stone, Vector3(0, 0.25, 0)))
	root.add_child(cyl(radius * 0.92, 0.06, stone, Vector3(0, 0.52, 0)))
	for k in 12:
		var a := PI * 0.5 + k * PI / 11.0      # marks on the half facing the camera
		var mark := box(Vector3(0.08, 0.05, radius * 0.18), blade)
		mark.position = Vector3(cos(a) * radius * 0.78, 0.56, sin(a) * radius * 0.78)
		mark.rotation.y = -a + PI / 2
		root.add_child(mark)
	var prism := PrismMesh.new()
	prism.left_to_right = 0.0          # a right triangle: the blade's slope
	prism.size = Vector3(radius * 0.85, radius * 0.7, 0.12)
	var g := _inst(prism, blade, Vector3(-radius * 0.02, 0.55 + radius * 0.35, 0))
	g.rotation.y = -0.5
	root.add_child(g)
	return root


## An hourglass: two glass cones point to point, sand in the bottom half.
static func hourglass(height: float, frame: Material, glass: Material, sand: Material) -> Node3D:
	var root := Node3D.new()
	var h := height * 0.5
	var r := height * 0.3
	root.add_child(cyl(r + 0.12, 0.14, frame, Vector3(0, 0.07, 0)))
	root.add_child(cyl(r + 0.12, 0.14, frame, Vector3(0, height - 0.07, 0)))
	root.add_child(cyl(r, h - 0.14, glass, Vector3(0, h * 1.5 - 0.07, 0), 0.0)) # top: wide end up
	root.add_child(cyl(0.02, h - 0.14, glass, Vector3(0, h * 0.5 + 0.07, 0), r))  # bottom: wide end down
	root.add_child(cyl(r * 0.85, h * 0.4, sand, Vector3(0, 0.14 + h * 0.2, 0), r * 0.45))
	root.add_child(cyl(0.02, h * 0.3, sand, Vector3(0, h * 1.32, 0), r * 0.5))
	for k in 3:
		var a := k * TAU / 3.0 + 0.4
		root.add_child(box(Vector3(0.08, height, 0.08), frame, Vector3(cos(a) * (r + 0.05), h, sin(a) * (r + 0.05))))
	return root


## A lamp post with a glowing bulb and a small real light.
static func lamp(height: float, post: Material, color: Color) -> Node3D:
	var root := Node3D.new()
	root.add_child(cyl(0.18, 0.2, post, Vector3(0, 0.1, 0)))
	root.add_child(cyl(0.06, height, post, Vector3(0, height / 2, 0)))
	root.add_child(ball(0.22, mat(color, 4.0), Vector3(0, height + 0.12, 0)))
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.6
	light.omni_range = 4.5
	light.position = Vector3(0, height + 0.1, 0)
	root.add_child(light)
	return root


## A padlock, for locked level spots.
static func padlock(m: Material) -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(0.6, 0.48, 0.24), m, Vector3(0, 0.24, 0)))
	var shackle := ring(0.22, 0.07, m, Vector3(0, 0.5, 0))
	shackle.rotation.x = PI / 2
	root.add_child(shackle)
	return root


## A moon with a few shallow craters.
static func moon(radius: float) -> Node3D:
	var root := Node3D.new()
	var surface := mat(Color(0.9, 0.88, 1.0), 1.6)
	surface.disable_fog = true
	root.add_child(ball(radius, surface))
	var crater := mat(Color(0.7, 0.68, 0.86), 1.0)
	crater.disable_fog = true
	for c in [Vector3(-0.3, 0.35, 0.82), Vector3(0.38, -0.12, 0.88), Vector3(-0.05, -0.5, 0.82)]:
		root.add_child(ball(radius * 0.2, crater, (c as Vector3).normalized() * radius * 0.9))
	return root


## Many small glowing dots in a box-shaped volume, drawn with one MultiMesh
## (one draw call for all of them, instead of one node per star).
static func stars(count: int, area: AABB, color: Color, seed_value: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	mesh.radial_segments = 6
	mesh.rings = 3
	var m := mat(color, 3.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	mesh.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for k in count:
		var p := area.position + Vector3(rng.randf(), rng.randf(), rng.randf()) * area.size
		var s := rng.randf_range(0.5, 1.6)
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * s), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
