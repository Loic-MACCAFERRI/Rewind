class_name NoonArrival
extends LevelCutscene
## Arriving at High Noon: plays the first time level 2-1 starts, right after
## the Regulator (see "story" in GameState.LEVELS). It explains why Tick goes
## from a misty gorge at dawn straight to a desert at noon.
##
## The answer (see LORE.md, "From First Light to High Noon"):
##   - With the Regulator stopped, the dawn lets go and the sun climbs, for
##     the first time since the clock broke. The whole morning flies past in a
##     moment, because its hours were lost when the day shattered...
##   - ...and at noon the sun stops again. The exit Tick took was an hour
##     gate (the purple ring at the end of every level: a door to the next
##     moment). It set him down in the next piece of the day still whole:
##     High Noon.
##   - Here the sun hasn't moved since the break. An hour that never ends has
##     baked the land to sand and dried its rivers: that's why it's a desert.
##   - Far down the canyon, something holds the sun in place: the Sundial
##     Sentinel, World 2's boss, whose arena you can see in the distance.
##
## How it's staged:
##   1. Looking up from the sand, the sky is still First Light's (the dawn
##      Environment and sun) and the sun is low. Then the sky and sun blend
##      to High Noon's, the sun climbing overhead (like crossing a bridge on
##      the world map, but much faster), and stops with a heavy tick.
##   2. An hour gate stands where Tick starts. It flashes, he steps out of
##      it, and it shrinks away behind him.
##   3. A wide view down the canyon, then the Sentinel's arena far ahead.
##
## The level's own Environment and sun are put back exactly as they were at
## the end (or when skipped).

const GATE := preload("res://scenes/objects/goal_portal.tscn")
const DAWN_ENV := preload("res://environment/default_env.tres")

var _gate: Node3D
var _env_node: WorldEnvironment
var _env_saved: Environment        ## the level's own Environment, put back at the end
var _env: Environment              ## the copy we blend from dawn to noon
var _sky: ProceduralSkyMaterial
var _sun_saved := Transform3D()
var _sun_colour_saved := Color.WHITE
var _sun_energy_saved := 1.0
var _dawn := {}                    ## First Light's sky, fog and sun
var _noon := {}                    ## High Noon's (this level's own)
var _sun_low := Vector3.ZERO       ## where the sun starts: low, ahead
var _sun_high := Vector3.ZERO      ## where the level's sun is: high overhead
var _start := Vector3.ZERO         ## where Tick starts (the gate's place)
var _follow_sun := true            ## shot 1: the camera looks up after the sun
var day := 0.0:                    ## 0 = dawn, 1 = noon (tweened)
	set(v):
		day = v
		_apply_day()


func _setup() -> void:
	_start = _player.global_position
	_build_sky()
	_build_gate()
	_player.body_pivot.visible = false     # he's still on his way through the gate
	_player.ground_marker.visible = false


