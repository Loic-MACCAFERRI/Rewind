class_name WorldArrival
extends LevelCutscene
## The base for the cutscenes that open a new world, the first time its first
## level starts (see "story" in GameState.LEVELS): from one world to the next,
## after its boss. Each world's own script (MidnightArrival, ...) only says
## which world we come from and what the narrator says; this base stages it,
## always the same way, so the four of them feel like chapters of one story:
##
##   1. Looking up from where Tick will appear. The sky is still the LAST
##      world's, and it blends into this one's (sky, fog, light) while the
##      narrator says what the last boss's defeat changed.
##   2. An hour gate (the exit ring of every level: a door to the next moment)
##      opens where Tick starts; he steps out, and it shrinks away.
##   3. Up and out over the new land, for what this world is.
##   4. Far ahead (the moon, the gears, the eclipse...), and the last line,
##      which points at what's waiting at the end of this world. Then the
##      camera glides down into the player's own, and you play.
##
## The High Noon arrival (NoonArrival) came first and does more (the sun
## climbs across the sky), so it has its own script.
##
## The level's own sky and sun are put back exactly as they were at the end,
## or when skipped (_cleanup).

const GATE := preload("res://scenes/objects/goal_portal.tscn")

## Which world we come from (an index into GameState.WORLDS): its sky is the
## one we start under. Set by each world's script.
var prev_world := 0

var _gate: Node3D
var _clue: Node3D                  ## what the "clue" shot looks at, if there is one
var _env_node: WorldEnvironment
var _env_saved: Environment        ## the level's own Environment, put back at the end
var _env: Environment              ## the copy we blend from the last world to this one
var _sky: ProceduralSkyMaterial
var _sun_colour_saved := Color.WHITE
var _sun_energy_saved := 1.0
var _from := {}                    ## the last world's sky, fog and sun
var _to := {}                      ## this one's (the level's own)
var _start := Vector3.ZERO         ## where Tick starts (the gate's place)
var blend := 0.0:                  ## 0 = the last world's sky, 1 = this one's (tweened)
	set(v):
		blend = v
		_apply_blend()


## What the narrator says, in four parts (one per shot): each a list of
## [line, seconds on screen]. Override it.
##   "sky":  under the changing sky: what the last boss's defeat did
##   "gate": as Tick steps out of the hour gate
##   "land": over the new land
##   "far":  looking far ahead, at what's waiting
## and, if the world hides a clue about who broke the clock:
##   "clue": over the prop _show_clue builds (between "land" and "far")
func _lines() -> Dictionary:
	return {"sky": [], "gate": [], "land": [], "far": []}


func _setup() -> void:
	_start = _player.global_position
	_build_sky()
	_build_gate()
	_player.body_pivot.visible = false     # he's still on his way through the gate
	_player.ground_marker.visible = false


