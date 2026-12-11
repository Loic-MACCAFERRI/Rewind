extends SceneTree
## Builds the Keeper of Dawn's 3D model from code and saves it as
## assets/characters/Keeper.glb (a normal glTF file: it opens in Blender too).
## It follows the reference sheet (reference/keeper_reference.png): every size
## below is in metres, read off that sheet.
##
## Run it again after changing anything here:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tools/build_keeper.gd
##
## The model faces +Z (like Tick). It stands with its feet at y = 0.
## Parts you can animate from code have their pivot at their joint:
##   ArmL / ArmR        shoulders. At rest the arms hang down (-Y), a little out.
##     ForearmL / ForearmR   the inner forearm: slide it along Y to make the arm
##                           longer or shorter (it telescopes)
##       HandL / HandR       the hand, at the end of the forearm
##   ChestGear          the gear behind the chest window: spin it about its Z axis
##   Pendulum           on the back: swing it about its Z axis
##   Head               the head, hood, eye and crest turn together
##
## Look: low-poly and flat-shaded, like the rest of the game. Round parts have
## 8 sides. Colours only, no textures: each part gets one of the materials
## below (their names are kept in the .glb).
##
## How the flat shading works: a mesh is "smooth" when neighbouring triangles
## share their vertices (and so their normals). _flat() splits every triangle
## off with its own three vertices (deindex) and gives each the normal of its
## own face, so every face is lit evenly: the faceted, papercraft look.
## (SurfaceTool.generate_normals() would average the normals of corners that
## sit at the same spot, which is smooth again: so we work them out ourselves.)

const OUT := "res://assets/characters/Keeper.glb"
const SIDES := 8

# The robe is an 8-sided cone cut short. These are its corner radii; the flat
# faces sit a little closer in (the "apothem", radius * cos(22.5 deg)).
const ROBE_BOTTOM := 1.0
const ROBE_TOP := 0.4
const ROBE_HEIGHT := 2.3
const APOTHEM := 0.9238795    # cos(22.5 deg)

var bronze: StandardMaterial3D
var dark_bronze: StandardMaterial3D
var brass: StandardMaterial3D
var shadow: StandardMaterial3D
var eye: StandardMaterial3D
var dawn: StandardMaterial3D


func _initialize() -> void:
	_make_materials()
	var root := Node3D.new()
	root.name = "Keeper"
	_build_robe(root)
	_build_mantle(root)
	_build_head(root)
	for side in [1, -1]:
		_build_arm(root, side)
	_build_pendulum(root)
	# Every node must be "owned" by the root to be saved with it.
	for n in root.find_children("*", "", true, false):
		n.owner = root
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(OUT))
	print("Keeper model: ", "saved " + OUT if err == OK else "FAILED (%d)" % err)
	root.free()
	quit(0 if err == OK else 1)


# ================================================================= materials

func _make_materials() -> void:
	bronze = _mat("Bronze", Color(0.52, 0.39, 0.28), 0.5, 0.45)
	dark_bronze = _mat("DarkBronze", Color(0.36, 0.27, 0.2), 0.5, 0.5)
	brass = _mat("Brass", Color(0.75, 0.56, 0.3), 0.6, 0.35)
	shadow = _mat("Shadow", Color(0.23, 0.16, 0.11), 0.2, 0.8)
	eye = _mat("Eye", Color(1.0, 0.8, 0.35), 0.0, 0.4)
	eye.emission_enabled = true
	eye.emission = Color(1.0, 0.8, 0.35)
	eye.emission_energy_multiplier = 4.0
	dawn = _mat("DawnGlow", Color(1.0, 0.8, 0.55), 0.0, 0.5)
	dawn.emission_enabled = true
	dawn.emission = Color(1.0, 0.8, 0.55)
	dawn.emission_energy_multiplier = 0.6     # more and the glow washes it out to white


