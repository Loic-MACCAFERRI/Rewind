class_name EndingScene
extends Node3D
## The two endings of the game, in one scene (GameState.ending says which).
##
## "fake": after the Echo. Everything says the game is over: the black moon has
##   slid off the sun, Tick watches the dawn from the edge of the Echo's arena,
##   "The End" comes up and the credits start to roll... then they jam. The
##   clock ticks backwards, the credits roll BACK the way they came, the sky
##   goes back to the eclipse, and far away, on top of the Great Clock, the
##   Keeper of Dawn appears in a flash of gold. It speaks to Tick, a beam of
##   gold lifts him, and the last level starts: the Keeper's fight.
##   (Rewinding the credits is the joke and the threat in one: the one who
##   broke the clock by turning it backwards is still at it.)
##
## "true": after the Keeper of Dawn. It opens where the fight ended, on top of
##   the Great Clock (copied from levels/level_37.tscn, with the real Keeper
##   boss built on it, at rest). The Keeper, no longer gold, turns to Tick and
##   tells him what it did, and the two of them walk to the edge of the clock
##   face to watch the sunrise. "The End" comes up there, and the credits roll
##   beside the two of them all the way to "Thank you for playing". Then the
##   map. (It all stays on the clock: cutting to somewhere else for the
##   credits made the ending feel like a missing page.)
##
## Like the opening (IntroCutscene), each set is borrowed from a real level, so
## it's the very place you just fought in: the Echo's arena is copied from
## levels/level_36.tscn, the clock top from levels/level_37.tscn, each with its
## Scenery seed. The distant Great Clock and the credits are built here, in code.
##
## Esc or Enter skips (straight to what comes next). Each ending plays once
## per save (GameState.ending_after).

const ECHO_LEVEL := 35
const KEEPER_LEVEL := 36
const KEEPER_MODEL := preload("res://assets/characters/Keeper_rigged.glb")
const KEEPER_BOSS := preload("res://scenes/bosses/keeper.tscn")
const TICK := preload("res://assets/characters/Tick.glb")
const GLOW_SHADER := preload("res://shaders/immune_glow.gdshader")
const POSTFX_SHADER := preload("res://shaders/rewind_postfx.gdshader")
const GOLD := Color(1.0, 0.78, 0.3)
const ROLL_SPEED := 46.0          ## pixels per second, while the credits roll up
## Where the Great Clock stands, far ahead between the cliffs (to the left of
## the sun), and how tall
## it is (its top is where the Keeper appears).
const CLOCK_AT := Vector3(-28.0, -70.0, -230.0)
const CLOCK_HEIGHT := 140.0

## The credits, top to bottom: [kind, text]. "title" is big, "head" a section
## heading, "line" a name. The fake ending never gets past "Worlds".
const CREDITS := [
	["title", "Rewind Runner"],
	["gap", ""],
	["head", "Starring"],
	["line", "Tick"],
	["gap", ""],
	["head", "Bosses"],
	["line", "The Regulator"],
	["line", "The Sundial Sentinel"],
	["line", "The Night Warden"],
	["line", "The Foreman"],
	["line", "The Stormcaller"],
	["line", "The Echo"],
	["true", "The Keeper of Dawn"],
	["gap", ""],
	["head", "Worlds"],
	["line", "First Light"],
	["line", "High Noon"],
	["line", "Midnight"],
	["line", "Clockwork"],
	["line", "Skyward"],
	["line", "Eclipse"],
	["true", "The Great Clock"],
	["gap", ""],
	["head", "Made with"],
	["line", "Godot Engine"],
	["gap", ""],
	["head", "Contact"],
	["line", "rewindrunner.support@gmail.com"],
	["gap", ""],
	["gap", ""],
	["title", "Thank you for playing"],
]

var fake := true

# --- The set ---
var _arena: Node3D
var _scenery: Scenery
var _env: Environment
var _night := {}                  ## the eclipse sky's own colours, to blend from
var _sun: DirectionalLight3D
var _sun_night: Array = []
var _tick: Node3D
var _keeper: Node3D
var _keeper_gold: ShaderMaterial
var _clock_hands: Array[Node3D] = []
var _clock_speed := 0.3           ## the distant clock's hands (radians per second; < 0 = backwards)
var _sun_dir := Vector3.FORWARD   ## from the arena towards the sun

