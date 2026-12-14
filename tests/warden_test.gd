extends Node
## Test for The Night Warden (World 3's boss, scripts/bosses/night_warden.gd):
##   - it's in the game as World 3's last level, with a boss bar of 3
##   - Tick starts hidden behind a pillar
##   - the beam: a point in it is seen, behind a pillar it isn't, unless Tick
##     carries a crystal (then he shines)
##   - standing in the beam fills the spotted meter and gets Tick caught
##   - picking up the glowing crystal, and rewinding to before it
##   - a crystal brought to its feet is swallowed (no hit); rewinding to before
##     that tears the light out: a hit. Waiting too long, the light goes back
##     into its crystal instead
##   - three hits: the beam speeds up, then two beams, then the defeat opens
##     the exit
##   - its introduction cutscene plays and hands the fight over
##   - the level editor stays open for players who had already opened it
##   Godot --headless --path . res://tests/warden_test.tscn

var _fails := 0
const WARDEN := 32          ## its index in GameState.LEVELS


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false   # no level cutscenes: levels start straight away
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()             # keeps this test alive across scene changes
	tree.root.add_child(dummy)
	tree.current_scene = dummy

	# --- In the game ---
	_check("it's a boss", GameState.is_boss(WARDEN))
	_check("in World 3", GameState.world_of(WARDEN) == 2)
	var order := GameState.play_order
	var before := order[order.find(WARDEN) - 1]
	_check("played right after 3-5", GameState.LEVELS[before].name == "Last Second", GameState.LEVELS[before].name)
	_check("then World 4", GameState.world_of(order[order.find(WARDEN) + 1]) == 3)

	# --- The fight ---
	GameState.start_level(WARDEN)
	var boss: NightWarden = null
	var player: Player = null
	var until := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until:
		await tree.process_frame
		boss = tree.get_first_node_in_group("boss") as NightWarden
		player = tree.get_first_node_in_group("player") as Player
		if boss and player and player.is_on_floor():
			break
	_check("the level starts with the Warden", boss != null and player != null)
	if boss == null or player == null:
		_finish()
		return
	_check("three hits", boss.hits_left() == 3)
	_check("Tick starts hidden", not boss.in_beam(player.global_position + Vector3(0, 0.9, 0)))

	# Hold the beam still to look at it: pointing at the +X side.
	boss.calm = true
	boss._angle = 0.0
	boss._aim()
	await _frames(3)
	var open_spot := Vector3(9.0, 0.9, 0.0) + boss.global_position     # out in the beam
	_check("a spot in the beam is seen", boss.in_beam(open_spot))
	var pillar_a := TAU * 0.5 / 6.0                                   # the pillar at 30 degrees
	boss._angle = pillar_a
	boss._aim()
	await _frames(3)
	var behind := Vector3(cos(pillar_a), 0, sin(pillar_a)) * 10.0 + Vector3(0, 0.9, 0) + boss.global_position
	_check("behind a pillar is hidden", not boss.in_beam(behind))
	_check("unless Tick shines (carrying a crystal)", boss.in_beam(behind, true))
	_check("at the Warden's feet is dark", not boss.in_beam(boss.global_position + Vector3(2.4, 0.9, 0)))

	# Caught: stand in the beam (held still on Tick) for longer than SEEN_TIME.
	boss.calm = false
	boss._timer = 999.0                      # the beam doesn't turn yet
	boss._angle = 0.0
	boss._aim()
	player.teleport(Transform3D(Basis(), Vector3(9.0, 0.2, 0.0) + boss.global_position))
	var caught := false
	for i in 90:
		await tree.physics_frame
		caught = caught or player.dead
	_check("standing in the beam gets Tick caught", caught)
	# Undo it with a rewind, as a player would.
	Input.action_press("rewind")
	for i in 60:
		await tree.physics_frame
	Input.action_release("rewind")
	await _frames(10)
	_check("rewound, Tick is back", not player.dead)
	_check("and no longer spotted", boss.spotted < 0.5, "%.2f" % boss.spotted)

	# --- Crystals ---
	boss._timer = 0.0
	await _frames(5)
	_check("a crystal glows", boss.target() >= 0)
	var k := boss.target()
	# Point the beam away so nothing interrupts.
	boss._timer = 999.0
	boss._angle = atan2(boss.crystal_position(k).z, boss.crystal_position(k).x) + PI
	boss._aim()
	player.teleport(Transform3D(Basis(), boss.crystal_position(k) + Vector3(0.8, 0.2, 0)))
	await _frames(10)
	_check("walking into it picks it up", boss.carrying() == k)
	var snapshot := {"angle": boss._angle, "dir": 1.0, "carry": -1}
	boss._rewind_apply(snapshot)
	_check("rewinding to before puts it back", boss.carrying() == -1 and boss._crystals[k].visible)
	boss._rewind_apply({"angle": boss._angle, "dir": 1.0, "carry": k})
	_check("and forward again gives it back", boss.carrying() == k)

	# Deliver: it swallows the light. Rewind: hit 1.
	var lefts: Array[int] = []
	boss.health_changed.connect(func(left: int, _m: int): lefts.append(left))
	player.teleport(Transform3D(Basis(), boss.global_position + Vector3(0, 0.2, 2.4)))
	await _frames(5)
	_check("at its feet, it swallows the light (no hit)", boss.hits == 0 and boss._swallowed == k
			and boss.carrying() == -1 and not boss._crystals[k].visible)
	var view := player.get_viewport().get_camera_3d()
	_check("the swallow takes the camera and Tick's controls", view != player.camera and player.locked
			and boss._swallowing)
	_check("the crystal flies up towards the lantern", is_instance_valid(boss._flying_light)
			and boss._flying_light.global_position.y > player.global_position.y + 2.0)
	await _wait(NightWarden.SWALLOW_TIME + 0.15)
	_check("after half a second, the camera and controls are back", not boss._swallowing
			and player.get_viewport().get_camera_3d() == player.camera and not player.locked)
	_check("the full time to rewind is still left", boss._gorge > NightWarden.GORGE_TIME - 0.3,
			"%.2f s" % boss._gorge)
	_check("its beam turns sunset orange", boss._lights[0].light_color.r > boss._lights[0].light_color.b)
	await _rewind_until(func(): return boss.hits == 1)
	_check("rewinding to before the swallow tears it out: a hit", boss.hits == 1 and lefts == [2], str(lefts))
	_check("the crystal is spent", not boss._crystals[k].visible and boss.carrying() == -1)
	_check("phase 2 turns faster", NightWarden.PHASES[1].turn > NightWarden.PHASES[0].turn)
	await _wait(1.5)
	_check("a new crystal glows", boss.target() >= 0 and boss.target() != k)

	# Hits 2 and 3, straight from the crystal to the feet.
	for n in 2:
		while boss.target() < 0:
			await _frames(5)
		var c := boss.target()
		boss._timer = 999.0
		# Sideways to the crystal: in phase 3 the second beam points the
		# opposite way, so "away" would be right at it.
		boss._angle = atan2(boss.crystal_position(c).z, boss.crystal_position(c).x) + PI / 2.0
		boss._aim()
		player.teleport(Transform3D(Basis(), boss.crystal_position(c) + Vector3(0, 0.2, 0.8)))
		await _frames(8)
		player.teleport(Transform3D(Basis(), boss.global_position + Vector3(0, 0.2, 2.4)))
		await _frames(5)
		if n == 0:
			# Too slow: the light goes back into its crystal, ready to carry again.
			await _wait(NightWarden.SWALLOW_TIME + NightWarden.GORGE_TIME + 0.3)
			_check("waiting too long, the light seeps back into its crystal", boss._swallowed == -1
					and boss.hits == 1 and boss.target() == c and boss._crystals[c].visible)
			player.teleport(Transform3D(Basis(), boss.crystal_position(c) + Vector3(0, 0.2, 0.8)))
			await _frames(8)
			player.teleport(Transform3D(Basis(), boss.global_position + Vector3(0, 0.2, 2.4)))
			await _frames(5)
		await _rewind_until(func(): return boss.hits == n + 2)
		_check("hit %d by rewinding" % (n + 2), boss.hits == n + 2)
		# Wait for the next crystal in the dark at its feet.
		player.teleport(Transform3D(Basis(), boss.global_position + Vector3(0, 0.2, 2.4)))
		if n == 0:
			_check("phase 3 has two beams", boss._beam_count() == 2 and boss._beams[1].visible)
	_check("three crystals beat it", boss.is_defeated and boss.hits_left() == 0)
	var g := boss.get_node(boss.goal) as Area3D
	until = Time.get_ticks_msec() + 12000
	while not boss.is_finished and Time.get_ticks_msec() < until:
		await _frames(5)
	await _frames(5)
	_check("then the exit opens", boss.is_finished and g.visible and g.monitoring)

	# --- Its introduction ---
	GameState.play_stories = true
	GameState.stories_seen.erase(GameState.LEVELS[WARDEN].story)
	GameState.start_level(WARDEN)
	var intro: WardenIntro = null
	until = Time.get_ticks_msec() + 8000
	while intro == null and Time.get_ticks_msec() < until:
		await tree.process_frame
		var found := tree.root.find_children("*", "WardenIntro", true, false)
		if found.size() > 0:
			intro = found[0]
	_check("the introduction plays", intro != null)
	boss = tree.get_first_node_in_group("boss") as NightWarden
	_check("the Warden is calm meanwhile", boss != null and boss.calm)
	Engine.time_scale = 10.0
	until = Time.get_ticks_msec() + 15000
	while is_instance_valid(intro) and Time.get_ticks_msec() < until:
		await tree.process_frame
	Engine.time_scale = 1.0
	await _frames(5)
	player = tree.get_first_node_in_group("player") as Player
	_check("it plays to the end", not is_instance_valid(intro))
	_check("and the fight is on", boss != null and not boss.calm and player != null and not player.locked)
	GameState.play_stories = false

	# --- The level editor stays open ---
	var saved_times := GameState.best_times.duplicate()
	var saved_open := GameState.editor_open
	GameState.best_times = {}
	for i in GameState.LEVELS.size():
		if i != WARDEN:
			GameState.best_times[i] = 60.0
	GameState.editor_open = false
	_check("a new level not yet beaten: editor shut", not GameState.game_beaten())
	GameState.editor_open = true
	_check("but once opened, it stays open", GameState.game_beaten())
	GameState.best_times = saved_times
	GameState.editor_open = saved_open

	_finish()


func _finish() -> void:
	print("WARDEN TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## Hold the rewind key until `done` returns true (or 2 s have passed).
func _rewind_until(done: Callable) -> void:
	TimeManager.meter = TimeManager.METER_MAX
	Input.action_press("rewind")
	for i in 120:
		await _frames(1)
		if done.call():
			break
	Input.action_release("rewind")
	await _frames(3)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