func _run() -> void:
	var lines := _lines()
	# 1. Looking up from the ground, ahead and a little to the side, while the
	#    sky turns from the last world's to this one's.
	var eye := _start + Vector3(0.0, 1.2, 0.0)
	_dolly(eye, eye + Vector3(1.5, 4.0, -10.0), eye + Vector3(0, 0.3, 0), eye + Vector3(0.5, 5.5, -10.0), 9.0)
	_fade(_screen.black, 0.0, 2.0)
	if not await _wait(1.2): return
	create_tween().tween_property(self, "blend", 1.0, 6.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not await _say_all(lines.sky): return

	# 2. Tick steps out of the hour gate.
	var front := _start + Vector3(1.6, 1.0, -4.8)
	_dolly(front, _start + Vector3(0, 1.4, 0), front + Vector3(0.4, 0.1, 0.6), _start + Vector3(0, 1.1, 0), 7.0)
	if not await _wait(0.6): return
	_open_gate()
	if not await _wait(0.4): return
	_walk_player(Vector3.FORWARD, 0.3, 1.0)
	if not await _say_all(lines.gate): return
	_close_gate()

	# 3. Up and out over the new land.
	var here := _player.global_position
	_dolly(here + Vector3(-2.5, 2.5, 5.0), here + Vector3(0, 1.5, -20), here + Vector3(-4.0, 9.0, 9.0), here + Vector3(0, 0, -45), 11.0)
	if not await _say_all(lines.land): return
	if lines.has("clue"):
		_clue = Node3D.new()
		_level.add_child(_clue)
		_show_clue(here)
		if not await _say_all(lines.clue): return
		_hide_clue()

	# 4. Far ahead, zoomed in like a telephoto lens; the hand-over eases the
	#    zoom back to the player's own.
	# (After a clue we start again from up high, where shot 3 ended: the clue's
	# own camera is near the floor, and gliding on from there goes through it.)
	var from := here + Vector3(-4.0, 9.0, 9.0) if lines.has("clue") else _cam_xf.origin
	var far := from + _ahead() * 200.0
	_dolly(from, from + _ahead() * 30.0 + Vector3.DOWN * 4.0, from + Vector3(0, -2.0, -6.0), far, 6.0)
	create_tween().tween_property(_cam, "fov", 30.0, 4.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not await _say_all(lines.far): return
	await _hand_over(2.4)


## Build the clue under `_clue`, near `here` (where Tick stands), and point the
## camera at it. Override it in a world that has "clue" lines.
func _show_clue(_here: Vector3) -> void:
	pass


## Take the clue away again, before the next shot.
func _hide_clue() -> void:
	if is_instance_valid(_clue):
		_clue.queue_free()


## The Great Clock's crank, lying in the world: a toothed wheel on a stand,
## with the bar the Keeper held. It faces +Z, about 1.6 m tall.
func _crank() -> Node3D:
	var root := Node3D.new()
	var iron := MapProps.mat(Color(0.24, 0.21, 0.22), 0.0, 0.6, 0.45)
	var brass := MapProps.mat(Color(0.75, 0.56, 0.3), 0.0, 0.7, 0.3)
	root.add_child(MapProps.box(Vector3(0.9, 0.12, 0.6), iron, Vector3(0, 0.06, -0.1)))
	root.add_child(MapProps.box(Vector3(0.2, 0.95, 0.2), iron, Vector3(0, 0.5, -0.2)))
	var wheel := Node3D.new()
	wheel.position = Vector3(0, 0.95, 0)
	wheel.rotation.z = 0.5
	root.add_child(wheel)
	var disc := MapProps.cyl(0.5, 0.14, iron)
	disc.rotation.x = PI / 2.0
	wheel.add_child(disc)
	for k in 10:
		var a := TAU * k / 10.0
		var tooth := MapProps.box(Vector3(0.16, 0.2, 0.14), iron, Vector3(sin(a), cos(a), 0) * 0.56)
		tooth.rotation.z = -a
		wheel.add_child(tooth)
	var bar := MapProps.cyl(0.06, 0.6, brass, Vector3(0.34, 0, 0.35))
	bar.rotation.x = PI / 2.0
	wheel.add_child(bar)
	return root


## Say each [line, seconds] in turn. False if skipped meanwhile.
func _say_all(lines: Array) -> bool:
	for l: Array in lines:
		if not await _say(l[0], l[1]):
			return false
	return true


## Where to look in shot 4: towards the world's sky landmark (Scenery's
## `_sky_dir`: the moon, the gears, the eclipse), a little above the horizon,
## or straight down the level if there's none.
func _ahead() -> Vector3:
	var dir := Vector3(0, 0.12, -1)
	if _scenery and _scenery.get("_sky_dir") is Vector3:
		var d: Vector3 = _scenery.get("_sky_dir")
		if d.length() > 0.1 and d.z < 0.0:
			dir = Vector3(d.x, clampf(d.y, 0.05, 0.35), d.z)
	return dir.normalized()


## Put the level's own sky and sun back, Tick in sight, and the gate away.
func _cleanup() -> void:
	_player.body_pivot.visible = true
	_player.ground_marker.visible = true
	if _env_node and _env_saved:
		_env_node.environment = _env_saved
	if _sun:
		_sun.light_color = _sun_colour_saved
		_sun.light_energy = _sun_energy_saved
	if is_instance_valid(_gate):
		_gate.queue_free()
	_hide_clue()


# ================================================================= the sky

## Copy the level's Environment so we can change it, and note the last
## world's look and this one's (the same values the world map blends between).
func _build_sky() -> void:
	_env_node = _level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _env_node == null or _sun == null or not _env_node.environment.sky \
			or not _env_node.environment.sky.sky_material is ProceduralSkyMaterial:
		return
	_env_saved = _env_node.environment
	_env = _env_saved.duplicate(true)
	_sky = _env.sky.sky_material as ProceduralSkyMaterial
	_env_node.environment = _env
	_sun_colour_saved = _sun.light_color
	_sun_energy_saved = _sun.light_energy
	var theme: Dictionary = MapWorld.THEMES[prev_world]
	_from = look_of(load(theme.env), theme)
	_to = look_of(_env_saved, {"sun": _sun_colour_saved, "energy": _sun_energy_saved})
	blend = 0.0


## A world's look, as plain numbers we can blend: its sky, fog, ambient light
## and sun. (Static, so the opening can use it too: it turns First Light's sky
## into the eclipse's.)
static func look_of(env: Environment, theme: Dictionary) -> Dictionary:
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	return {"top": sky.sky_top_color, "horizon": sky.sky_horizon_color,
		"ground": sky.ground_horizon_color, "bottom": sky.ground_bottom_color,
		"fog": env.fog_light_color, "ambient": env.ambient_light_color,
		"ambient_energy": env.ambient_light_energy, "sun": theme.sun, "energy": theme.energy}


func _apply_blend() -> void:
	if _sky:
		blend_look(_env, _sun, _from, _to, blend)


## Set a sky and a sun somewhere between two looks (t: 0 = from .. 1 = to).
static func blend_look(env: Environment, sun: DirectionalLight3D, from: Dictionary, to: Dictionary, t: float) -> void:
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = (from.top as Color).lerp(to.top, t)
	sky.sky_horizon_color = (from.horizon as Color).lerp(to.horizon, t)
	sky.ground_horizon_color = (from.ground as Color).lerp(to.ground, t)
	sky.ground_bottom_color = (from.bottom as Color).lerp(to.bottom, t)
	env.fog_light_color = (from.fog as Color).lerp(to.fog, t)
	env.ambient_light_color = (from.ambient as Color).lerp(to.ambient, t)
	env.ambient_light_energy = lerpf(from.ambient_energy, to.ambient_energy, t)
	sun.light_color = (from.sun as Color).lerp(to.sun, t)
	sun.light_energy = lerpf(from.energy, to.energy, t)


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
