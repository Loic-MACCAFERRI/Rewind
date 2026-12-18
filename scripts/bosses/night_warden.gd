class_name NightWarden
extends Node3D
## THE NIGHT WARDEN, World 3's boss: the Keeper of the Night. It stands in the
## middle of a round courtyard, and its head is a lantern of moonlight that
## sweeps a beam round and round, like a lighthouse. It sees only what its
## light touches (LORE.md: "it can see you only under the moon").
##
## Put this node at the centre of the courtyard, at floor height. Like the other
## bosses it builds everything in code: the floor, the pillars, the rim, the
## Warden itself, its beam and the three crystals.
##
## How the fight works
##   - The beam goes round the courtyard. Standing in it fills a "spotted"
##     meter (Tick gets a red glow, the beam turns red); full, and the Warden
##     has caught you. Out of the beam the meter drains again.
##   - Six stone pillars cast real shadows in the beam: behind a pillar you're
##     hidden. Right under the lantern, at the Warden's feet, is dark too
##     (the beam points outwards, never straight down).
##   - One SUNSET CRYSTAL glows at the edge of the courtyard: it holds the last
##     light of High Noon's sunset. Walk into it to pick it up, then carry it to
##     the Warden's feet. But while you carry it, YOU shine: pillars don't
##     hide you any more. Run in the beam's wake.
##   - At its feet, the Warden SWALLOWS the crystal's light (see _swallow):
##     the lantern glows orange and the beam turns faster. That's no hit yet.
##     Now REWIND to before it swallowed: the light is torn back out of the
##     lantern (the Warden is gold, so it can't rewind with you to keep it)
##     and pours into a socket at its feet: one hit. Wait too long (GORGE_TIME,
##     the length of a full rewind) and the light is spent: it seeps back into
##     its crystal on the stand, and you go round again.
##   - Each hit makes the beam faster; from the 2nd phase it can turn back,
##     and in the last one the lantern opens a second beam on its far side.
##   - After 3 crystals the lantern fills with sunset light and goes out, the
##     Warden sinks into the ground, the darkness lifts and the exit rises.
##
## How "in the beam" is worked out (in_beam)
##   The beam is a cone from the lantern: a point is in it if the angle between
##   "lantern to point" and the beam's middle line is less than BEAM_ANGLE.
##   Then a ray is cast from the lantern to the point: if a pillar is in the
##   way, the point is in its shadow. The shadows you SEE are real ones, drawn
##   by the beam's SpotLight3D, so what you see and what the Warden sees match.
##
## How it treats time
##   Like every boss, hits are never undone. The beam rewinds with you: a
##   Rewindable child records its angle and direction, and the crystal you
##   carry, so rewinding to before you picked it up puts it back on its stand.
##   Rewinding to before it swallowed a crystal is how you hit it.
##   The spotted meter empties while you rewind. Dying (and not rewinding)
##   reloads the level, and with it the whole fight, like the other bosses.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Night Warden"
@export var goal: NodePath                    ## hidden exit, shown once beaten
@export var defeat_caption := "lantern out"   ## shown on the boss bar when beaten

## While true (its introduction cutscene), the beam turns slowly and sees nobody.
var calm := false

const MAX_HITS := 3
## Per phase (one phase per hit taken): how fast the beam turns (degrees/s),
## whether it can turn back, and how many beams the lantern has.
const PHASES := [
	{"turn": 46.0, "reverse": false, "beams": 1},
	{"turn": 60.0, "reverse": true, "beams": 1},
	{"turn": 50.0, "reverse": true, "beams": 2},
]
const SEEN_TIME := 0.55       ## seconds in the beam before you're caught
const UNSEEN_RATE := 1.2      ## how fast the meter drains out of the beam (per second)
const START_DELAY := 2.5      ## the lantern lights up before it starts to turn

const FLOOR_R := 14.0         ## the courtyard (you fight on it)
const RIM_R := 15.0           ## the wall round it
const LANTERN_Y := 8.5        ## the lantern's height: the beam comes from here
const BEAM_PITCH := 45.0      ## the beam's middle line, degrees below the horizon...
const BEAM_ANGLE := 16.0      ## ...and the cone's half-width (degrees)
const PILLAR_R := 8.0         ## the pillars stand on this circle...
const PILLAR_SIZE := 1.4      ## ...this wide...
const PILLAR_H := 3.2         ## ...and this tall (shadow reaches about 12.8 m out)
const CRYSTAL_R := 12.3       ## the crystals' stands, near the edge
const BODY_R := 1.5           ## the Warden's cloak at the bottom (its collision)
const DELIVER_R := 2.9        ## this close to the centre with a crystal: a hit
const PICK_R := 1.1           ## this close to a glowing crystal: you pick it up
const GORGE_TIME := 3.0       ## how long a swallowed light can still be torn back out
const GORGE_TURN := 1.5       ## the beam turns this much faster meanwhile
const SWALLOW_TIME := 0.5     ## the swallow's little animation (camera locked meanwhile)