# --- The top of the Great Clock (the true ending's first scene) ---
var _top: Node3D                  ## the whole set
var _boss: KeeperOfDawn           ## the real boss, built at rest (no player = no fight)
var _top_tick: Node3D

# --- Camera and screen ---
var _cam: Camera3D
var _cam_xf := Transform3D()
var _shake := 0.0
var _screen: CutsceneScreen
var _fx: ShaderMaterial           ## the rewind look, while the credits roll back
var _the_end: Label
var _roll: VBoxContainer          ## the credits
var _roll_speed := 0.0            ## pixels per second up (negative: rolling back)
var _done := false


func _ready() -> void:
	fake = GameState.ending != "true"
	GameState.timer_running = false
	TimeManager.end_level()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.far = 900
	add_child(_cam)
	_cam.current = true
	# Each ending has its own set: the Echo's arena, or the clock top.
	if fake:
		_build_arena()
		_build_clock()
		_build_tick()
	else:
		_build_top()
	_screen = CutsceneScreen.new()
	add_child(_screen)
	_build_credits()
	_run()


# ================================================================= timeline

func _run() -> void:
	if not fake:
		await _on_the_clock()
		return
	# Full morning: the moon off the sun, the sky lit (the Echo's last hit).
	_apply_day(1.0)
	_scenery.slide_moon(3.2, 0.01)
	# Behind Tick, looking just over his head at the horizon under the sun.
	var look := _tick.global_position + Vector3(_sun_dir.x, 0.08, _sun_dir.z) * 40.0
	var near := _tick.global_position + Vector3(1.2, 1.3, 3.6)
	_dolly(near, look, near + Vector3(0.5, 3.0, 6.0), look + Vector3(0, 7, 0), 26.0)
	_screen.white.color.a = 1.0
	_screen.black.color.a = 0.0
	await _fade(_screen.white, 0.0, 1.8)
	for k in 4:
		get_tree().create_timer(0.4 + k * 0.25).timeout.connect(Sfx.play.bind("chime", -10.0))
	if not await _wait(1.6): return
	await _show_the_end(3.2)
	if _done: return
	_roll_speed = ROLL_SPEED

	# The credits roll on for a while, as if nothing could go wrong...
	if not await _wait(13.0): return
	# ...then jam.
	_roll_speed = 0.0
	Sfx.play("snap", -2.0, 0.0)
	Sfx.play("grind", 0.0)
	_shake = 0.18
	create_tween().tween_property(self, "_shake", 0.0, 0.8)
	if not await _wait(1.2): return
	for k in 3:                        # tick... tock... (the wrong way)
		Sfx.play("tick", -2.0, 0.0)
		_roll_speed = -60.0
		if not await _wait(0.18): return
		_roll_speed = 0.0
		if not await _wait(0.55): return
	# Everything runs backwards: the credits, the sky, the far clock's hands.
	Sfx.play("rewind_start", 2.0)
	_roll_speed = -420.0
	_clock_speed = -9.0
	create_tween().tween_method(func(f: float): _fx.set_shader_parameter("strength", f), 0.0, 1.0, 0.5)
	create_tween().tween_method(_apply_day, 1.0, 0.0, 2.6).set_trans(Tween.TRANS_SINE)
	_scenery.slide_moon(0.1, 2.6)
	if not await _wait(2.8): return
	_roll.visible = false
	create_tween().tween_method(func(f: float): _fx.set_shader_parameter("strength", f), 1.0, 0.0, 0.6)
	_clock_speed = -0.6

	# The Great Clock, far off. A flash of gold on top of it: the Keeper.
	var top := CLOCK_AT + Vector3(0, CLOCK_HEIGHT, 0)
	_dolly(_tick.global_position + Vector3(0.6, 1.3, 1.8), top, _tick.global_position + Vector3(-0.4, 1.5, 1.2), top + Vector3(0, 2, 0), 3.5)
	create_tween().tween_property(_cam, "fov", 20.0, 3.2).set_trans(Tween.TRANS_SINE)   # a slow zoom onto it
	if not await _wait(1.6): return
	Sfx.play("flare", 0.0)
	Sfx.play("boss_down", -6.0)
	ClockHall.burst(self, top + Vector3(0, 3, 0), GOLD, 60, 14.0, 0.5)
	_keeper.visible = true
	if not await _wait(1.6): return
	# Close on the Keeper, in its gold.
	_cam.fov = 55.0
	_cut(top + Vector3(5.5, 4.6, 9.0), top + Vector3(0, 3.0, 0))
	_dolly(top + Vector3(5.5, 4.6, 9.0), top + Vector3(0, 3.0, 0), top + Vector3(3.2, 3.8, 6.0), top + Vector3(0, 3.0, 0), 11.0)
	if not await _say("\"You came a long way, little one.\"", 3.4): return
	if not await _say("\"But the Great Clock must never turn forward again.\"", 3.8): return
	if not await _say("\"Come up here. I'll show you why.\"", 3.2): return
	# A beam of gold from the top of the clock lifts Tick away.
	_cut(_tick.global_position + Vector3(2.0, 1.0, 4.5), _tick.global_position + Vector3(0, 1.2, 0))
	_beam(top + Vector3(0, 2, 0), _tick.global_position + Vector3(0, 0.6, 0))
	Sfx.play("charge", -2.0)
	var lift := create_tween()
	lift.tween_property(_tick, "position:y", _tick.position.y + 4.0, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if not await _wait(1.1): return
	await _fade(_screen.white, 1.0, 0.6)
	_finish()


## The true ending's first scene, on top of the Great Clock, picking up where
## the fight's last shot left off: the hands still, the three keys wound, the
## sun just up. It ends there too, with the credits.
func _on_the_clock() -> void:
	var keeper := _boss.keeper
	var tick := _top_tick
	_screen.white.color.a = 1.0
	_screen.black.color.a = 0.0      # (the screen starts behind its black curtain)
	# The boss looks for the sky on the frame after it's built (and finds none
	# here); wait for that, then hand it ours and jump to sunrise.
	await get_tree().process_frame
	_morning_on_the_clock()
	keeper.rotation.y = PI                       # still facing the sunrise
	# The same wide shot the fight ended on, drifting round to Tick's side.
	_dolly(Vector3(-1.5, 3.0, 10.5), Vector3(-0.3, 2.4, 0.0),
			Vector3(-3.4, 2.0, 7.6), Vector3(-0.4, 2.4, 0.0), 6.0)
	await _fade(_screen.white, 0.0, 1.4)
	if not await _wait(1.2): return

	# 1. The Keeper turns from the sunrise to Tick. (The model looks along +Z,
	#    so to look at a point (x, z) from the hub it turns by atan2(x, z).)
	Sfx.play("tick", -6.0, 0.0)
	create_tween().tween_property(keeper, "rotation:y",
			atan2(tick.position.x, tick.position.z), 1.6).set_trans(Tween.TRANS_SINE)
	if not await _wait(1.8): return

	# 2. Over Tick's shoulder, looking up at it. It tells him what it did.
	_dolly(Vector3(-3.4, 1.8, 8.4), Vector3(0.0, 2.6, 0.0),
			Vector3(-3.0, 1.7, 7.6), Vector3(0.0, 2.7, 0.0), 16.0)
	if not await _say("\"I built you to keep this clock wound, little one.\"", 3.4): return
	if not await _say("\"When it began to run down, I was afraid of the last night. So I turned it back.\"", 4.4): return
	if not await _say("\"But a clock that runs down only needs winding. And you wound it, all the way up here.\"", 4.6): return
	if not await _say("\"Come. Let's watch it together.\"", 3.0): return
	# Tick hops, pleased.
	Sfx.play("jump", -6.0)
	var hop := create_tween()
	hop.tween_property(tick, "position:y", tick.position.y + 0.45, 0.16).set_ease(Tween.EASE_OUT)
	hop.tween_property(tick, "position:y", tick.position.y, 0.16).set_ease(Tween.EASE_IN)
	if not await _wait(0.8): return

	# 3. They walk to the edge of the face, towards the sun. Tick goes round
	#    the hub on the left (the stopped hands lie on the right); the Keeper
	#    steps down off the hub and glides beside him.
	_cut(Vector3(0.6, 4.2, 12.5), Vector3(0.0, 1.2, -8.0))
	_dolly(Vector3(0.6, 4.2, 12.5), Vector3(0.0, 1.2, -8.0),
			Vector3(0.0, 2.6, 2.8), Vector3(0.0, 3.6, -30.0), 6.5)
	_walk(tick, [Vector3(-2.6, 0.05, 0.4), Vector3(-1.0, 0.05, -7.2)], [1.4, 2.8])
	var glide := create_tween()
	glide.tween_interval(0.5)
	glide.tween_property(keeper, "rotation:y", atan2(1.0, -7.0), 0.8).set_trans(Tween.TRANS_SINE)
	glide.tween_property(keeper, "position", Vector3(1.0, 0.0, -6.8), 3.4).set_trans(Tween.TRANS_SINE)
	glide.tween_property(keeper, "rotation:y", PI, 0.8).set_trans(Tween.TRANS_SINE)
	if not await _wait(5.0): return

	# 4. Side by side at the edge, facing the sunrise.
	for k in 4:
		get_tree().create_timer(0.3 + k * 0.25).timeout.connect(Sfx.play.bind("chime", -10.0))
	if not await _wait(1.6): return
	if not await _say("\"Good morning, Tick.\"", 2.6): return

	# 5. The camera swings out to their right and slowly backs away: the two of
	#    them stand in the left part of the picture, looking at the sun, and
	#    the credits roll up the right part (see _build_credits).
	var from := Vector3(3.0, 2.4, 2.6)
	var look := Vector3(6.0, 3.2, -30.0)
	_dolly(Vector3(0.0, 2.6, 2.8), Vector3(0.0, 3.6, -30.0), from, look, 3.0)
	if not await _wait(3.0): return
	_dolly(from, look, from + Vector3(1.2, 0.8, 3.0), look, 40.0)
	for k in 4:
		get_tree().create_timer(0.4 + k * 0.25).timeout.connect(Sfx.play.bind("chime", -10.0))
	await _show_the_end(3.2)
	if _done: return
	_roll_speed = ROLL_SPEED
	await _true_ending()


## Walk a model through some points (taking `times[i]` seconds to reach point
## i), turned the way it goes, bobbing a little at each step. The models have
## no walk animation, so the bob is what makes it read as walking.
func _walk(who: Node3D, points: Array, times: Array) -> void:
	var path := create_tween()
	var from := who.position
	var total := 0.0
	for i in points.size():
		var to: Vector3 = points[i]
		var d := to - from
		# (The node looks along -Z, so it turns by atan2(-x, -z).)
		path.tween_property(who, "rotation:y", atan2(-d.x, -d.z), 0.2)
		path.tween_property(who, "position", to, times[i])
		from = to
		total += times[i] + 0.2
	var model := who.get_child(0) as Node3D
	var steps := int(total / 0.3)
	var bob := create_tween().set_loops(steps)
	bob.tween_property(model, "position:y", 0.08, 0.15).set_ease(Tween.EASE_OUT)
	bob.tween_property(model, "position:y", 0.0, 0.15).set_ease(Tween.EASE_IN)
	bob.loop_finished.connect(func(_l: int) -> void: Sfx.play("land", -18.0, 0.0))


## Hand the boss the clock top's sky and sun, and set them at sunrise (the
## way its own fight ended: KeeperOfDawn._apply_day(1)). Its gold is gone,
## its keys are wound, its hands are still.
func _morning_on_the_clock() -> void:
	var we := _top.get_node("WorldEnvironment") as WorldEnvironment
	var sun := _top.get_node("Sun") as DirectionalLight3D
	_boss._env = we.environment
	for k: String in KeeperOfDawn.SKY:
		_boss._night[k] = _boss._env.sky.sky_material.get(k)
	_boss._night["ambient"] = _boss._env.ambient_light_color
	_boss._night["fog"] = _boss._env.fog_light_color
	_boss._sun = sun
	_boss._sun_night = [sun.light_color, sun.light_energy, sun.rotation.x]
	_boss._apply_day(1.0)


## The real end: the credits roll all the way to "Thank you for playing", and
## stop there.
func _true_ending() -> void:
	# The credits are taller than the screen; wait until their last line sits
	# in the middle, then hold.
	var stop_at := -_roll.size.y + get_viewport().get_visible_rect().size.y * 0.5 + 40.0
	while _roll.position.y > stop_at:
		if not await _wait(0.1): return
	_roll_speed = 0.0
	Sfx.play("checkpoint", -4.0)
	if not await _wait(4.0): return
	await _fade(_screen.black, 1.0, 1.6)
	_finish()


func _show_the_end(hold: float) -> void:
	var t := create_tween()
	t.tween_property(_the_end, "modulate:a", 1.0, 1.2)
	t.tween_interval(hold)
	t.tween_property(_the_end, "modulate:a", 0.0, 1.0)
	await t.finished


func _say(text: String, hold: float) -> bool:
	await _screen.say(text, hold)
	return not _done


func _wait(seconds: float) -> bool:
	await get_tree().create_timer(seconds).timeout
	return not _done


func _fade(rect: ColorRect, alpha: float, time: float) -> void:
	await _screen.fade(rect, alpha, time)


func _dolly(from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3, time: float) -> void:
	var t := create_tween()
	t.tween_method(_dolly_step.bind(from, from_look, to, to_look), 0.0, 1.0, time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _dolly_step(k: float, from: Vector3, from_look: Vector3, to: Vector3, to_look: Vector3) -> void:
	_cam_xf = Transform3D(Basis(), from.lerp(to, k)).looking_at(from_look.lerp(to_look, k))


## Jump the camera somewhere at once (a cut).
func _cut(at: Vector3, look: Vector3) -> void:
	_cam_xf = Transform3D(Basis(), at).looking_at(look)


## What comes next: the Keeper's fight after the fake ending, the map after
## the real one. Skipping comes here too.
func _finish() -> void:
	if _done:
		return
	_done = true
	GameState.mark_story_seen("ending_" + ("fake" if fake else "true"))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if fake:
		GameState.start_level(KEEPER_LEVEL)
	else:
		GameState.goto_map()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


# ================================================================= every frame

func _process(delta: float) -> void:
	if _roll:
		_roll.position.y -= _roll_speed * delta
	for i in _clock_hands.size():
		_clock_hands[i].rotation.z -= _clock_speed * delta / (12.0 if i == 0 else 1.0)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake
	_cam.transform = _cam_xf.translated_local(jolt)


# ================================================================= the sky

## 0 = the eclipse, 1 = full morning (the same blend as the Echo's hits).
func _apply_day(f: float) -> void:
	_scenery.set_dawn(f)
	if _env and not _night.is_empty():
		for k: String in Echo.SKY:
			_env.sky.sky_material.set(k, (_night[k] as Color).lerp(Echo.SKY[k], f))
		_env.fog_light_color = (_night.fog as Color).lerp(Color(1.0, 0.72, 0.6), f)
		_env.ambient_light_color = (_night.ambient as Color).lerp(Color(1.0, 0.88, 0.8), f)
	if _sun and not _sun_night.is_empty():
		_sun.light_color = (_sun_night[0] as Color).lerp(Color(1.0, 0.9, 0.74), f)
		_sun.light_energy = lerpf(_sun_night[1], 1.5, f)


# ================================================================= building

## The Echo's arena, copied from its level like the opening copies 1-1: the
## blocks, the sun, empty markers where the objects were, and the Scenery
## with the level's seed (so the same mountains and the same eclipse).
func _build_arena() -> void:
	_arena = Node3D.new()
	_arena.name = "Arena"
	var level: Node = load(GameState.LEVELS[ECHO_LEVEL].path).instantiate()
	_arena.add_child(level.get_node("Geometry").duplicate())
	_sun = level.get_node("Sun").duplicate() as DirectionalLight3D
	_arena.add_child(_sun)
	var marks := Node3D.new()
	marks.name = "Objects"
	for o in level.get_node("Objects").get_children():
		if o is Node3D:
			var m := Node3D.new()
			m.transform = (o as Node3D).transform
			marks.add_child(m)
	_arena.add_child(marks)
	var theirs := level.get_node("Scenery") as Scenery
	_scenery = Scenery.new()
	_scenery.name = "Scenery"
	_scenery.seed = theirs.seed
	_scenery.theme = theirs.theme
	_arena.add_child(_scenery)
	var we := WorldEnvironment.new()
	_env = (level.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate(true)
	we.environment = _env
	_arena.add_child(we)
	level.free()
	add_child(_arena)
	var m := _env.sky.sky_material
	for k: String in Echo.SKY:
		_night[k] = m.get(k)
	_night["fog"] = _env.fog_light_color
	_night["ambient"] = _env.ambient_light_color
	_sun_night = [_sun.light_color, _sun.light_energy]
	_sun_dir = Vector3(0.3, 0.36, -1.0).normalized()   # where Scenery hangs the eclipse


## The Great Clock, far off to the left: a tall stone column rising out of
## the haze, its face turned to us, a brass platform on top. The Keeper stands
## there, hidden until the reveal (or, in the true ending, beside Tick).
func _build_clock() -> void:
	var stone := MapProps.mat(Color(0.32, 0.28, 0.36), 0.0, 0.1, 0.8)
	var brass := MapProps.mat(Color(0.75, 0.58, 0.32), 0.0, 0.75, 0.3)
	var face := MapProps.mat(Color(1.0, 0.92, 0.78), 0.6)
	var dark := MapProps.mat(Color(0.12, 0.1, 0.12))
	var tower := Node3D.new()
	tower.name = "GreatClock"
	tower.position = CLOCK_AT
	add_child(tower)
	tower.add_child(MapProps.cyl(9.0, CLOCK_HEIGHT, stone, Vector3(0, CLOCK_HEIGHT / 2.0, 0)))
	tower.add_child(MapProps.cyl(10.0, 1.0, brass, Vector3(0, CLOCK_HEIGHT - 0.5, 0)))
	# The clock face, on the side facing the arena.
	var pivot := Node3D.new()
	pivot.position = Vector3(0, CLOCK_HEIGHT - 14.0, 0)
	# Turned so its -Z points at the arena (the face sits on that side).
	pivot.rotation.y = atan2(CLOCK_AT.x, CLOCK_AT.z)
	tower.add_child(pivot)
	var disc := MapProps.cyl(7.0, 0.4, face, Vector3(0, 0, -9.0))
	disc.rotation.x = PI / 2.0
	pivot.add_child(disc)
	var rim := MapProps.ring(7.2, 0.5, brass, Vector3(0, 0, -9.1))
	rim.rotation.x = PI / 2.0
	pivot.add_child(rim)
	for h in 2:
		var hand := Node3D.new()
		hand.position = Vector3(0, 0, -9.35 - h * 0.1)
		hand.rotation.y = PI                       # turned to face the arena
		var length := 3.4 if h == 0 else 5.4
		hand.add_child(MapProps.box(Vector3(0.45, length, 0.12), dark, Vector3(0, length * 0.45, 0)))
		hand.rotation.z = 1.0 + h * 2.0
		pivot.add_child(hand)
		_clock_hands.append(hand)
	# The Keeper, on top.
	_keeper = KEEPER_MODEL.instantiate()
	var anim := _keeper.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		anim.play("Idle")
	_keeper.position = CLOCK_AT + Vector3(0, CLOCK_HEIGHT, 0)
	_keeper.rotation.y = atan2(-CLOCK_AT.x, -CLOCK_AT.z)    # facing the arena
	_keeper_gold = ShaderMaterial.new()
	_keeper_gold.shader = GLOW_SHADER
	var mesh := _keeper.find_child("KeeperMesh", true, false) as MeshInstance3D
	if mesh:
		mesh.material_overlay = _keeper_gold
	var light := OmniLight3D.new()
	light.light_color = GOLD
	light.light_energy = 4.0
	light.omni_range = 12.0
	light.position.y = 3.0
	_keeper.add_child(light)
	_keeper.visible = false
	add_child(_keeper)


## Tick, at the edge of the arena, looking at the sun. (Just his model, not the
## player: nothing here is played.)
func _build_tick() -> void:
	_tick = Node3D.new()
	_tick.name = "Tick"
	var model := TICK.instantiate() as Node3D
	model.rotation.y = PI                          # Tick.glb looks at +Z; we want -Z
	_tick.add_child(model)
	add_child(_tick)
	var at := Vector3(0.0, 0.0, -7.5)
	_tick.position = at
	_tick.rotation.y = atan2(-_sun_dir.x, -_sun_dir.z)


## The top of the Great Clock, for the true ending's first scene: the Keeper
## level's floor, sun, sky and Scenery (like _build_arena does for the Echo),
## and the real KeeperOfDawn boss on it. With no player in the scene the boss
## never starts its fight (its _physics_process waits for one), so it's just
## its clock face, hub, keys and hands, which we set as the fight left them.
func _build_top() -> void:
	_top = Node3D.new()
	_top.name = "ClockTop"
	var level: Node = load(GameState.LEVELS[KEEPER_LEVEL].path).instantiate()
	for part in ["Geometry", "Sun", "Scenery"]:
		_top.add_child(level.get_node(part).duplicate())
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = (level.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate(true)
	_top.add_child(we)
	level.free()
	_boss = KEEPER_BOSS.instantiate() as KeeperOfDawn
	_boss.hits = 2                   # the last phase: both hands are on the face
	_top.add_child(_boss)            # (its _ready builds everything)
	add_child(_top)
	# As the fight left it: every key wound, no gold, the hands still, on the
	# right of the face (out of the way of the walk to the edge).
	_boss.is_defeated = true
	for key in _boss.keys:
		key.lock()
	if _boss._mesh:
		_boss._mesh.material_overlay = null
	_boss._halo.light_energy = 0.0
	for i in _boss.hands.size():
		_boss.hands[i].rotation.y = -1.9 + i * 0.7
	# Tick, where the fight's last shot put him: in front of the hub, a little
	# to the left, facing the Keeper.
	_top_tick = Node3D.new()
	var model := TICK.instantiate() as Node3D
	model.rotation.y = PI
	_top_tick.add_child(model)
	_top_tick.position = Vector3(-1.2, 0.05, 3.6)
	_top_tick.rotation.y = atan2(-1.2, 3.6)      # looking back at the hub
	_top.add_child(_top_tick)


## A thin beam of gold light between two points.
func _beam(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	var m := MapProps.mat(GOLD, 3.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	var beam := MapProps.cyl(0.25, length, m)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	# A cylinder stands along Y: point its Y from `to` towards `from`.
	var up := (from - to).normalized()
	var side := up.cross(Vector3.FORWARD).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	beam.global_transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) / 2.0)
	beam.scale = Vector3(0.01, 1, 0.01)
	create_tween().tween_property(beam, "scale", Vector3.ONE, 0.3)


## "The End", the credits, and the rewind look, over the picture (under the
## letterbox and subtitles of the CutsceneScreen).
func _build_credits() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	layer.add_child(root)

	var fx := ColorRect.new()
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx = ShaderMaterial.new()
	_fx.shader = POSTFX_SHADER
	fx.material = _fx
	root.add_child(fx)

	_the_end = UIStyle.heading("The End", 72)
	_the_end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_the_end.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_the_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_the_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	_the_end.add_theme_constant_override("outline_size", 10)
	_the_end.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_the_end.modulate.a = 0.0
	root.add_child(_the_end)

	# The credits start just below the screen and move up (see _process).
	_roll = VBoxContainer.new()
	_roll.add_theme_constant_override("separation", 6)
	_roll.alignment = BoxContainer.ALIGNMENT_BEGIN
	_roll.anchor_left = 0.5
	_roll.anchor_right = 0.5
	if not fake:
		# Up the right part of the screen, beside Tick and the Keeper.
		_roll.anchor_left = 0.68
		_roll.anchor_right = 0.68
	var half := 360 if fake else 300
	_roll.offset_left = -half
	_roll.offset_right = half
	_roll.position.y = get_viewport().get_visible_rect().size.y
	root.add_child(_roll)
	for row: Array in CREDITS:
		var kind: String = row[0]
		if kind == "true" and fake:
			continue                    # the fake credits don't know about the Keeper yet
		var l: Label
		match kind:
			"title": l = UIStyle.heading(row[1], 48)
			"head": l = UIStyle.caption(row[1], UIStyle.MUTED, 15)
			"gap":
				l = Label.new()
				l.custom_minimum_size.y = 40
			_: l = UIStyle.label(row[1], "body", 24, UIStyle.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		_roll.add_child(l)