func _mat(mat_name: String, colour: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = mat_name
	m.albedo_color = colour
	m.metallic = metal
	m.roughness = rough
	return m


# ================================================================= the parts

## The robe: the 8-sided cone, with a flat face to the front. A brass hem with
## 12 hour notches at the bottom, a brass belt, and the chest window.
func _build_robe(root: Node3D) -> void:
	_add(root, "Robe", _frustum(ROBE_BOTTOM, ROBE_TOP, 0.0, ROBE_HEIGHT), bronze)
	_add(root, "Hem", _frustum(_r(0.0) + 0.03, _r(0.2) + 0.03, 0.0, 0.2), brass)
	_add(root, "Belt", _frustum(_r(1.3) + 0.025, _r(1.38) + 0.025, 1.3, 1.38), brass)
	# The 12 hour notches: dark slots around the hem, one every 30 degrees,
	# the 12 o'clock one (front) taller.
	var notches := SurfaceTool.new()
	notches.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 12:
		var a := k * TAU / 12.0
		var dir := Vector3(sin(a), 0.0, cos(a))
		var h := 0.15 if k == 0 else 0.09
		var y := 0.03 + h / 2.0
		var at := dir * (_face_distance(a, _r(y) + 0.03) + 0.005) + Vector3.UP * y
		_box_into(notches, Vector3(0.05, h, 0.04), Transform3D(Basis(Vector3.UP, a), at))
	_add(root, "HourNotches", _flat_st(notches), shadow)

	# The chest window, on the front face at 1.85 m: a brass rim, a dark inside,
	# and a glowing gear (ChestGear) that turns.
	var y := 1.85
	var slope := atan((ROBE_BOTTOM - ROBE_TOP) * APOTHEM / ROBE_HEIGHT)   # the face leans back
	var window := Node3D.new()
	window.name = "ChestWindow"
	window.position = Vector3(0, y, _r(y) * APOTHEM)
	window.rotation.x = -slope
	root.add_child(window)
	var rim := _add(window, "Rim", _cyl(0.24, 0.24, 0.08, 16), brass)
	rim.rotation.x = PI / 2.0
	var hole := _add(window, "Inside", _cyl(0.19, 0.19, 0.09, 16), shadow)
	hole.rotation.x = PI / 2.0
	hole.position.z = 0.005
	var gear := Node3D.new()
	gear.name = "ChestGear"
	gear.position.z = 0.05
	window.add_child(gear)
	_add(gear, "Teeth", _gear(0.15, 0.78, 10, 0.03), dawn)
	var hub := _add(gear, "Hub", _cyl(0.045, 0.045, 0.05, SIDES), brass)
	hub.rotation.x = PI / 2.0


## The shoulder yoke (the mantle): a six-sided slab, wider than the robe's
## top, with a brass trim, and the neck above it.
func _build_mantle(root: Node3D) -> void:
	var outline := PackedVector2Array([Vector2(-0.65, 2.25), Vector2(0.65, 2.25), Vector2(0.62, 2.62),
			Vector2(0.3, 2.72), Vector2(-0.3, 2.72), Vector2(-0.62, 2.62)])
	_add(root, "Mantle", _extrude(outline, 0.6), bronze)
	_add(root, "MantleTrim", _box(Vector3(1.32, 0.05, 0.62)), brass).position.y = 2.29
	_add(root, "Neck", _cyl(0.12, 0.12, 0.16, SIDES), dark_bronze).position.y = 2.77


## The head (pivot at the neck): a round bronze head, a dark face plate with
## the gold eye, the pointed hood with its brass brim, and the dawn crest
## (a glowing half-sun) behind.
func _build_head(root: Node3D) -> void:
	var head := Node3D.new()
	head.name = "Head"
	head.position.y = 2.8
	root.add_child(head)
	_add(head, "Skull", _sphere(0.42, SIDES, 6), bronze).position.y = 0.22
	var face := _add(head, "FacePlate", _cyl(0.29, 0.29, 0.1, SIDES * 2), shadow)
	face.rotation.x = PI / 2.0
	face.scale = Vector3(1.0, 1.0, 0.86)        # a little wider than tall (Z is "up" before the turn)
	face.position = Vector3(0, 0.18, 0.34)
	var lens := _add(head, "Eye", _cyl(0.11, 0.11, 0.06, SIDES * 2), eye)
	lens.rotation.x = PI / 2.0
	lens.position = Vector3(0, 0.2, 0.4)
	var hood := _add(head, "Hood", _cyl(0.0, 0.6, 0.86, SIDES), dark_bronze)
	hood.position.y = 0.36 + 0.43
	hood.rotation.y = PI / SIDES                 # a flat face to the front, like the robe
	var brim := _add(head, "HoodBrim", _frustum(0.64, 0.62, 0.0, 0.06), brass)
	brim.position.y = 0.33

	# The crest: a half-sun disc with nine rays, standing behind the hood.
	var crest := Node3D.new()
	crest.name = "Crest"
	crest.position = Vector3(0, 0.52, -0.42)
	head.add_child(crest)
	var sun := PackedVector2Array()
	for i in 25:
		var a := PI * i / 24.0
		sun.append(Vector2(cos(a), sin(a)) * 0.6)
	_add(crest, "Sun", _extrude(sun, 0.06), dawn)
	var rays := SurfaceTool.new()
	rays.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a := PI * (i + 0.5) / 9.0
		var tri := PackedVector2Array([Vector2(cos(a - 0.09), sin(a - 0.09)) * 0.57,
				Vector2(cos(a), sin(a)) * 0.87, Vector2(cos(a + 0.09), sin(a + 0.09)) * 0.57])
		_extrude_into(rays, tri, 0.04)
	_add(crest, "Rays", _flat_st(rays), dawn)


## One arm. `side` 1 = its left (+X: the model faces +Z), -1 = its right.
## Pivot at the shoulder; the arm hangs down -Y. The forearm is two sleeves:
## the outer one is fixed, the inner one (ForearmL/R) slides out of it.
func _build_arm(root: Node3D, side: int) -> void:
	var tag := "L" if side == 1 else "R"
	var arm := Node3D.new()
	arm.name = "Arm" + tag
	arm.position = Vector3(0.65 * side, 2.45, 0.0)
	arm.rotation.z = 0.1 * side                 # hangs a little away from the robe
	root.add_child(arm)
	_add(arm, "Shoulder" + tag, _sphere(0.14, SIDES, 4), brass)
	_add(arm, "UpperArm" + tag, _cyl(0.1, 0.09, 0.8, SIDES), bronze).position.y = -0.42
	_add(arm, "Elbow" + tag, _sphere(0.11, SIDES, 4), brass).position.y = -0.85
	_add(arm, "Sleeve" + tag, _cyl(0.085, 0.085, 0.4, SIDES), bronze).position.y = -1.08
	var fore := Node3D.new()
	fore.name = "Forearm" + tag
	fore.position.y = -0.9
	arm.add_child(fore)
	_add(fore, "Inner" + tag, _cyl(0.065, 0.065, 0.5, SIDES), dark_bronze).position.y = -0.38
	var hand := Node3D.new()
	hand.name = "Hand" + tag
	hand.position.y = -0.66
	fore.add_child(hand)
	_add(hand, "Palm" + tag, _sphere(0.085, SIDES, 4), brass)
	for f in [-1, 0, 1]:
		var finger := _add(hand, "Finger%s%d" % [tag, f + 2], _box(Vector3(0.035, 0.2, 0.035)), brass)
		finger.position = Vector3(f * 0.05, -0.13, 0.02)
		finger.rotation.z = f * 0.18


## The back: a dark slot in the robe's back face, framed in brass, with the
## pendulum hanging inside it (pivot at the top).
func _build_pendulum(root: Node3D) -> void:
	var slope := atan((ROBE_BOTTOM - ROBE_TOP) * APOTHEM / ROBE_HEIGHT)
	var slot := Node3D.new()
	slot.name = "PendulumSlot"
	slot.position = Vector3(0, 1.2, -_r(1.2) * APOTHEM)
	slot.rotation.x = slope                       # leans with the back face
	root.add_child(slot)
	_add(slot, "Frame", _box(Vector3(0.38, 1.64, 0.05)), brass)
	_add(slot, "Opening", _box(Vector3(0.3, 1.56, 0.06)), shadow).position.z = -0.01
	var pendulum := Node3D.new()
	pendulum.name = "Pendulum"
	pendulum.position = Vector3(0, 0.72, -0.06)
	slot.add_child(pendulum)
	_add(pendulum, "Rod", _box(Vector3(0.03, 1.1, 0.02)), brass).position.y = -0.55
	var bob := _add(pendulum, "Bob", _cyl(0.12, 0.12, 0.04, SIDES * 2), brass)
	bob.rotation.x = PI / 2.0
	bob.position.y = -1.2


# ================================================================= shapes

## The robe's corner radius at height y.
func _r(y: float) -> float:
	return lerpf(ROBE_BOTTOM, ROBE_TOP, y / ROBE_HEIGHT)


## How far out the robe's surface is in direction `angle` (0 = front), for a
## corner radius `r`: the faces are flat, so between two face centres it
## bulges out towards the corners.
func _face_distance(angle: float, r: float) -> float:
	var step := TAU / SIDES
	var off := fposmod(angle + step / 2.0, step) - step / 2.0   # angle from the nearest face centre
	return r * APOTHEM / cos(off)


## An 8-sided cone cut short, from y0 (radius r0) to y1 (radius r1), turned so
## a flat face looks forward (+Z).
func _frustum(r0: float, r1: float, y0: float, y1: float) -> ArrayMesh:
	var m := _cyl(r1, r0, y1 - y0, SIDES)
	var st := SurfaceTool.new()
	st.append_from(m, 0, Transform3D(Basis(Vector3.UP, PI / SIDES), Vector3(0, (y0 + y1) / 2.0, 0)))
	return _flat_st(st)


func _cyl(top: float, bottom: float, height: float, sides: int) -> ArrayMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return _flat(c)


func _sphere(r: float, sides: int, rings: int) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = sides
	s.rings = rings
	return _flat(s)


func _box(size: Vector3) -> ArrayMesh:
	var b := BoxMesh.new()
	b.size = size
	return _flat(b)


func _box_into(st: SurfaceTool, size: Vector3, xf: Transform3D) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, xf)