const MOON_BLUE := Color(0.72, 0.84, 1.0)
const ALARM_RED := Color(1.0, 0.3, 0.28)
const SUNSET := Color(1.0, 0.62, 0.3)
const MAT_GOLD := preload("res://materials/gold.tres")

var hits := 0
var is_defeated := false      ## the fight is over (no more danger)
var is_finished := false      ## ...and the defeat is done, exit open
var spotted := 0.0            ## 0..1: how close the Warden is to catching you

var _angle := PI / 2.0        ## where beam 0 points, round the courtyard (0 = +X)
var _dir := 1.0               ## 1 or -1: which way it turns
var _turn_speed := 0.0        ## degrees/s, eases towards the phase's speed
var _timer := START_DELAY
var _reverse_in := 4.0        ## seconds until it may turn back (phases 2 and 3)
var _target := -1             ## the glowing crystal (-1 = none)
var _carrying := -1           ## the crystal Tick carries (-1 = none)
var _swallowed := -1          ## the crystal whose light is in the lantern (-1 = none)
var _gorge := 0.0             ## seconds left before that light is spent
var _full := false            ## the light has reached the lantern (orange, faster)
var _swallowing := false      ## the swallow animation is playing (see _play_swallow)
var _flying_light: Node3D     ## the crystal flying up into the lantern meanwhile
var _used: Array[bool] = [false, false, false]
var _was_seen := false        ## for the "spotted" sound, once per spotting
var _started := false         ## the first crystal has lit up

# Built in _ready:
var _head: Node3D             ## turns with beam 0: the lantern, its shutter and the beams
var _beams: Array[Node3D] = []        ## one pivot per beam (light + visible cone)
var _lights: Array[SpotLight3D] = []
var _cone_mat: StandardMaterial3D
var _glass_mat: StandardMaterial3D
var _cloak: Node3D            ## the Warden's body (it sinks when beaten)
var _body: StaticBody3D       ## its collision
var _stands: Array[Vector3] = []          ## where each crystal stands (local)
var _crystals: Array[Node3D] = []         ## the crystals on their stands
var _crystal_mats: Array[StandardMaterial3D] = []
var _sockets: Array[StandardMaterial3D] = []  ## the three at its feet: its health
var _carried: Node3D          ## the crystal over Tick's head while he carries one
var _alarm: OmniLight3D       ## the red glow on Tick while he's being seen
var _env: Environment
var _moon: DirectionalLight3D
var _quake := 0.0
var _home := Vector3.ZERO


func _ready() -> void:
	add_to_group("boss")
	_home = position
	_build_courtyard()
	_build_pillars()
	_build_warden()
	_build_crystals()
	_take_over_sky()
	var history := Rewindable.new()
	history.record_transform = false
	add_child(history)
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)
	# The beam starts pointing away from the entrance (+Z): you begin in the dark.
	_angle = -PI / 2.0
	_aim()
	health_changed.emit(MAX_HITS - hits, MAX_HITS)


func hits_left() -> int:
	return MAX_HITS - hits


## Where crystal `i` stands (world space). Used by the cutscene and the tests.
func crystal_position(i: int) -> Vector3:
	return to_global(_stands[i])


## The crystal glowing now (-1 = none) and the one Tick carries (-1 = none).
func target() -> int:
	return _target


func carrying() -> int:
	return _carrying


## The lantern, in world space.
func lantern_position() -> Vector3:
	return to_global(Vector3(0, LANTERN_Y, 0))


# ---------------------------------------------------------------- the beam

## Direction of beam `k` (world space): out from the lantern at BEAM_PITCH
## below the horizon. Beam 1, when there is one, points the other way.
func beam_dir(k := 0) -> Vector3:
	var a := _angle + k * PI
	var p := deg_to_rad(BEAM_PITCH)
	return Vector3(cos(a) * cos(p), -sin(p), sin(a) * cos(p))


func _beam_count() -> int:
	if calm or is_defeated:
		return 1
	return PHASES[mini(hits, PHASES.size() - 1)].beams


## Is this point (world space) lit by the beam? Pillars hide it unless
## `glowing` (Tick carrying a crystal shines, so the Warden sees him anyway).
func in_beam(p: Vector3, glowing := false) -> bool:
	var from := lantern_position()
	var to_p := p - from
	var lit := false
	for k in _beam_count():
		if to_p.angle_to(beam_dir(k)) < deg_to_rad(BEAM_ANGLE):
			lit = true
	if not lit or glowing:
		return lit
	# Is a pillar in the way? (Only the world: layer 1. Tick and the Warden's
	# own body are left out.)
	var q := PhysicsRayQueryParameters3D.create(from + to_p.normalized() * 1.0, p, 1)
	var ex: Array[RID] = [_body.get_rid()]
	var player := get_tree().get_first_node_in_group("player") as CollisionObject3D
	if player:
		ex.append(player.get_rid())
	q.exclude = ex
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Turn the lantern (and so the beams, its children) to the current angle.
func _aim() -> void:
	if _head:
		_head.rotation.y = -_angle


