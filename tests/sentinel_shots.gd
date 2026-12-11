extends Node
## Screenshots of The Sundial Sentinel: the dial, the shadow, a charge and a
## flare, the target plate, and the sunset. Needs a window:
##   Godot --path . res://tests/sentinel_shots.tscn -- <output folder>

var _out := "user://sentinel_shots"
var _cam: Camera3D


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	GameState.start_level(31)
	await _wait(30)
	var level := tree.current_scene
	var boss: SundialSentinel = tree.get_first_node_in_group("boss")
	var player := tree.get_first_node_in_group("player") as Player
	await _shot("s1_noon")
	await _wait(200)
	boss._sun = SundialSentinel.Sun.CALM
	boss._timer = 60.0                      # no flares while we look around
	await _shot("s2_start")
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 500
	level.add_child(_cam)
	await _view(Vector3(0, 30, 26), Vector3(0, 0, 0), "s3_overview")
	await _view(Vector3(18, 9, 18), Vector3(0, 8, 0), "s4_column")
	# The target plate and its beam, seen from the dial.
	while boss._target < 0:
		await _wait(5)
	var plate := boss._plates[boss._target].global_position
	await _view(plate * Vector3(0.35, 0, 0.35) + Vector3(0, 7, 0), plate + Vector3(0, 2, 0), "s5_target")
	# Charge, then flare, with Tick hiding in the shadow.
	_unpause(level)
	_cam.current = false
	boss._sun = SundialSentinel.Sun.CALM
	boss._timer = 0.01
	var started := Time.get_ticks_msec()
	var charge_shot := false
	while boss._sun != SundialSentinel.Sun.FLARE or Time.get_ticks_msec() - started < 0:
		_follow_shadow(boss, player)
		await get_tree().physics_frame
		if not charge_shot and Time.get_ticks_msec() - started > 800:
			charge_shot = true
			await _shot("s6_charge")
	for i in 4:
		_follow_shadow(boss, player)
		await get_tree().physics_frame
	await _shot("s7_flare")
	# Up on the rim.
	await _wait(30)
	boss._sun = SundialSentinel.Sun.CALM
	boss._timer = 60.0
	_cam.current = true
	await _view(Vector3(9, 7, 13), Vector3(-6, 3, -10), "s8_rim")
	# A hit: the arena shakes and cracks open towards the plate.
	_unpause(level)
	boss._target = 4
	player.teleport(Transform3D(Basis(), boss._plates[4].global_position + Vector3(0, 0.1, 0)))
	await get_tree().physics_frame
	boss._hit(player)
	_cam.global_position = Vector3(-6, 14, 16)
	_cam.look_at(Vector3(4, 2, 2))
	await _wait(50)
	await _shot("s8b_cracked")
	# Tick picks himself up: close-ups from the side, at moments of the move.
	while not player.animator.is_recovering():
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec() / 1000.0
	for t in [0.15, 0.6, 1.0, 1.3, 1.65, 2.35, 3.0]:
		while Time.get_ticks_msec() / 1000.0 - t0 < t:
			await get_tree().process_frame
		var side := player.body_pivot.global_basis.x
		var at := player.global_position + Vector3(0, 0.6, 0)
		_cam.global_position = at + side * 2.6 + player.body_pivot.global_basis.z * 1.2 + Vector3(0, 0.5, 0)
		_cam.look_at(at)
		await _shot("s8c_getup_%.2f" % t)
	# The defeat: the column cracks, breaks apart and crumbles, and the sun sets.
	_unpause(level)
	_cam.global_position = Vector3(0, 12, 22)
	_cam.look_at(Vector3(0, 5, 0))
	player.teleport(Transform3D(Basis(), Vector3(0, 0.1, 9)))
	boss._defeat()
	for t in [0.8, 1.6, 2.0, 2.5, 3.2, 4.5]:
		await _wait_until(t)
		await _shot("s9_defeat_%.1f" % t)
	tree.quit()


## Keep Tick 6 m out along the shadow (it moves as the sun goes round).
func _follow_shadow(boss: SundialSentinel, player: Player) -> void:
	var d := boss.shadow_dir()
	player.teleport(Transform3D(Basis.looking_at(-Vector3(d.x, 0, d.y)), Vector3(d.x, 0, d.y) * 6.0 + Vector3(0, 0.1, 0)))


var _t0 := -1.0
func _wait_until(t: float) -> void:
	if _t0 < 0.0:
		_t0 = Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - _t0 < t:
		await get_tree().process_frame


func _view(from: Vector3, at: Vector3, shot_name: String) -> void:
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true
	await _wait(8)
	await _shot(shot_name)


## Wait `frames` sixtieths of a second (real time, since the frame rate isn't capped).
func _wait(frames: int) -> void:
	await get_tree().create_timer(frames / 60.0).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


## If the window lost focus or got a stray key, the pause menu may be open.
func _unpause(level: Node) -> void:
	for ui in level.find_children("*", "CanvasLayer", false, false):
		if ui.get("_pause"):
			ui._resume()
	get_tree().paused = false
