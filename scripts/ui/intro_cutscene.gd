class_name IntroCutscene
extends Node3D
## The opening cutscene. It plays once, the first time you press Play (see
## TitleScreen._play and GameState.intro_seen), then starts level 1-1.
## Esc or Enter skips it.
##
## The story it tells (see LORE.md):
##   1. Inside the Great Clock: a glowing clock face seen from behind, a wall of
##      meshing gears, and a Keeper turning a crank. The narrator says what the
##      Great Clock is and what it's for.
##   2. "Someone turned the gears back": the big gear turns the wrong way,
##      faster and faster, everything shakes, and it snaps. We never see who,
##      and the narrator only hints at why ("the nights had been growing
##      longer"): both are the game's mystery. (It was the Keeper of Dawn, the
##      final boss, and KeeperIntro gives the reason: see LORE.md.)
##   3. Outside: the clock tower above the World 1 gorge. Its hands spin
##      backwards, faster and faster, while the sky goes dark red and a black
##      sun opens behind it: noon and midnight at once. Then the clock blows
##      apart. (That moment, held still ever since, IS World 6, Eclipse.)
##   4. Half a second of white.
##   5. The tower as you'll know it: a ruin, smoking. The camera ends exactly
##      where level 1-1's camera starts, so the game picks up from that view.
##
## The gorge outside IS level 1-1's: its blocks are copied from the level file
## and its Scenery seed reused, so the landscape (and the ruin) you see at the
## end is the one you then play in.
##
## Everything is built here in code, like the bosses: no models, no textures,
## no voice. The narration is subtitles.
##
## How the timeline works: _run() is one long function that waits (`await`)
## between steps, so it reads top to bottom like a script. Movements that
## happen meanwhile (the camera gliding, things speeding up) are Tweens started
## just before a wait. If you skip, `_done` turns true and _run() stops at its
## next wait.

const FIRST_LEVEL := 0

# --- The two sets ---
var _hall: ClockHall               ## inside the Great Clock (shared with TickStory)
var _outside: Node3D              ## the World 1 gorge, with the clock tower
var _scenery: Scenery
var _outside_env: Environment
var _outside_sun: DirectionalLight3D
var _black_sun: Node3D            ## the eclipse that opens as the clock breaks
var _from := {}                   ## First Light's look, and the eclipse's (see _darken)
var _to := {}
var _start_view := Transform3D()  ## where level 1-1's camera starts (see _level_start_view)

# --- Camera and screen ---
var _cam: Camera3D
var _cam_xf := Transform3D()      ## where the camera would be without the shake
var _shake := 0.0                 ## metres of camera shake
var _env: WorldEnvironment
var _screen: CutsceneScreen          ## letterbox, subtitles, fades (shared with TickStory)

# --- What's going on ---
var _frenzy := 0.0                ## 0 = calm .. 1 = about to break (drives speeds, shake, light)
var _tick_wait := 0.0             ## time to the next tick sound
var _ticking := true              ## false once the clock has blown apart: it stays still
var _done := false


func _ready() -> void:
	GameState.timer_running = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 700
	add_child(_cam)
	_cam.current = true
	_env = WorldEnvironment.new()
	add_child(_env)
	_hall = ClockHall.new()
	_hall.name = "Hall"
	add_child(_hall)
	_screen = CutsceneScreen.new()
	add_child(_screen)
	_run()


# ================================================================= timeline