func _rewind_capture() -> Dictionary:
	return {"angle": _angle, "dir": _dir, "carry": _carrying}


func _rewind_apply(s: Dictionary) -> void:
	if is_defeated:
		return
	_angle = s.angle
	_dir = s.dir
	_aim()
	# The crystal goes back to its stand if you rewind to before you took it
	# (and comes back to you the other way round), unless it's already been used.
	var c: int = s.carry
	if c >= 0 and c == _swallowed:
		# Back to before it swallowed this light: tear it out. (Deferred: we're
		# in the middle of TimeManager's rewind step here.)
		_swallowed = -1
		_used[c] = true
		_tear_out.call_deferred(c)
		return
	if c != _carrying and (c < 0 or not _used[c]):
		_set_carrying(c)


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	_update_quake(delta)
	var player := get_tree().get_first_node_in_group("player") as Player
	_update_carried(player)
	if TimeManager.is_frozen and not TimeManager.is_rewinding:
		return            # Tick is dead, waiting for you to rewind or give up
	if is_defeated:
		return
	if TimeManager.is_rewinding:
		spotted = move_toward(spotted, 0.0, delta * 3.0)
		_show_spotted()
		return            # the Rewindable turns the beam back (_rewind_apply)

	_turn(delta)
	_digest(delta)
	_animate_crystals()
	if not _started and not calm and _timer <= 0.0:
		_started = true
		_pick_target()             # the first crystal lights up as the beam starts turning
	if calm or player == null or player.dead:
		spotted = move_toward(spotted, 0.0, delta * UNSEEN_RATE)
		_show_spotted()
		return

	# Seen? Check Tick's chest and his feet: half behind a pillar still counts.
	var glowing := _carrying >= 0
	var seen := in_beam(player.global_position + Vector3(0, 0.9, 0), glowing) \
			or in_beam(player.global_position + Vector3(0, 0.2, 0), glowing)
	if seen:
		spotted = minf(spotted + delta / SEEN_TIME, 1.0)
		if not _was_seen:
			Sfx.play("spotted", -4.0, 0.0)
	else:
		spotted = maxf(spotted - delta * UNSEEN_RATE, 0.0)
	_was_seen = seen
	_show_spotted()
	if spotted >= 1.0:
		spotted = 0.0
		_was_seen = false
		_show_spotted()
		player.die()
		return
	_check_crystals(player)


## Turn the beam: ease towards the phase's speed, now and then turn back.
func _turn(delta: float) -> void:
	var ph: Dictionary = PHASES[mini(hits, PHASES.size() - 1)]
	var want: float = 12.0 if calm else ph.turn
	if _full:
		want *= GORGE_TURN         # full of stolen light, it hunts harder
	if _timer > 0.0 and not calm:
		_timer -= delta
		want = 0.0
	_turn_speed = move_toward(_turn_speed, want, delta * 40.0)
	if ph.reverse and not calm and _timer <= 0.0:
		_reverse_in -= delta
		if _reverse_in <= 0.0:
			_dir = -_dir
			_turn_speed = 0.0          # it stops, then speeds up the other way
			_reverse_in = randf_range(3.0, 5.5)
			Sfx.play("charge", -8.0, 0.0)
	_angle = wrapf(_angle + deg_to_rad(_turn_speed) * _dir * delta, -PI, PI)
	_aim()


## The spotted meter, shown on the beam (blue -> red) and on Tick (a red glow).
func _show_spotted() -> void:
	var base := SUNSET if _full else MOON_BLUE
	var c := base.lerp(ALARM_RED, spotted)
	for l in _lights:
		l.light_color = c
	_cone_mat.albedo_color = Color(c, 0.06 + 0.08 * spotted)
	_glass_mat.emission = c
	if _alarm:
		_alarm.light_energy = 3.0 * spotted


## Picking up the glowing crystal, and bringing it to the Warden's feet.
func _check_crystals(player: Player) -> void:
	var feet := player.global_position
	if _carrying < 0 and _target >= 0:
		var stand := crystal_position(_target)
		if Vector2(feet.x - stand.x, feet.z - stand.z).length() < PICK_R and absf(feet.y - stand.y) < 1.6:
			_set_carrying(_target)
			Sfx.play("chime")
			GameState.show_hint("You shine now: pillars won't hide you. Run to the Warden's feet!")
	elif _carrying >= 0:
		var c := global_position
		if Vector2(feet.x - c.x, feet.z - c.z).length() < DELIVER_R:
			_swallow()


## Tick carries crystal `k` (-1: none). The crystal leaves its stand and
## floats over his head, glowing; or goes back.
func _set_carrying(k: int) -> void:
	_carrying = k
	for i in _crystals.size():
		_crystals[i].visible = not _used[i] and i != k and i != _swallowed
	_carried.visible = k >= 0


func _update_carried(player: Player) -> void:
	if _carried == null or player == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	_carried.global_position = player.global_position + Vector3(0, 2.15 + 0.08 * sin(t * 3.0), 0)
	_carried.rotation.y = t * 1.5
	if _alarm.get_parent() != player:
		_alarm.reparent(player, false)
		_alarm.position = Vector3(0, 1.2, 0)


