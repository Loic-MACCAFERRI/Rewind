class_name TickStory
extends LevelCutscene
## Tick's story: the second cutscene. It plays inside level 1-1 itself, right
## after the opening (IntroCutscene sets GameState.tick_story_pending, and
## Level._ready adds this node). Because it runs in the real level with the
## real Tick, it can end by handing the controls over without any cut: the
## camera glides into the player's own camera, the letterbox bars slide away,
## and you're playing.
##
## The story it tells (see LORE.md):
##   1. In the gorge, at dawn: Tick lies in pieces on the stones, faintly ticking.
##   2. A memory, in the Great Clock's hall (the same ClockHall as the opening,
##      in faded colours): the Keeper of Dawn built Tick to tend the clock. We
##      see it plainly, winding the key on his back: so you'll know it when it
##      comes back in gold, and so that winding ITS three keys, at the very
##      end, is Tick doing for the clock what it once did for him.
##   3. The day it broke: the lamps go out, a cloaked figure turns the clock
##      backwards, Tick runs to stop it, the big gear snaps, and a splinter of
##      the clock's spring strikes him in the chest. White. (Tick never saw
##      who it was: it was his maker. See LORE.md. The figure is a stand-in,
##      ClockHall.stranger, because the Keeper's crest would give it away.)
##   4. Back in the gorge: the splinter glows (it's the light in his chest and
##      his rewind meter: three seconds of time) and his pieces fly back
##      together, the way they do when you rewind after dying.
##   5. His goal: the tower ahead, the Keepers' hours sealed in gold, his
##      maker gone; mend the clock and find out who broke it. Then the camera
##      settles behind him.
##
## Holding the game still, the camera, skipping and the hand-over all come
## from LevelCutscene, the base of every in-level cutscene.
##
## The memory is staged high above the level (MEMORY_AT), so the gorge never
## shows in it. While it's on screen, the level's sun is switched off and the
## camera uses the hall's own Environment (Camera3D.environment overrides the
## level's WorldEnvironment).

const MEMORY_AT := Vector3(0, 3000, 0)   ## where the hall is built: far above everything
const TICK_SPOT := Vector3(-3.2, 0, -3.2)   ## where little Tick stands in the hall (hall space)

const BENCH := Vector3(-1.2, 1.15, -2.6)    ## the top of the workbench Tick is wound on

var _hall: ClockHall
var _memory_env: Environment       ## the hall's look, faded: this is a memory
var _little: MapTick               ## Tick in the memory (the world map's lighter Tick)
var _little_pivot: Node3D          ## his feet: tilting it knocks him over
var _little_glow: StandardMaterial3D

var _spot := Vector3.ZERO          ## where Tick lies in the gorge
var _fwd := Vector3.FORWARD        ## the way he faces (towards the tower)
var _right := Vector3.RIGHT
var _bench: Node3D                 ## the workbench the Keeper winds Tick on
var _winding := false              ## the Keeper is winding his key
var _winding_t := 0.0
var _tick_wait := 0.0
var _ticking := true               ## Tick's own faint tick, in the gorge


func _setup() -> void:
	TimeManager.meter = 0.0          # no time in him yet: his chest is dark
	_build_memory()
	_spot = _player.global_position
	_fwd = -_player.global_basis.z
	_fwd.y = 0.0
	_fwd = _fwd.normalized()
	_right = _fwd.cross(Vector3.UP)


# ================================================================= timeline