func _run() -> void:
	# 1. Looking up from the sand at a dawn sky. The sun climbs to noon...
	var ahead := _start + Vector3(0, 1.2, 0)
	_cam_xf = _look(ahead, ahead + _sun_low * 10.0 + Vector3.UP * 1.5)
	_fade(_screen.black, 0.0, 2.0)
	if not await _wait(1.2): return
	if not await _say("With the Regulator stopped, the dawn let go at last, and the sun began to climb.", 4.6): return
	var climb := create_tween()
	climb.tween_property(self, "day", 1.0, 6.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not await _say("The whole morning flew past in a moment. Its hours had been lost when the day shattered...", 5.2): return
	if not await _wait(0.3): return
	# ...and stops, with one heavy tick.
	Sfx.play("tick", 4.0, 0.0)
	_shake = 0.05
	create_tween().tween_property(self, "_shake", 0.0, 0.5)
	if not await _say("...and at noon, it met a sun that would not move.", 3.2): return

	# 2. Tick steps out of the hour gate.
	_follow_sun = false
	var front := _start + Vector3(1.6, 1.0, -4.8)
	_dolly(front, _start + Vector3(0, 1.4, 0), front + Vector3(0.4, 0.1, 0.6), _start + Vector3(0, 1.1, 0), 7.0)
	if not await _wait(0.6): return
	_open_gate()
	if not await _wait(0.4): return
	_walk_player(Vector3.FORWARD, 0.3, 1.0)
	if not await _say("The hour gate had carried Tick on, to the next piece of the broken day still in one piece: High Noon.", 5.4): return
	_close_gate()

	# 3. Up and out over the canyon.
	var here := _player.global_position
	_dolly(here + Vector3(-2.5, 2.5, 5.0), here + Vector3(0, 1.5, -20), here + Vector3(-4.0, 9.0, 9.0), here + Vector3(0, 0, -45), 11.0)
	if not await _say("An hour that never ends had baked the land to sand, and dried every river to dust.", 5.0): return

	# 4. Far down the canyon: the Sundial Sentinel's arena.
	var far := _landmark()
	var eye := _cam_xf.origin
	_dolly(eye, eye + (far - eye).normalized() * 30.0 + Vector3.DOWN * 4.0, eye + Vector3(0, -2.0, -6.0), far, 6.0)
	# It's 150 m past the exit, so zoom in on it, like a telephoto lens: a
	# narrower field of view. The hand-over eases it back to the player's.
	create_tween().tween_property(_cam, "fov", 16.0, 4.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not await _say("And far down the canyon, something was holding the sun in place.", 4.4): return
	# Why Tick doesn't just climb the tower now: this is the plan for the game.
	if not await _say("The clock couldn't be mended while its hours were held. So Tick would free them, one by one.", 5.4): return
	await _hand_over(2.4)


## Put the level's own sky and sun back, Tick in sight, and the gate away.
func _cleanup() -> void:
	_player.body_pivot.visible = true
	_player.ground_marker.visible = true
	if _env_node:
		_env_node.environment = _env_saved
	if _sun:
		_sun.global_transform = _sun_saved
		_sun.light_color = _sun_colour_saved
		_sun.light_energy = _sun_energy_saved
	if is_instance_valid(_gate):
		_gate.queue_free()


# ================================================================= the sky

## Copy the level's Environment so we can change it, and note First Light's
## and High Noon's looks (the same values the world map blends between).
func _build_sky() -> void:
	_env_node = _level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _env_node == null or _sun == null:
		return
	_env_saved = _env_node.environment
	_env = _env_saved.duplicate(true)
	_sky = _env.sky.sky_material as ProceduralSkyMaterial
	_env_node.environment = _env
	_sun_saved = _sun.global_transform
	_sun_colour_saved = _sun.light_color
	_sun_energy_saved = _sun.light_energy
	_dawn = _look_of(DAWN_ENV, MapWorld.THEMES[0])
	_noon = _look_of(_env_saved, MapWorld.THEMES[1])
	_noon.sun = _sun_colour_saved
	_noon.energy = _sun_energy_saved
	# A light shines along its -Z, so the sun is seen towards its +Z.
	_sun_high = _sun_saved.basis.z.normalized()
	_sun_low = Vector3(0.35, 0.12, -1.0).normalized()   # low, ahead and a bit to the right
	day = 0.0


func _look_of(env: Environment, theme: Dictionary) -> Dictionary:
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	return {"top": sky.sky_top_color, "horizon": sky.sky_horizon_color,
		"ground": sky.ground_horizon_color, "fog": env.fog_light_color,
		"ambient": env.ambient_light_energy, "sun": theme.sun, "energy": theme.energy}


## Blend the sky, fog and sun from dawn (day = 0) to noon (day = 1), and
## move the sun from low ahead to high overhead along the arc between them.
func _apply_day() -> void:
	if _sky == null:
		return
	var t := day
	_sky.sky_top_color = (_dawn.top as Color).lerp(_noon.top, t)
	_sky.sky_horizon_color = (_dawn.horizon as Color).lerp(_noon.horizon, t)
	_sky.ground_horizon_color = (_dawn.ground as Color).lerp(_noon.ground, t)
	_env.fog_light_color = (_dawn.fog as Color).lerp(_noon.fog, t)
	_env.ambient_light_energy = lerpf(_dawn.ambient, _noon.ambient, t)
	_sun.light_color = (_dawn.sun as Color).lerp(_noon.sun, t)
	_sun.light_energy = lerpf(_dawn.energy, _noon.energy, t)
	var dir := _sun_low.slerp(_sun_high, t)
	# The light points away from the sun: its -Z looks along -dir.
	_sun.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.BACK), _sun.global_position)
	# The camera follows the sun up while it's on screen (shot 1).
	if _follow_sun and not _done:
		var eye := _start + Vector3(0, 1.2, 0)
		var look := dir
		look.y = minf(look.y, 0.75)        # never straight up: keep some land in the frame
		_cam_xf = _look(eye, eye + look.normalized() * 10.0 + Vector3.UP * 1.5 * (1.0 - t))


# ================================================================= the gate

## An hour gate where Tick starts: the level exit's ring, switched off (it
## mustn't end the level) and closed (scaled to nothing) until it opens.
func _build_gate() -> void:
	_gate = GATE.instantiate()
	(_gate as Area3D).monitoring = false
	_gate.set("solid", false)              # it opens where Tick stands: no solid base under him
	_gate.set("_done", true)               # even if something enters it: never finish the level
	_level.add_child(_gate)
	_gate.global_position = _start
	_gate.scale = Vector3(1, 0.01, 1)


func _open_gate() -> void:
	Sfx.play("goal", -2.0, 0.0)
	var t := create_tween()
	t.tween_property(_gate, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ClockHall.burst(_level, _start + Vector3(0, 1.75, 0), Color(0.75, 0.5, 1.0), 40, 5.0, 0.08)
	_player.body_pivot.visible = true
	_player.ground_marker.visible = true


func _close_gate() -> void:
	var t := create_tween()
	t.tween_property(_gate, "scale", Vector3(0.01, 0.01, 0.01), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(_gate.queue_free)


## Where the Sentinel's arena stands, or just far down the canyon.
func _landmark() -> Vector3:
	if _scenery and _scenery.landmark_position != Vector3.INF:
		return _scenery.landmark_position + Vector3(0, 10, 0)
	return _start + Vector3(0, 10, -150)