func _animate_crystals() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in _crystals.size():
		var lit := i == _target and _carrying != i
		_crystal_mats[i].emission_energy_multiplier = (2.2 + 1.2 * sin(t * 4.0)) if lit else 0.25
		_crystals[i].get_child(0).position.y = 1.35 + (0.12 * sin(t * 2.0) if lit else 0.0)
		_crystals[i].get_child(0).rotation.y = t * (1.2 if lit else 0.2)
		(_crystals[i].get_child(1) as OmniLight3D).light_energy = 2.0 if lit else 0.0


# ---------------------------------------------------------------- hits

## Tick reaches its feet with a crystal: the Warden drinks its light. From
## this frame on, rewinding to before it is a hit (_rewind_apply); the rest is
## the little show in _play_swallow.
func _swallow() -> void:
	var k := _carrying
	var from := _carried.global_position
	_swallowed = k
	_gorge = GORGE_TIME
	_set_carrying(-1)
	_play_swallow(from)


## The swallow, as a half-second shot: the camera cuts to a low view past
## Tick, up at the Warden, and the crystal rises off his head, spinning and
## shrinking, into the lantern, which flares sunset orange as it arrives.
## Tick can't move meanwhile (`locked`, like in a cutscene), and the time
## you have to rewind (GORGE_TIME) only starts counting once it's over, so
## the show never costs you anything. A rewind still works during it.
func _play_swallow(from: Vector3) -> void:
	_swallowing = true
	var player := get_tree().get_first_node_in_group("player") as Player
	var player_cam: Camera3D = player.camera if player else null
	var lantern := lantern_position()
	# The camera: behind and to one side of Tick, low, looking up the Warden.
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	var out := Vector3(0, 0, 1)
	if player:
		player.locked = true
		out = player.global_position - global_position
		out.y = 0.0
		out = out.normalized() if out.length() > 0.1 else Vector3(0, 0, 1)
	var side := out.cross(Vector3.UP)
	# 12 m out and 4.5 m up (above the 3.2 m pillars), aimed at 5.5 m: the
	# lantern (8.5 m) is about 13 degrees above the middle of the picture, a
	# third of the way down the screen, clear of the boss bar and hints at
	# the top; Tick (2.6 m from its feet) is about 22 degrees below. Half
	# the view is 30 degrees, so both fit.
	cam.global_position = global_position + out * 12.0 + side * 2.5 + Vector3(0, 4.5, 0)
	cam.look_at(global_position + Vector3(0, 5.5, 0))
	cam.current = true
	# A slow push in, for the whole shot.
	create_tween().tween_property(cam, "global_position",
			cam.global_position.lerp(global_position + Vector3(0, 4.0, 0), 0.12), SWALLOW_TIME)
	# The crystal flies up into the lantern.
	_flying_light = _carried.duplicate()
	add_child(_flying_light)
	_flying_light.visible = true
	_flying_light.global_position = from
	var rise := create_tween().set_parallel(true)
	rise.tween_property(_flying_light, "global_position", lantern, SWALLOW_TIME * 0.8) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rise.tween_property(_flying_light, "scale", Vector3.ONE * 0.25, SWALLOW_TIME * 0.8)
	rise.tween_property(_flying_light, "rotation:y", TAU * 2.0, SWALLOW_TIME * 0.8)
	_burst(from, 20, SUNSET)
	Sfx.play("charge", 0.0, 0.0)
	await rise.finished
	# It arrives: the lantern drinks it in.
	if is_instance_valid(_flying_light):
		_flying_light.queue_free()
	if _swallowed >= 0:              # (not torn back out already by a rewind)
		_full = true
		_burst(lantern, 30, SUNSET)
		_flare_lantern()
		Sfx.play("socket", -4.0)
	await get_tree().create_timer(SWALLOW_TIME * 0.2, false).timeout
	# Back to Tick's own camera.
	if player_cam and is_instance_valid(player_cam):
		player_cam.current = true
	cam.queue_free()
	if player and is_instance_valid(player):
		player.locked = false
	_swallowing = false
	if _swallowed >= 0:
		GameState.show_hint("It swallowed the light! Rewind to tear it back out")


## While the light is in the lantern. Once GORGE_TIME has run out (time
## running forwards only), a rewind can't reach back to the swallow any more:
## the light is spent and seeps back into its crystal, ready to carry again.
func _digest(delta: float) -> void:
	if _swallowed < 0 or _swallowing:
		return
	_gorge -= delta
	if _gorge <= 0.0:
		_swallowed = -1
		_full = false
		_set_carrying(_carrying)       # shows the crystal on its stand again
		Sfx.play("chime", -6.0)
		GameState.show_hint("The light seeps back into its crystal. Rewind sooner!")