## A gear: `teeth` teeth around radius r (the gaps go down to r * inner),
## extruded `depth` thick along Z.
func _gear(r: float, inner: float, teeth: int, depth: float) -> ArrayMesh:
	var outline := PackedVector2Array()
	for i in teeth * 4:
		var a := TAU * i / (teeth * 4)
		var on_tooth := (i % 4) < 2
		outline.append(Vector2(cos(a), sin(a)) * (r if on_tooth else r * inner))
	return _extrude(outline, depth)


## Extrude a flat outline (in the XY plane) `depth` thick along Z, centred.
func _extrude(outline: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude_into(st, outline, depth)
	return _flat_st(st)


func _extrude_into(st: SurfaceTool, outline: PackedVector2Array, depth: float) -> void:
	var z := depth / 2.0
	var tris := Geometry2D.triangulate_polygon(outline)
	for i in range(0, tris.size(), 3):
		var a := outline[tris[i]]
		var b := outline[tris[i + 1]]
		var c := outline[tris[i + 2]]
		_tri(st, Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3.BACK)
		_tri(st, Vector3(a.x, a.y, -z), Vector3(b.x, b.y, -z), Vector3(c.x, c.y, -z), Vector3.FORWARD)
	var centre := Vector2.ZERO
	for p in outline:
		centre += p
	centre /= outline.size()
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		var mid := (p + q) / 2.0 - centre
		var out := Vector3(q.y - p.y, p.x - q.x, 0.0)            # perpendicular to the edge...
		if out.dot(Vector3(mid.x, mid.y, 0.0)) < 0.0:            # ...pointing away from the middle
			out = -out
		_tri(st, Vector3(p.x, p.y, z), Vector3(q.x, q.y, z), Vector3(q.x, q.y, -z), out)
		_tri(st, Vector3(p.x, p.y, z), Vector3(q.x, q.y, -z), Vector3(p.x, p.y, -z), out)


## Add one triangle facing `outward`. Godot draws a triangle's front when its
## corners go clockwise as you look at it; for that, (b-a) x (c-a) must point
## AWAY from you, so we swap two corners when it points outward.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Faceted shading for a primitive mesh (see the comment at the top).
func _flat(m: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	return _flat_st(st)


func _flat_st(st: SurfaceTool) -> ArrayMesh:
	st.deindex()
	var arrays := st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in range(0, verts.size(), 3):
		var a := verts[i]
		# Front faces go clockwise (see _tri), so this cross product points out.
		var n := (verts[i + 2] - a).cross(verts[i + 1] - a).normalized()
		normals[i] = n
		normals[i + 1] = n
		normals[i + 2] = n
	var clean := []
	clean.resize(Mesh.ARRAY_MAX)
	clean[Mesh.ARRAY_VERTEX] = verts
	clean[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, clean)
	return mesh


## A MeshInstance3D named `part_name` under `parent`, with `mat` on its mesh.
func _add(parent: Node3D, part_name: String, mesh: ArrayMesh, mat: Material) -> MeshInstance3D:
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	parent.add_child(mi)
	return mi
