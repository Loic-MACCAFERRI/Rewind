extends Node3D
## Photographs the Keeper model (assets/characters/Keeper_rigged.glb) from
## the front, side and back, like the reference sheet, and from three quarters
## next to Tick. Then it puts the Keeper in the clock hall and photographs it
## turning the crank (keeper_crank_*), to check that the arm IK keeps both
## hands on the handle all the way round. Needs a window:
##   Godot --path . res://tests/keeper_shots.tscn -- <output folder>

const KEEPER := preload("res://assets/characters/Keeper_rigged.glb")
const TICK := preload("res://assets/characters/Tick.glb")


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://keeper_shots"
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.1, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.48)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-20), deg_to_rad(200), 0)
	fill.light_energy = 0.4
	add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	add_child(KEEPER.instantiate())
	var tick: Node3D = TICK.instantiate()
	tick.position = Vector3(1.7, 0, 0.6)
	add_child(tick)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	# Orthographic views like the sheet: 4.6 m tall, centred at 2.1 m.
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.6
	for v in [["front", Vector3(0, 2.1, 10)], ["side", Vector3(10, 2.1, 0)], ["back", Vector3(0, 2.1, -10)]]:
		tick.visible = v[0] == "side"
		cam.position = v[1]
		cam.look_at(Vector3(0, 2.1, 0))
		await _shot(out, "keeper_" + v[0])
	tick.visible = true
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40
	cam.position = Vector3(5.5, 3.0, 7.5)
	cam.look_at(Vector3(0.5, 1.8, 0))
	await _shot(out, "keeper_three_quarter")
	cam.position = Vector3(-4.5, 2.6, -6.0)
	cam.look_at(Vector3(0, 1.8, 0))
	await _shot(out, "keeper_back_quarter")
	await _crank_shots(out, cam)
	get_tree().quit()


## The Keeper at the crank, in the real hall, from the side and from behind,
## at four points of the turn (the crank is moved by hand: frame by frame).
func _crank_shots(out: String, cam: Camera3D) -> void:
	for c in get_children():
		if c != cam:
			c.queue_free()
	var hall := ClockHall.new()
	add_child(hall)
	cam.environment = hall.environment
	cam.fov = 50
	hall.gears.speed = 0.0
	for i in 4:
		# The crank gear (radius 1) turns 2.4x as fast as the big gear (2.4)
		# that `drive` measures, so this is a quarter turn of the crank each.
		hall.gears.drive = TAU * i / 4.0 / 2.4
		cam.position = Vector3(10.0, 3.2, -3.4)
		cam.look_at(Vector3(5.6, 2.2, -3.8))
		await _shot(out, "keeper_crank_side_%d" % i)
		cam.position = Vector3(6.6, 4.2, 1.2)
		cam.look_at(Vector3(5.6, 2.2, -4.0))
		await _shot(out, "keeper_crank_back_%d" % i)
		# Close on the hands, from above and to the side, to see the fingers
		# round the bar.
		var bar: Vector3 = hall._handle.global_position + Vector3(0, 0, -0.4)
		cam.position = bar + Vector3(1.3, 0.9, 0.9)
		cam.look_at(bar)
		await _shot(out, "keeper_hands_%d" % i)


func _shot(out: String, shot_name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot_name + ".png"))