## The rewind reached back to before the swallow: the light is torn out of
## the lantern and pours into the next socket at its feet.
func _tear_out(k: int) -> void:
	_full = false
	if is_instance_valid(_flying_light):
		_flying_light.queue_free()
	_burst(lantern_position(), 50, SUNSET)
	var player := get_tree().get_first_node_in_group("player") as Player
	_hit(player, k)


func _hit(player: Player, k: int) -> void:
	_used[k] = true
	_set_carrying(-1)
	_target = -1
	hits += 1
	spotted = 0.0
	_show_spotted()
	# The crystal's sunset light pours into the next socket at the Warden's feet.
	var socket := _sockets[hits - 1]
	socket.albedo_color = SUNSET
	socket.emission = SUNSET
	socket.emission_energy_multiplier = 3.0
	_burst(global_position + Vector3(0, 1.0, 0), 50, SUNSET)
	Sfx.play("socket")
	Sfx.play("door", 2.0)
	health_changed.emit(MAX_HITS - hits, MAX_HITS)
	# It reels: the lantern flares warm and the whole courtyard shudders.
	quake(0.12, 0.8)
	if player:
		player.shake_camera(0.3, 0.7)
	_flare_lantern()
	var lean := create_tween()
	lean.tween_property(_cloak, "rotation:x", 0.12, 0.15)
	lean.tween_property(_cloak, "rotation:x", 0.0, 0.8).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if hits >= MAX_HITS:
		_defeat()
		return
	# A short pause, then the next phase and a new crystal.
	_timer = 1.6
	_turn_speed = 0.0
	if hits == 1:
		GameState.show_hint(tr("Phase %d: the beam speeds up, and can turn back. %d to go") % [hits + 1, MAX_HITS - hits])
	else:
		GameState.show_hint(tr("Phase %d: a second beam! %d to go") % [hits + 1, MAX_HITS - hits])
	await get_tree().create_timer(1.2, false).timeout
	if not is_defeated:
		_pick_target()


## Light up a crystal that hasn't been used. The first one is the one
## furthest from where the beam points now, so there's time to get there.
func _pick_target() -> void:
	var best := -1
	var best_d := -1.0
	for i in _stands.size():
		if _used[i]:
			continue
		var s := _stands[i]
		var d := absf(wrapf(atan2(s.z, s.x) - _angle, -PI, PI))
		if d > best_d:
			best_d = d
			best = i
	_target = best
	if best >= 0:
		Sfx.play("chime", -6.0)


## The lantern flashes with the crystal's warm light, then cools back down.
func _flare_lantern() -> void:
	var tw := create_tween().set_parallel(true)
	for l in _lights:
		l.light_color = SUNSET
		l.light_energy = 14.0
		tw.tween_property(l, "light_energy", 6.0, 0.9)
	_glass_mat.emission = SUNSET
	_glass_mat.emission_energy_multiplier = 8.0
	tw.tween_property(_glass_mat, "emission_energy_multiplier", 3.0, 0.9)


func quake(strength: float, time: float) -> void:
	_quake = strength
	create_tween().tween_property(self, "_quake", 0.0, time)


func _update_quake(_delta: float) -> void:
	if _quake > 0.0:
		position = _home + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * _quake
	elif position != _home:
		position = _home


# ---------------------------------------------------------------- defeat