func _run() -> void:
	# 1. The gorge. While the screen is still black, Tick falls apart, so we
	#    open on his pieces lying on the stones. Only a faint tick is heard.
	if not await _wait(0.4): return        # let him land on the stones first
	_scatter_tick()
	_cam_xf = _look(_at(2.4, 0.9, 1.6), _spot + Vector3.UP * 0.2)
	if not await _wait(1.6): return
	_dolly(_at(2.4, 0.9, 1.6), _spot + Vector3.UP * 0.2, _at(1.5, 0.6, 1.0), _spot + Vector3.UP * 0.15, 9.0)
	_fade(_screen.black, 0.0, 2.5)
	if not await _wait(1.8): return
	if not await _say("It was Tick.", 2.2): return
	if not await _say("How long he lay there, no clock could say.", 3.0): return

	# 2. A memory: the Great Clock's hall, long before. Tick walks along the
	#    gears he looks after; the Keeper is at its crank.
	await _fade(_screen.black, 1.0, 0.8)
	if _done: return
	_show_memory(true)
	# From the front-right, so we see his face as he walks along the gears.
	_dolly(_hall_at(1.8, 2.2, 1.8), _hall_at(-2.4, 1.4, -4.0), _hall_at(0.6, 1.6, 0.4), _hall_at(-1.9, 1.3, -3.8), 11.0)
	_fade(_screen.black, 0.0, 1.2)
	_walk(TICK_SPOT + Vector3(1.4, 0, 0), 2.2)
	if not await _say("Long ago, the Keeper of Dawn built him to look after the Great Clock.", 4.4): return
	if not await _say("Tick oiled its gears, wound its small springs, and kept its smallest clocks on time.", 4.8): return
	# His maker, plainly: the Keeper bends over its workbench and winds him up.
	_little_pivot.position = BENCH
	_little.face(Vector3(1, 0, 0.35))
	_bench.visible = true
	_hall.tend(_key(), BENCH + Vector3(-1.15, -BENCH.y, -0.55), deg_to_rad(68.0))
	_winding = true
	_dolly(_hall_at(2.0, 2.0, 2.0), _hall_at(-1.6, 2.3, -2.9), _hall_at(1.4, 1.9, 1.3), _hall_at(-1.5, 2.25, -2.9), 7.0)
	if not await _say("He had no time of his own. Only the key on his back, and whatever the Keeper wound into it.", 5.4): return

	# 3. The day it broke. From behind Tick: the lamps go out, and a figure
	#    (only a dark cloak: Tick never saw who) turns the clock backwards, faster
	#    and faster. Tick runs to stop it. The big gear snaps, and a splinter
	#    of the clock's spring flies straight into his chest.
	_winding = false
	_bench.visible = false
	_hall.tend(null)
	_hall.stranger = true
	_little_pivot.position = TICK_SPOT + Vector3(1.4, 0, 0)
	_cam_xf = _look(_hall_at(-5.6, 1.3, -0.6), _hall_at(3.0, 2.4, -4.0))
	_dolly(_hall_at(-5.6, 1.3, -0.6), _hall_at(3.0, 2.4, -4.0), _hall_at(-5.0, 1.5, -0.2), _hall_at(3.6, 2.6, -4.2), 8.0)
	_little.face(Vector3(1, 0, 0))     # turns to the Keeper
	var t := create_tween()
	t.tween_property(_hall, "frenzy", 1.0, 7.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_hall.reverse = true
	if not await _say("On the day the clock broke, Tick was at the foot of the gears when the lamps went out.", 4.2): return
	_walk(TICK_SPOT + Vector3(3.6, 0, 0), 1.2)
	if not await _say("Someone was at the crank, turning it backwards. Tick ran to stop them...", 3.2): return
	if not await _wait(0.2): return
	# "...too late." lands on the snap and stays up through the white flash
	# (not awaited: the strike plays at the same time).
	_screen.say("...too late.", 1.3)
	await _strike()
	if _done: return

	# 4. White, then the gorge again, close on his chest: the splinter lights
	#    up (it's the glow in his chest, and his rewind meter), and his pieces
	#    fly back together, the way they do when you rewind after a fall.
	_show_memory(false)
	var chest := _body_part()
	var front := _chest_front()
	_cam_xf = _look(chest + front * 1.1 + Vector3.UP * 0.5, chest)
	_dolly(chest + front * 1.1 + Vector3.UP * 0.5, chest, chest + front * 0.75 + Vector3.UP * 0.35, chest, 7.0)
	_fade(_screen.white, 0.0, 1.6)
	if not await _wait(0.8): return
	var fill := create_tween()
	fill.tween_property(TimeManager, "meter", TimeManager.METER_MAX, 4.0).set_trans(Tween.TRANS_SINE)
	Sfx.play("charge", -6.0, 0.0)
	if not await _say("A splinter of the Great Clock's spring had struck him, and stayed: three seconds of time, wound up tight.", 5.6): return
	_ticking = false
	Sfx.play("rewind_start", -2.0, 0.0)
	_anim.reassemble(1.4)
	_dolly(_cam_xf.origin, chest, _at(2.6, 1.3, 2.4), _spot + Vector3.UP * 0.7, 2.4)
	if not await _say("Three seconds isn't much. But it's enough to undo a mistake.", 4.0): return

	# 5. The goal: low behind Tick, looking up the gorge at the ruined tower.
	var clock := _clock_position()
	_dolly(_cam_xf.origin, _spot + Vector3.UP * 0.7, _at(0.9, 0.5, -2.4), clock, 6.0)
	if not await _wait(1.0): return
	if not await _say("Up there, the Keepers had sealed their hours away in gold, where time couldn't touch them.", 5.0): return
	if not await _say("The Keeper of Dawn was never seen again.", 3.0): return
	if not await _say("Someone has to climb back up, mend the Great Clock, and find out who broke it.", 5.0): return
	if not await _say("Tick was built to keep the clock wound. So off he went.", 3.6): return

	# 6. The hand-over: glide into the player's own camera while the bars
	#    slide away, then give the controls back.
	await _hand_over(2.4)


## Put Tick back together and the memory away (also when skipped).
func _cleanup() -> void:
	if _anim.is_exploded():
		_anim.reassemble(0.3)
	_show_memory(false)


# ================================================================= every frame

func _process(delta: float) -> void:
	if _done or _hall == null:
		return
	var memory := _hall.visible
	_shake = 0.18 * _hall.frenzy * _hall.frenzy if memory else 0.0
	_ticks(delta, memory)
	if _winding:
		# The key turns under the Keeper's hand, click by click.
		_winding_t += delta
		_key().rotate_object_local(Vector3.BACK, 4.0 * delta)
		if _winding_t > 0.35:
			_winding_t = 0.0
			Sfx.play("tick", -14.0, 0.1)
	super._process(delta)


## In the memory, the Great Clock ticks (faster and faster, as in the
## opening). In the gorge, only Tick does: faint, once a second, until the
## splinter wakes him up.
func _ticks(delta: float, memory: bool) -> void:
	_tick_wait -= delta
	if _tick_wait > 0.0:
		return
	if memory and _hall.gears.running:
		_tick_wait = 1.0 / minf(pow(30.0, _hall.frenzy), 25.0)
		Sfx.play("tick", -10.0 + 6.0 * _hall.frenzy, 0.0)
	elif not memory and _ticking:
		_tick_wait = 1.0
		Sfx.play("tick", -18.0, 0.0)


# ================================================================= events

## Tick's pieces, lying where we want them on the stones: all in front of
## where he starts (the platform's back edge is only a metre behind him), his
## chest on its back with the glass turned up towards the camera's side.
func _scatter_tick() -> void:
	# [right, up, ahead (metres)], [how far it's turned (degrees): x, y, z]
	var places: Array[Transform3D] = []
	var facing := atan2(-_fwd.x, -_fwd.z)
	for p: Array in [
			[Vector3(0.0, 0.12, 0.3), Vector3(-60, 90, 0)],        # Body
			[Vector3(-0.55, 0.12, 0.75), Vector3(-20, 130, 35)],   # Head
			[Vector3(0.5, 0.12, 0.95), Vector3(80, 20, 0)],        # ArmL
			[Vector3(-0.75, 0.12, 0.05), Vector3(85, -60, 0)],     # ArmR
			[Vector3(0.7, 0.12, 0.2), Vector3(90, 110, 0)],        # LegL
			[Vector3(-0.15, 0.12, 1.2), Vector3(85, 40, 0)]]:      # LegR
		var turn := Vector3(deg_to_rad(p[1].x), deg_to_rad(p[1].y) + facing, deg_to_rad(p[1].z))
		places.append(Transform3D(Basis.from_euler(turn), _at(p[0].x, p[0].y, p[0].z)))
	_anim.scatter(places)


## The gear snaps, the splinter flies into Tick's chest, he's knocked back,
## his chest lights up for the first time, and everything goes white.
func _strike() -> void:
	Sfx.play("snap", 2.0, 0.0)
	Sfx.play("boss_down", -2.0, 0.0)
	_hall.snap()
	_hall.frenzy = 0.0
	_shake = 0.0
	var from := _hall.crown.global_position
	var chest := _little.global_position + Vector3.UP * 0.75
	var colour := _little_glow.emission
	var shard := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.06, 0.06, 0.5)
	shard.mesh = bar
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour.lightened(0.4)
	m.disable_fog = true
	shard.material_override = m
	_hall.add_child(shard)
	shard.global_position = from
	shard.look_at(chest, Vector3.UP)
	var fly := create_tween()
	fly.tween_property(shard, "global_position", chest, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await fly.finished
	if _done: return
	shard.queue_free()
	Sfx.play("death", -2.0, 0.0)
	ClockHall.burst(_hall, chest, colour.lightened(0.3), 40, 6.0, 0.08)
	_little_glow.emission_energy_multiplier = 6.0
	_little_glow.albedo_color = colour
	# Knocked flat on his back (he faces +X, so "back" tilts towards -X).
	var fall := create_tween().set_parallel()
	fall.tween_property(_little_pivot, "rotation:z", 1.35, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(_little_pivot, "position:x", _little_pivot.position.x - 0.9, 0.35)
	if not await _wait(0.25): return
	await _fade(_screen.white, 1.0, 0.12)
	await _wait(0.6)


## Little Tick walks to `to` (hall space) over `time` seconds.
func _walk(to: Vector3, time: float) -> void:
	_little.face(to - _little_pivot.position)
	_little.speed = _little_pivot.position.distance_to(to) / time
	var t := create_tween()
	t.tween_property(_little_pivot, "position", to, time)
	t.tween_callback(func() -> void: _little.speed = 0.0)


# ================================================================= the sets

## The memory: the opening's hall, faded, with little Tick standing at the
## foot of the gears. His chest glass is dark: he has no time of his own yet.
func _build_memory() -> void:
	_hall = ClockHall.new()
	_hall.position = MEMORY_AT
	_hall.visible = false
	add_child(_hall)
	# A memory: the same hall, with most of its colour drained.
	_memory_env = _hall.environment.duplicate()
	_memory_env.adjustment_enabled = true
	_memory_env.adjustment_saturation = 0.45
	_memory_env.adjustment_contrast = 1.1
	_memory_env.ambient_light_energy = 0.8
	# A soft warm light where Tick works, so he doesn't vanish in the dark.
	var spot := OmniLight3D.new()
	spot.position = TICK_SPOT + Vector3(2.5, 3.0, 2.5)
	spot.omni_range = 8.0
	spot.light_energy = 1.6
	spot.light_color = ClockHall.DAWN
	_hall.add_child(spot)

	# The Keeper's workbench: without it Tick's key is below its reach.
	_bench = Node3D.new()
	_bench.visible = false
	_hall.add_child(_bench)
	var wood := MapProps.mat(Color(0.36, 0.25, 0.18), 0.0, 0.0, 0.8)
	_bench.add_child(MapProps.box(Vector3(1.5, 0.14, 1.1), wood, BENCH - Vector3(0, 0.07, 0)))
	for x in [-0.62, 0.62]:
		for z in [-0.42, 0.42]:
			_bench.add_child(MapProps.box(Vector3(0.12, BENCH.y - 0.14, 0.12), wood, BENCH + Vector3(x, -(BENCH.y + 0.14) / 2.0, z)))

	_little_pivot = Node3D.new()
	_little_pivot.position = TICK_SPOT
	_hall.add_child(_little_pivot)
	_little = MapTick.new()
	_little_pivot.add_child(_little)
	# His own copy of the glow material (the shared one is also the world
	# map's Tick's), switched off.
	for mi: MeshInstance3D in _little.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat and mat.resource_name == "TimeGlow":
				if _little_glow == null:
					_little_glow = mat.duplicate()
					_little_glow.emission_enabled = true
					_little_glow.emission_energy_multiplier = 0.0
					_little_glow.albedo_color = Color(0.05, 0.07, 0.1)
				mi.set_surface_override_material(i, _little_glow)
	if _little_glow == null:            # no glow surface found: keep the code safe
		_little_glow = StandardMaterial3D.new()
		_little_glow.emission = Color(0.4, 0.85, 1.0)


func _show_memory(on: bool) -> void:
	_hall.visible = on
	if _sun:
		_sun.visible = not on
	_cam.environment = _memory_env if on else null


# ================================================================= places

## The wind-up key on little Tick's back.
func _key() -> Node3D:
	return _little.find_child("WindKey", true, false) as Node3D


## A point near Tick in the gorge: `side` metres to his right, `up` metres up,
## `ahead` metres in front of him (negative = behind).
func _at(side: float, up: float, ahead: float) -> Vector3:
	return _spot + _right * side + Vector3.UP * up + _fwd * ahead


## A point in the memory hall (hall coordinates, like ClockHall's own).
func _hall_at(x: float, y: float, z: float) -> Vector3:
	return MEMORY_AT + Vector3(x, y, z)


## Where Tick's chest piece is now (it may be lying anywhere near).
func _body_part() -> Vector3:
	var body := _player.body_pivot.find_child("Body", true, false) as Node3D
	return body.global_position if body else _spot + Vector3.UP * 0.6


## Which way the chest piece's glass faces, as it lies: the camera goes on
## that side. Tick's parts face their local +Z. Lying face down, we settle for
## his side.
func _chest_front() -> Vector3:
	var body := _player.body_pivot.find_child("Body", true, false) as Node3D
	if body == null:
		return _fwd
	var dir := body.global_basis.z.normalized()
	dir.y = maxf(dir.y, 0.0)              # never from under the stones
	if Vector2(dir.x, dir.z).length() < 0.3:
		dir = _right                      # facing straight up or down: from the side
	return Vector3(dir.x, 0.0, dir.z).normalized()


## The ruined tower's clock face, up the gorge (or just "up ahead").
func _clock_position() -> Vector3:
	var scenery := _level.get_node_or_null("Scenery") as Scenery
	if scenery and scenery.tower_position != Vector3.INF:
		return scenery.tower_position + Vector3(0, 78.5, 6.6)
	return _spot + _fwd * 120.0 + Vector3.UP * 60.0