func _run() -> void:
	# 1. The Great Clock, from the inside. Start close on the turning gears,
	#    and pull back slowly to show the face, the gear wall and the Keeper.
	_show_hall()
	_dolly(Vector3(-6.5, 9.0, 1.5), Vector3(-9.0, 13.0, -5.0),
			Vector3(-1.0, 7.0, 17.0), Vector3(0.5, 10.0, -5.0), 17.0)
	await _fade(_screen.black, 0.0, 2.0)
	if not await _say("This is the Great Clock.", 3.0): return
	if not await _say("Every day of the world turns on its gears. It lifts the sun at dawn, holds it high at noon, and lets the night fall when the day is done.", 6.5): return
	if not await _say("Each hour of the day has a Keeper, who turns its gears. One turn at a time. Never faster.", 5.5): return

	# 2. One day: someone turns the clock backwards, faster and faster, until
	#    the big gear snaps. We mustn't know who, so there's nobody in the
	#    picture: only the gear, turning the wrong way. (The Keeper and the
	#    crank's handle are taken away: a handle turning by itself looks odd.)
	_hall.keeper.visible = false
	_hall._handle.visible = false
	_dolly(Vector3(-4.2, 3.0, 2.6), Vector3(-0.8, 4.4, -5.0),
			Vector3(-2.2, 3.0, 0.4), Vector3(-0.2, 4.1, -5.0), 8.5)
	_hall.reverse = true
	var t := create_tween()
	t.tween_property(self, "_frenzy", 1.0, 8.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if not await _say("Lately, the nights had been growing longer.", 3.6): return
	if not await _say("Someone turned the gears back...", 2.4): return
	if not await _say("...and back...", 1.8): return
	if not await _wait(0.6): return
	_snap()
	# The line ends on the snap itself: "...and back..." / "...too far."
	if not await _say("...too far.", 1.8): return

	# 3. Outside: the tower above the gorge, its hands racing, then the blast.
	await _fade(_screen.black, 1.0, 0.4)
	if _done: return
	_show_outside(true)
	var clock := _clock_position()
	_frenzy = 0.0
	var start := _start_view.origin
	_dolly(start + Vector3(0, 0.5, 3.0), clock + Vector3(0, -10, 0), start + Vector3(1.0, 3.0, -10.0), clock + Vector3(0, -6, 0), 5.0)
	_fade(_screen.black, 0.0, 0.6)
	if not await _say("And all across the world, the hands of the Great Clock spun backwards.", 5.0): return
	_dolly(clock + Vector3(-12.0, -5.0, 36.0), clock, clock + Vector3(-5.0, -2.0, 17.0), clock, 5.5)
	# The sky goes with it: dawn turns into the eclipse, and a black sun opens
	# beside the tower.
	create_tween().tween_method(_darken, 0.0, 1.0, 4.0).set_trans(Tween.TRANS_SINE)
	_black_sun.visible = true
	create_tween().tween_property(_black_sun, "scale", Vector3.ONE, 3.6) \
			.from(Vector3.ONE * 0.01).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var race := create_tween()
	race.tween_property(self, "_frenzy", 1.0, 5.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	if not await _wait(5.5): return
	_explode(clock)

	# 4. Half a second of white. Meanwhile the tower is swapped for the ruin.
	await _fade(_screen.white, 1.0, 0.15)
	if _done: return
	_frenzy = 0.0
	_show_outside(false)
	if not await _wait(0.5): return

	# 5. The broken tower, smoking, from the gorge. The camera settles on the
	#    view level 1-1 starts with (and the field of view the game uses), so
	#    when the level loads, nothing on screen jumps.
	var tower := _scenery.tower_position
	var ahead := _start_view.origin - _start_view.basis.z * 60.0     # where that view looks
	_dolly(_start_view.origin + Vector3(-2.0, 5.0, 10.0), tower + Vector3(0, 74, 0), _start_view.origin, ahead, 18.0)
	create_tween().tween_property(_cam, "fov", Settings.fov, 18.0)
	_fade(_screen.white, 0.0, 1.6)
	if not await _wait(1.2): return
	if not await _say("The Great Clock broke. The day shattered into pieces, and the hours drifted apart.", 5.5): return
	if not await _say("Since then, no hour has followed another.", 3.8): return
	if not await _say("Deep in the gorge, below the tower, something small was still ticking.", 5.0): return
	await _fade(_screen.black, 1.0, 0.7)
	_finish()


## Show a line of narration, wait while it's read, then hide it. Returns false
## if the cutscene was skipped meanwhile (the caller then stops).
func _say(text: String, hold: float) -> bool:
	await _screen.say(text, hold)
	return not _done


func _wait(seconds: float) -> bool:
	await get_tree().create_timer(seconds).timeout
	return not _done


## Fade a full-screen colour (black or white) to `alpha` over `time`.
func _fade(rect: ColorRect, alpha: float, time: float) -> void:
	await _screen.fade(rect, alpha, time)


## Glide the camera from one view to another (eased), looking at a point.
func _dolly(from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3, time: float) -> void:
	var t := create_tween()
	# tween_method calls _dolly_step with k going 0 -> 1; bind() adds the rest.
	t.tween_method(_dolly_step.bind(from, from_look, to, to_look), 0.0, 1.0, time) 			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _dolly_step(k: float, from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3) -> void:
	_cam_xf = Transform3D(Basis(), from.lerp(to, k)).looking_at(from_look.lerp(to_look, k))


## Leave for the first level and never show this again.
func _finish() -> void:
	if _done and GameState.intro_seen:
		return
	_done = true
	if GameState.end_replay():               # watched from the title screen: back there
		return
	GameState.intro_seen = true
	GameState.save_progress()
	GameState.tick_story_pending = true     # level 1-1 opens with Tick's own story (TickStory)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.start_level(FIRST_LEVEL)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


# ================================================================= every frame

func _process(delta: float) -> void:
	# Everything that "goes faster" reads one number, _frenzy: speeds grow
	# exponentially with it (pow), so it starts gentle and ends wild.
	var hall := _hall.visible
	if hall:
		_hall.frenzy = _frenzy        # the hall animates itself from this number
	elif _scenery:
		# Racing before the blast; afterwards the ruined tower's own clock runs at the
		# normal speed, so its broken hands twitch once a second, as they do in 1-1.
		# (Before the blast they race backwards: a negative speed.)
		_scenery.clock_speed = -pow(400.0, _frenzy) if _ticking else 1.0
	_shake = 0.25 * _frenzy * _frenzy if hall else 0.6 * pow(_frenzy, 3.0)
	_ticks(delta)
	# Camera: the planned view, nudged randomly by the shake.
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake
	_cam.transform = _cam_xf.translated_local(jolt)


## The clock ticks, faster and faster (one tick per second when calm).
func _ticks(delta: float) -> void:
	if _done or not _ticking or (_hall.visible and not _hall.gears.running):
		return
	_tick_wait -= delta
	if _tick_wait <= 0.0:
		_tick_wait = 1.0 / minf(pow(30.0, _frenzy), 25.0)
		Sfx.play("tick", -10.0 + 6.0 * _frenzy, 0.0)


# ================================================================= events

## The big gear breaks (see ClockHall.snap), with a crack and a groan.
func _snap() -> void:
	Sfx.play("snap", 2.0, 0.0)
	Sfx.play("boss_down", -2.0, 0.0)
	_hall.snap()
	_frenzy = 0.4                      # a last jolt of shake, then it settles
	create_tween().tween_property(self, "_frenzy", 0.0, 1.5)


## The clock blows apart: a flash swelling out of the face, debris, a roar.
func _explode(at: Vector3) -> void:
	_ticking = false
	Sfx.play("boom", 4.0, 0.0)
	Sfx.play("snap", 0.0, 0.0)
	var flash := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	flash.mesh = ball
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.92, 0.75)
	m.disable_fog = true
	flash.material_override = m
	flash.position = at + Vector3(0, 0, 4)
	flash.scale = Vector3.ONE * 0.5
	_outside.add_child(flash)
	create_tween().tween_property(flash, "scale", Vector3.ONE * 30.0, 0.25).set_ease(Tween.EASE_OUT)
	ClockHall.burst(_outside, at, Color(0.3, 0.32, 0.42), 70, 45.0, 1.6)


# ================================================================= the sets

func _show_hall() -> void:
	_hall.visible = true
	_env.environment = _hall.environment


## Level 1-1's gorge, with the tower whole (`intact`) or as the ruin. It's
## rebuilt each time (same blocks, same seed, so the same gorge): Scenery
## builds everything once, in _ready.
##
## Scenery shapes the landscape from a level's "Geometry" blocks and where its
## "Objects" are, so we copy those from the level file: the blocks as they are,
## the objects as empty markers (we only need their positions; the real ones
## would come with their scripts: hints, checkpoints, the goal...). The level's
## sun comes too. The level itself is never added to the scene.
func _show_outside(intact: bool) -> void:
	_hall.visible = false
	if _outside:
		_outside.queue_free()
		remove_child(_outside)
	_outside = Node3D.new()
	_outside.name = "Gorge"
	var level: Node = load(GameState.LEVELS[FIRST_LEVEL].path).instantiate()
	_outside.add_child(level.get_node("Geometry").duplicate())
	_outside_sun = level.get_node("Sun").duplicate() as DirectionalLight3D
	_outside.add_child(_outside_sun)
	var marks := Node3D.new()
	marks.name = "Objects"
	for o in level.get_node("Objects").get_children():
		if o is Node3D:
			var m := Node3D.new()
			m.transform = (o as Node3D).transform
			marks.add_child(m)
	_outside.add_child(marks)
	var theirs := level.get_node("Scenery") as Scenery
	_scenery = Scenery.new()
	_scenery.name = "Scenery"
	_scenery.seed = theirs.seed
	_scenery.river_y = theirs.river_y
	_scenery.tower_intact = intact
	_outside.add_child(_scenery)              # last, like in a level: it reads the others
	_start_view = _level_start_view(level.get_node("Player") as Node3D)
	# (A copy: _darken changes it, and the file belongs to the levels too.)
	_outside_env = (level.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate(true)
	level.free()                               # never added to the tree: free it by hand
	add_child(_outside)
	_env.environment = _outside_env
	if intact:
		_from = WorldArrival.look_of(_outside_env, {"sun": _outside_sun.light_color, "energy": _outside_sun.light_energy})
		var eclipse: Dictionary = MapWorld.THEMES[5]
		_to = WorldArrival.look_of(load(eclipse.env), eclipse)
		_build_black_sun()


## The sky between First Light's own (0) and World 6's eclipse (1).
func _darken(f: float) -> void:
	WorldArrival.blend_look(_outside_env, _outside_sun, _from, _to, f)


## World 6's own eclipse, borrowed from Scenery, hung behind the tower and to
## its right as the last shot sees it. It hangs on a node of its own, so it can
## open from nothing (by its scale).
func _build_black_sun() -> void:
	var clock := _clock_position()
	var eye := clock + Vector3(-7.0, -3.0, 24.0)          # about where that shot looks from
	var to_clock := (clock - eye).normalized()
	_scenery._sky_dir = to_clock.rotated(Vector3.UP, deg_to_rad(-27.0)).rotated(Vector3.RIGHT, deg_to_rad(15.0))
	var before := _scenery.get_children()
	var st := _scenery._surface()
	_scenery._eclipse(st, eye)
	_scenery._add("BlackSun", st, _scenery._material(true))
	_black_sun = Node3D.new()
	_black_sun.position = eye + _scenery._sky_dir * 330.0
	_scenery.add_child(_black_sun)
	for n in _scenery.get_children():
		if n != _black_sun and not before.has(n):
			n.reparent(_black_sun)
	_black_sun.visible = false


## Where the game's camera will be when level 1-1 starts: behind and above
## Tick's spawn point, as Player sets it up (third person: the orbit point
## 1.3 m up, tilted 18 degrees down, 4.5 m back along the spring arm).
func _level_start_view(player: Node3D) -> Transform3D:
	var yaw := player.transform.basis.get_euler().y
	var aim := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(-18.0))
	return Transform3D(aim, player.position + Vector3(0, 1.3, 0) + aim * Vector3(0, 0, 4.5))


## Where the tower's clock face is.
func _clock_position() -> Vector3:
	return _scenery.tower_position + Vector3(0, 78.5, 6.6)