## The lantern fills with sunset light and goes out. The Warden sinks into
## the ground, the night it kept lifts a little (the sky and the light get
## warmer and brighter), and the exit rises where it stood.
func _defeat() -> void:
	is_defeated = true
	_target = -1
	defeated.emit()
	Sfx.play("boss_down")
	var player := get_tree().get_first_node_in_group("player") as Player
	# 1. The lantern burns gold, brighter and brighter, then goes out.
	for i in 3:
		_flare_lantern()
		quake(0.08 + 0.05 * i, 0.5)
		if player:
			player.shake_camera(0.15 + 0.08 * i, 0.5)
		Sfx.play("shake")
		await get_tree().create_timer(0.45, false).timeout
	_burst(lantern_position(), 80, SUNSET)
	var out := create_tween().set_parallel(true)
	for l in _lights:
		out.tween_property(l, "light_energy", 0.0, 0.6)
	out.tween_property(_glass_mat, "emission_energy_multiplier", 0.0, 0.8)
	out.tween_property(_cone_mat, "albedo_color:a", 0.0, 0.5)
	# 2. The darkness lifts: warmer moonlight, a brighter sky.
	if _moon:
		out.tween_property(_moon, "light_energy", 0.8, 3.0)
		out.tween_property(_moon, "light_color", Color(0.9, 0.85, 0.9), 3.0)
	if _env:
		out.tween_property(_env, "ambient_light_energy", 0.6, 3.0)
		var sky := _env.sky.sky_material as ProceduralSkyMaterial if _env.sky else null
		if sky:
			out.tween_property(sky, "sky_horizon_color", Color(0.55, 0.45, 0.62), 3.0)
	# 3. The Warden sinks into the ground.
	_body.queue_free()
	quake(0.3, 2.4)
	if player:
		player.shake_camera(0.4, 2.0)
	Sfx.play("crumble", 4.0)
	_dust_ring()
	var sink := create_tween()
	sink.tween_property(_cloak, "position:y", -10.5, 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await sink.finished
	_cloak.visible = false

	# 4. The exit rises in a flash of light.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var light := OmniLight3D.new()
		light.light_color = SUNSET
		light.omni_range = 14.0
		add_child(light)
		light.global_position = g.global_position + Vector3(0, 2, 0)
		var lt := create_tween()
		lt.tween_property(light, "light_energy", 8.0, 0.25)
		lt.tween_property(light, "light_energy", 0.0, 1.4)
		lt.tween_callback(light.queue_free)
		var base := g.position
		g.position = base - Vector3(0, 3.0, 0)
		g.visible = true
		var rise := create_tween()
		rise.tween_property(g, "position", base, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Sfx.play("checkpoint")
		_burst(g.global_position + Vector3(0, 3.5, 0), 40, SUNSET)
		await rise.finished
		g.set_deferred("monitoring", true)
	GameState.show_hint("The Warden's lantern is out. The exit is open")
	is_finished = true


## A one-shot shower of little glowing sparks.
func _burst(pos: Vector3, amount: int, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 1.0
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.14
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	m.material = MapProps.mat(color, 4.0)
	p.mesh = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)


## Dust puffing up all round the Warden's foot as it sinks.
func _dust_ring() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 60
	p.lifetime = 2.2
	p.explosiveness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = BODY_R + 0.4
	p.emission_ring_inner_radius = BODY_R
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, -0.3, 0)
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.7
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	var dm := MapProps.mat(Color(0.35, 0.37, 0.45, 0.5))
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = dm
	p.mesh = m
	add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- building

## The level's moon (its DirectionalLight3D) and sky. The environment is
## duplicated first, as the Sentinel does: it's a shared file (every Midnight
## level uses it), and the defeat must only change this level. The moonlight
## is turned down, so the Warden's beam is the light that matters.
func _take_over_sky() -> void:
	var level := owner if owner else get_parent()
	for n in level.find_children("*", "DirectionalLight3D", true, false):
		_moon = n
		break
	if _moon:
		_moon.light_energy = 0.32
	for n in level.find_children("*", "WorldEnvironment", true, false):
		var we := n as WorldEnvironment
		_env = we.environment.duplicate(true)
		_env.ambient_light_energy = 0.35
		we.environment = _env
		break


## The courtyard: a round floor of dark flagstones, a low wall round it with an
## invisible barrier above (layer 5, only the player bumps into it), and a wide
## base under it all that goes down into the night.
func _build_courtyard() -> void:
	var stone := MapProps.mat(Color(0.42, 0.44, 0.52), 0.0, 0.0, 0.9)
	var dark := MapProps.mat(Color(0.2, 0.21, 0.27), 0.0, 0.0, 0.9)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RIM_R
	cyl.height = 1.0
	shape.shape = cyl
	shape.position.y = -0.5
	body.add_child(shape)
	body.add_child(MapProps.cyl(FLOOR_R, 1.0, stone, Vector3(0, -0.5, 0), -1.0, 64))
	add_child(body)
	add_child(MapProps.cyl(RIM_R + 0.6, 40.0, dark, Vector3(0, -20.5, 0), RIM_R - 2.0, 48))
	# Rings of darker flagstones, so you can read distances in the dark.
	for r in [4.0, 8.0, 12.0]:
		var ring := MapProps.ring(r, 0.1, dark, Vector3(0, 0.0, 0))
		ring.scale.y = 0.12
		add_child(ring)
	# The wall: a low ring of stone blocks.
	var n := 40
	for i in n:
		var a := TAU * i / n
		var wall := MapProps.box(Vector3(RIM_R - FLOOR_R + 0.2, 1.2, TAU * RIM_R / n + 0.05), dark)
		wall.position = Vector3(cos(a), 0, sin(a)) * ((FLOOR_R + RIM_R) / 2.0) + Vector3(0, 0.6, 0)
		wall.rotation.y = -a
		body.add_child(wall)
		var wb := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(RIM_R - FLOOR_R + 0.2, 1.2, TAU * RIM_R / n + 0.05)
		wb.shape = box
		wb.position = wall.position
		wb.rotation = wall.rotation
		body.add_child(wb)
	var barrier := StaticBody3D.new()
	barrier.collision_layer = 16          # layer 5, "player_barrier"
	barrier.collision_mask = 0
	for i in n:
		var a := TAU * i / n
		var bs := CollisionShape3D.new()
		var bb := BoxShape3D.new()
		bb.size = Vector3(0.4, 8.0, TAU * RIM_R / n + 0.1)
		bs.shape = bb
		bs.position = Vector3(cos(a), 0, sin(a)) * RIM_R + Vector3(0, 4.0, 0)
		bs.rotation.y = -a
		barrier.add_child(bs)
	add_child(barrier)


## Six stone pillars on a circle: the beam throws a long shadow behind each.
func _build_pillars() -> void:
	var stone := MapProps.mat(Color(0.36, 0.38, 0.46), 0.0, 0.0, 0.85)
	var cap := MapProps.mat(Color(0.26, 0.27, 0.34), 0.0, 0.0, 0.85)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var body := StaticBody3D.new()
		body.position = Vector3(cos(a), 0, sin(a)) * PILLAR_R
		body.rotation.y = -a
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(PILLAR_SIZE, PILLAR_H, PILLAR_SIZE)
		shape.shape = box
		shape.position.y = PILLAR_H / 2.0
		body.add_child(shape)
		body.add_child(MapProps.box(box.size, stone, Vector3(0, PILLAR_H / 2.0, 0)))
		body.add_child(MapProps.box(Vector3(PILLAR_SIZE + 0.3, 0.3, PILLAR_SIZE + 0.3), cap, Vector3(0, PILLAR_H + 0.15, 0)))
		body.add_child(MapProps.box(Vector3(PILLAR_SIZE + 0.3, 0.25, PILLAR_SIZE + 0.3), cap, Vector3(0, 0.12, 0)))
		add_child(body)


## The Warden: a tall hooded figure in a long dark cloak with a gold hem, a
## crescent-moon crown, and a lantern for a head. The lantern's glass glows;
## a dark shutter covers its back, and the beam (a SpotLight3D plus a faint
## see-through cone, so you can see the light in the air) comes out the front.
## Three sockets at its feet are its health: each crystal fills one.
func _build_warden() -> void:
	var cloth := MapProps.mat(Color(0.1, 0.11, 0.2), 0.0, 0.0, 0.95)
	var cloth_dark := MapProps.mat(Color(0.06, 0.06, 0.12), 0.0, 0.0, 0.95)
	var stone := MapProps.mat(Color(0.24, 0.25, 0.32), 0.0, 0.0, 0.9)
	_cloak = Node3D.new()
	add_child(_cloak)
	# The dais and the three sockets (only to look at: no step to trip on).
	add_child(MapProps.cyl(2.6, 0.08, stone, Vector3(0, 0.04, 0), -1.0, 48))
	for i in MAX_HITS:
		var a := TAU * i / MAX_HITS + PI / 2.0
		var m := MapProps.mat(Color(0.15, 0.13, 0.12), 0.0, 0.2, 0.5)
		m.emission_enabled = true
		m.emission = Color.BLACK
		_sockets.append(m)
		var holder := MapProps.cyl(0.32, 0.14, cloth_dark, Vector3(cos(a), 0, sin(a)) * 2.1 + Vector3(0, 0.12, 0), -1.0, 6)
		add_child(holder)
		var gem := _crystal_mesh(0.55, m)
		gem.position = Vector3(cos(a), 0, sin(a)) * 2.1 + Vector3(0, 0.45, 0)
		add_child(gem)
	# The cloak: a long cone, a gold hem, shoulders and a hood.
	_cloak.add_child(MapProps.cyl(BODY_R, 6.2, cloth, Vector3(0, 3.1, 0), 0.62, 24))
	_cloak.add_child(MapProps.cyl(BODY_R + 0.05, 0.18, MAT_GOLD, Vector3(0, 0.25, 0), BODY_R - 0.02, 24))
	_cloak.add_child(MapProps.cyl(1.05, 0.55, cloth, Vector3(0, 6.35, 0), 0.7, 24))
	for side in [-1.0, 1.0]:        # sleeves hanging down the front
		var sleeve := MapProps.cyl(0.32, 3.4, cloth_dark, Vector3(side * 0.95, 4.6, 0.25), 0.22, 10)
		sleeve.rotation.z = side * 0.12
		_cloak.add_child(sleeve)
	_cloak.add_child(MapProps.cyl(0.78, 0.9, cloth_dark, Vector3(0, 7.0, 0), 0.55, 20))
	# A gold neck between the hood and the lantern, and on top of the lantern
	# a cap with the crown: a gold ring standing upright, like a moon.
	_cloak.add_child(MapProps.cyl(0.3, 0.6, MAT_GOLD, Vector3(0, 7.65, 0), 0.22, 16))
	var crown := MapProps.ring(0.75, 0.09, MAT_GOLD, Vector3(0, 9.55, 0))
	crown.rotation.x = PI / 2.0
	_cloak.add_child(crown)
	_cloak.add_child(MapProps.cyl(0.5, 0.25, MAT_GOLD, Vector3(0, 9.3, 0), 0.25, 16))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = BODY_R
	cyl.height = 9.0
	shape.shape = cyl
	shape.position.y = 4.5
	body.add_child(shape)
	_cloak.add_child(body)
	_body = body

	# The head: the lantern. Everything in it turns with the beam.
	_head = Node3D.new()
	_head.position = Vector3(0, LANTERN_Y, 0)
	_cloak.add_child(_head)
	_glass_mat = MapProps.mat(MOON_BLUE, 3.0)
	_head.add_child(MapProps.ball(0.62, _glass_mat))
	for k in 3:                    # a gold cage round the glass
		var bar := MapProps.ring(0.66, 0.05, MAT_GOLD)
		bar.rotation = Vector3(PI / 2.0, k * PI / 3.0, 0)
		_head.add_child(bar)
	# The shutter: a dark half-shell over the back (the beam shines towards +X
	# of the head, which _aim turns to face _angle).
	var shutter := MapProps.ball(0.7, cloth_dark)
	shutter.scale = Vector3(0.6, 1.0, 1.0)
	shutter.position = Vector3(-0.28, 0, 0)
	_head.add_child(shutter)
	_cone_mat = StandardMaterial3D.new()
	_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone_mat.albedo_color = Color(MOON_BLUE, 0.06)
	for k in 2:
		var pivot := Node3D.new()
		# Beam k points along +X (turned k * 180 degrees) and BEAM_PITCH down.
		pivot.rotation = Vector3(0, -k * PI, 0)
		_head.add_child(pivot)
		var tilt := Node3D.new()
		tilt.rotation.z = -deg_to_rad(BEAM_PITCH)
		pivot.add_child(tilt)
		var light := SpotLight3D.new()
		light.rotation.y = -PI / 2.0           # a light shines along its -Z: turn that to +X
		light.spot_angle = BEAM_ANGLE
		light.spot_angle_attenuation = 0.4
		light.spot_range = 26.0
		light.light_energy = 6.0
		light.light_color = MOON_BLUE
		light.shadow_enabled = true
		tilt.add_child(light)
		_lights.append(light)
		# The see-through cone: a cylinder whose top is a point at the lantern.
		var length := 16.0
		var cone := MapProps.cyl(length * tan(deg_to_rad(BEAM_ANGLE)), length, _cone_mat,
				Vector3(length / 2.0, 0, 0), 0.25, 24)
		cone.rotation.z = PI / 2.0              # its axis (Y) along +X, wide end out
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tilt.add_child(cone)
		_beams.append(pivot)
	# The second beam only shows in the last phase (see _process).
	_beams[1].visible = false
	# The lantern and the Warden itself cast no shadow into its own beam.
	for g in _cloak.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Tick's red "you're seen" glow (moved onto Tick in _update_carried).
	_alarm = OmniLight3D.new()
	_alarm.light_color = ALARM_RED
	_alarm.omni_range = 3.5
	_alarm.light_energy = 0.0
	add_child(_alarm)


func _process(_delta: float) -> void:
	var two := _beam_count() > 1
	if _beams.size() > 1 and _beams[1].visible != two:
		_beams[1].visible = two
		_lights[1].visible = two


## The three crystal stands, between the pillars near the edge, and the
## crystal Tick carries (hidden until he picks one up).
func _build_crystals() -> void:
	var stone := MapProps.mat(Color(0.3, 0.31, 0.38), 0.0, 0.0, 0.85)
	for i in 3:
		var a := TAU * i / 3.0           # 0, 120 and 240 degrees: between pillars, away from the entrance
		var pos := Vector3(cos(a), 0, sin(a)) * CRYSTAL_R
		_stands.append(pos)
		# The stand: solid, so Tick bumps into it (he picks the crystal up
		# from PICK_R away, before he gets there).
		var stand := StaticBody3D.new()
		stand.position = pos
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.5
		cyl.height = 0.9
		shape.shape = cyl
		shape.position.y = 0.45
		stand.add_child(shape)
		stand.add_child(MapProps.cyl(0.55, 0.9, stone, Vector3(0, 0.45, 0), 0.4, 8))
		add_child(stand)
		var holder := Node3D.new()
		holder.position = pos
		var m := MapProps.mat(SUNSET, 0.25, 0.0, 0.25)
		_crystal_mats.append(m)
		holder.add_child(_crystal_mesh(0.9, m))
		var glow := OmniLight3D.new()
		glow.light_color = SUNSET
		glow.omni_range = 4.0
		glow.light_energy = 0.0
		glow.position.y = 1.4
		holder.add_child(glow)
		add_child(holder)
		_crystals.append(holder)
	_carried = Node3D.new()
	_carried.add_child(_crystal_mesh(0.7, MapProps.mat(SUNSET, 3.0, 0.0, 0.25)))
	var light := OmniLight3D.new()
	light.light_color = SUNSET
	light.omni_range = 5.0
	light.light_energy = 2.5
	_carried.add_child(light)
	_carried.visible = false
	add_child(_carried)
	_carried.top_level = true


## A crystal: two six-sided points joined at the middle, `h` metres tall.
func _crystal_mesh(h: float, m: Material) -> Node3D:
	var root := Node3D.new()
	var top := MapProps.cyl(h * 0.28, h * 0.6, m, Vector3(0, h * 0.3, 0), 0.0, 6)
	var bottom := MapProps.cyl(h * 0.28, h * 0.4, m, Vector3(0, -h * 0.2, 0), 0.0, 6)
	bottom.rotation.x = PI
	root.add_child(top)
	root.add_child(bottom)
	return root
