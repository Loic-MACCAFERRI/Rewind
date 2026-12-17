class_name Echo
extends Node3D
## THE ECHO, World 6's boss: every second Tick has ever rewound was left behind
## somewhere, and they've piled up into a dark copy of him (LORE.md).
##
## Put this node at the centre of the arena, at floor height. The arena's floor
## is an ordinary block of the level; this script builds the rest: the switch,
## the rings of light, the sweeper and the Echo.
##
## How the fight works
##   - The Echo WALKS WHERE YOU WALKED, 3 seconds later: every step, every jump
##     (the trail of pink dots is where it's about to go). Touching it kills,
##     so you can't stand still, and you can't cross your own recent path.
##   - It's made of darkness: daylight burns it. The gold SWITCH makes a beam of
##     light fall on the RING a moment after you step on it.
##   - So you don't aim at the Echo, you plan where your past self will be:
##     stand on the ring for a moment, then run to the switch. The Echo does the
##     same 3 seconds behind, and steps onto the ring as the light falls.
##   - Each hit pushes the black moon further off the sun:
##       1st: one ring.
##       2nd: a gold sweeper turns between the ring and the switch.
##       3rd: TWO Echoes, 3 and 5 seconds behind, and two rings. The light only
##            counts if it catches both.
##
## Rewinding is the odd one out here
##   Every other boss is beaten by rewinding. The Echo is made of rewound time,
##   so rewinding FEEDS it: it still saves Tick from dying, but the seconds he
##   undoes stay in the arena as a SHADE, pacing up and down the path he took
##   back, for SHADE_LIFE seconds. This is the fight where you let time run
##   forward (the light burns shades too).
##
## How it treats time
##   Like every boss it's gold: rewinding doesn't move it, so nothing here has a
##   Rewindable. The Echo keeps walking while you rewind, and later it also
##   walks the way you were dragged back, because it follows where you WERE, in
##   real time. Only death pauses it, like everything else.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Echo"
@export var goal: NodePath                    ## hidden exit, shown once beaten
@export var defeat_caption := "let go"        ## shown on the boss bar when beaten

const MAX_HITS := 3
const FPS := 60                  ## physics frames per second

## Each phase of the fight:
##   rings    where the light falls
##   button   the switch
##   fuse     seconds from stepping on the switch to the light. The Echo is
##            3 s behind, so Tick has to be on the ring (3 - fuse) seconds
##            BEFORE he steps on the switch. A longer run from the ring needs
##            a shorter fuse, or the Echo has left the ring by then.
##   behind   how many seconds behind Tick each Echo walks
##   sweeper  how fast the gold sweeper turns (degrees per second, 0 = none)
const PHASES := [
	{"rings": [Vector3(-5, 0, 0)], "button": Vector3(5, 0, 0), "fuse": 1.0,
		"behind": [3.0], "sweeper": 0.0},
	{"rings": [Vector3(0, 0, -6)], "button": Vector3(0, 0, 6), "fuse": 0.35,
		"behind": [3.0], "sweeper": 75.0},
	{"rings": [Vector3(-5.5, 0, -4), Vector3(5.5, 0, -4)], "button": Vector3(0, 0, 5.5), "fuse": 0.4,
		"behind": [3.0, 5.0], "sweeper": 0.0},
]
const RING_RADIUS := 1.6
const BUTTON_RADIUS := 0.9
const FLARE_TIME := 0.8          ## how long the light stays: an Echo crossing it then is burnt
const RECHARGE := 1.5            ## before the switch works again
const SWEEPER_LENGTH := 3.2

const WAKE_DISTANCE := 1.5       ## the Echo starts following once Tick has moved this far
## After a hit it starts following again this soon. Short, because it's 3 s behind
## anyway: that's the real break, and a quick first try at the ring must count.
const CALM := 0.3
const APPEAR_TIME := 1.0         ## an Echo or a shade can't hurt when it has just appeared
const SHADE_LIFE := 12.0
const SHADE_MIN := 30            ## undoing fewer frames than this leaves nothing behind
const MAX_SHADES := 3

const SPINNER_SCENE := preload("res://scenes/objects/gold_spinner.tscn")
const MAT_GOLD := preload("res://materials/gold.tres")
const DAYLIGHT := Color(1.0, 0.95, 0.82)
const PINK := EchoGhost.PINK

## The sky, from the eclipse (as World 6 is) to the dawn at the end.
const SKY := {
	"sky_top_color": Color(0.36, 0.42, 0.66),
	"sky_horizon_color": Color(1.0, 0.66, 0.5),
	"ground_horizon_color": Color(1.0, 0.66, 0.5),
	"ground_bottom_color": Color(0.4, 0.25, 0.3),
}

enum Light { READY, FUSE, FLARE, RECHARGE }

var hits := 0
var is_defeated := false         ## the fight is over (no more danger)
var is_finished := false         ## ...and the defeat is done, exit open
## While true (its introduction cutscene, EchoIntro), it doesn't follow Tick
## yet: his steps in the cutscene aren't counted. When it's set back to false
## it waits for his first steps, as at the start of every try.
var calm := false

var ghosts: Array[EchoGhost] = []        ## the Echo, or both of them
var shades: Array[Dictionary] = []       ## {node, path, i, step, left}
var light := Light.READY

var _track: Array[Dictionary] = []       ## Tick's moments, oldest first, one per frame
var _awake := false              ## is the Echo following him yet?
var _anchor := Vector3.INF       ## where he was when the calm ended
var _calm := 0.5
var _light_t := 0.0
var _lit := {}                   ## ghosts (and shades) the light has touched this time
var _on_button := false
var _undone: Array[Dictionary] = []      ## the moments being rewound, newest first
var _hinted := {}                ## hints already shown
var _time := 0.0

# Built in code:
var _machine: Node3D             ## this phase's switch, rings and sweeper
var _button_top: Node3D
var _button_mat: StandardMaterial3D
var _discs: Array[Node3D] = []   ## fill the rings while the fuse burns
var _beams: Array[MeshInstance3D] = []
var _beam_mat: StandardMaterial3D
var _lamp: Array[OmniLight3D] = []
var _dots: MultiMeshInstance3D
var _env: Environment
var _night := {}                 ## the sky's own colours, to blend from
var _sun: DirectionalLight3D
var _sun_night: Array = []
var _day := 0.0                  ## 0 = eclipse, 1 = dawn


func _ready() -> void:
	add_to_group("boss")
	# After Tick has moved (0) and taken his pose (10), so we keep the right one.
	process_physics_priority = 20
	_build_trail()
	_build_machine()
	_find_sky.call_deferred()
	TimeManager.rewind_stopped.connect(_on_rewind_stopped)
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)
	health_changed.emit(MAX_HITS - hits, MAX_HITS)


func hits_left() -> int:
	return MAX_HITS - hits


func phase() -> Dictionary:
	return PHASES[mini(hits, MAX_HITS - 1)]


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	var p := _player()
	if p == null or is_defeated:
		return
	if TimeManager.is_frozen and not TimeManager.is_rewinding:
		return            # Tick is dead: everything waits for you to rewind or give up
	if calm:
		_calm = 0.5                       # the usual short wait, once it's over
		_anchor = p.global_position
		return
	_time += delta
	if TimeManager.is_rewinding:
		_undone.append(EchoGhost.moment_of(p))
	_follow(delta, p)
	_run_shades(delta, p)
	_run_light(delta, p)
	if not is_defeated:
		_show_trail()


## Keep Tick's moments, and put each Echo where he was `behind` seconds ago.
func _follow(delta: float, p: Player) -> void:
	if _calm > 0.0:
		_calm -= delta
		_anchor = p.global_position
		return
	if not _awake:
		# It waits for his first steps, so reading the hint can't get him killed.
		if p.global_position.distance_to(_anchor) < WAKE_DISTANCE:
			return
		_awake = true
	_track.append(EchoGhost.moment_of(p))
	var behind: Array = phase().behind
	var longest := int(float(behind.max()) * FPS) + 1
	while _track.size() > longest:
		_track.pop_front()
	for k in behind.size():
		var i := _track.size() - 1 - int(float(behind[k]) * FPS)
		if i < 0:
			continue
		if k >= ghosts.size():
			_appear(_track[i].at)
		ghosts[k].show_moment(_track[i])
		_touch(ghosts[k], p, delta)


func _appear(at: Vector3) -> void:
	var g := EchoGhost.make()
	add_child(g)
	g.make_harmless(APPEAR_TIME)
	ghosts.append(g)
	_burst(at + Vector3(0, 0.6, 0), 40, PINK)
	Sfx.play_at("spotted", at, -2.0)


func _touch(g: EchoGhost, p: Player, delta: float) -> void:
	if TimeManager.is_rewinding:
		g.make_harmless(0.5)       # nothing can kill him now; and a moment to get clear after
	elif g.catches(p, delta):
		p.die()


# ---------------------------------------------------------------- shades

## A rewind has ended: what it undid stays behind. The shade starts at the far
## end of it, where the rewind began, so it isn't standing on Tick.
func _on_rewind_stopped() -> void:
	var path := _undone
	_undone = []
	if is_defeated or path.size() < SHADE_MIN:
		return
	if shades.size() >= MAX_SHADES:
		_drop_shade(0)
	var g := EchoGhost.make(true)
	add_child(g)
	g.make_harmless(APPEAR_TIME)
	g.show_moment(path[0])
	shades.append({"node": g, "path": path, "i": 0, "step": 1, "left": SHADE_LIFE})
	_hint_once("shade", "What you undo doesn't vanish here: it stays, as a shade.\nTry not to rewind")


func _run_shades(delta: float, p: Player) -> void:
	for k in range(shades.size() - 1, -1, -1):
		var s := shades[k]
		s.left -= delta
		if s.left <= 0.0:
			_drop_shade(k)
			continue
		# Up and down its path, for ever undecided.
		s.i += s.step
		if s.i <= 0 or s.i >= s.path.size() - 1:
			s.i = clampi(s.i, 0, s.path.size() - 1)
			s.step = -s.step
		var g: EchoGhost = s.node
		g.show_moment(s.path[s.i])
		_touch(g, p, delta)


func _drop_shade(k: int) -> void:
	var g: EchoGhost = shades[k].node
	_burst(g.global_position + Vector3(0, 0.6, 0), 16, PINK)
	g.queue_free()
	shades.remove_at(k)


# ---------------------------------------------------------------- the light

func _run_light(delta: float, p: Player) -> void:
	var ph := phase()
	var d := p.global_position - to_global(ph.button)
	var on := Vector2(d.x, d.z).length() < BUTTON_RADIUS and absf(d.y) < 0.6 and not TimeManager.is_rewinding
	var stepped := on and not _on_button      # staying on it doesn't press it again
	_on_button = on
	_light_t -= delta
	var fill := 0.0
	match light:
		Light.READY:
			if stepped and _calm <= 0.0:
				light = Light.FUSE
				_light_t = ph.fuse
				Sfx.play_at("plate_down", to_global(ph.button))
				Sfx.play("charge", -4.0, 0.0)
		Light.FUSE:
			fill = clampf(1.0 - _light_t / ph.fuse, 0.0, 1.0)
			if _light_t <= 0.0:
				light = Light.FLARE
				_light_t = FLARE_TIME
				_lit.clear()
				Sfx.play("flare", 0.0)
				p.shake_camera(0.12, 0.4)
		Light.FLARE:
			fill = 1.0
			_burn()
			if is_defeated:
				return
			if light == Light.FLARE and _light_t <= 0.0:
				light = Light.RECHARGE
				_light_t = RECHARGE
				_missed()
		Light.RECHARGE:
			if _light_t <= 0.0:
				light = Light.READY
				Sfx.play_at("plate_up", to_global(ph.button))
	_show_light(fill, delta)


## What's in the light? A hit needs every Echo to have been in it.
func _burn() -> void:
	for k in range(shades.size() - 1, -1, -1):
		if _in_light(shades[k].node):
			_drop_shade(k)
	for g in ghosts:
		if not _lit.has(g) and _in_light(g):
			_lit[g] = true
			_burst(g.global_position + Vector3(0, 0.7, 0), 40, DAYLIGHT)
			Sfx.play_at("snap", g.global_position, 2.0)
	if _lit.size() >= (phase().behind as Array).size():
		_hit()


func _in_light(n: Node3D) -> bool:
	for at: Vector3 in phase().rings:
		var d := n.global_position - to_global(at)
		if Vector2(d.x, d.z).length() < RING_RADIUS and d.y > -1.0 and d.y < 6.0:
			return true
	return false


## The light fell and it wasn't there: say why, the first few times.
func _missed() -> void:
	var tries: int = _hinted.get("missed", 0) + 1
	_hinted["missed"] = tries
	if tries > 4:
		return
	if hits < 2:
		GameState.show_hint("The light missed it.\nStand on the ring a moment, then run straight to the switch")
	elif _lit.size() == 1:
		GameState.show_hint("Only one was in the light.\nStand on one ring, then the other, then run to the switch")
	else:
		GameState.show_hint("The light missed them.\nStand on one ring, then the other, then run to the switch")


func _hint_once(key: String, text: String) -> void:
	if not _hinted.has(key):
		_hinted[key] = 1
		GameState.show_hint(text)


# ---------------------------------------------------------------- hits

func _hit() -> void:
	var p := _player()
	hits += 1
	_hinted.erase("missed")
	for g in ghosts:
		_burst(g.global_position + Vector3(0, 0.7, 0), 60, DAYLIGHT)
		_burst(g.global_position + Vector3(0, 0.7, 0), 40, PINK)
	p.shake_camera(0.5, 0.9)
	Sfx.play("boom", 0.0)
	Sfx.play("crumble", 0.0)
	health_changed.emit(MAX_HITS - hits, MAX_HITS)
	_fade_light()
	if hits >= MAX_HITS:
		_defeat()
		return
	# It falls apart, and gathers itself again from Tick's next steps.
	for g in ghosts:
		g.queue_free()
	ghosts.clear()
	while not shades.is_empty():
		_drop_shade(0)
	_track.clear()
	_awake = false
	_calm = CALM
	light = Light.READY
	_build_machine()
	_slide_moon([0.1, 0.55, 1.0][hits], [0.0, 0.15, 0.32][hits], 2.5)
	if hits == 1:
		GameState.show_hint(tr("The light burned it! Now jump the gold sweeper. %d to go") % (MAX_HITS - hits))
	else:
		GameState.show_hint(tr("Now there are two, 3 and 5 seconds behind you.\nCatch both in the light! %d to go") % (MAX_HITS - hits))


# ---------------------------------------------------------------- the sky

## Take our own copy of the sky: the level file's is shared with all of World 6.
func _find_sky() -> void:
	var level := get_tree().current_scene
	var we := level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		_env = we.environment.duplicate(true)
		we.environment = _env
		var m := _env.sky.sky_material
		for k: String in SKY:
			_night[k] = m.get(k)
		_night["fog"] = _env.fog_light_color
		_night["ambient"] = _env.ambient_light_color
	_sun = level.get_node_or_null("Sun") as DirectionalLight3D
	if _sun:
		_sun_night = [_sun.light_color, _sun.light_energy]


## The moon slides to `offset` moon-radiuses off the sun, and the sky follows it
## from the eclipse (0) towards the dawn (1).
func _slide_moon(offset: float, day: float, seconds: float) -> void:
	var scenery := get_tree().current_scene.get_node_or_null("Scenery") as Scenery
	if scenery:
		scenery.slide_moon(offset, seconds)
	create_tween().tween_method(_set_day, _day, day, seconds).set_trans(Tween.TRANS_SINE)


func _set_day(f: float) -> void:
	_day = f
	var scenery := get_tree().current_scene.get_node_or_null("Scenery") as Scenery
	if scenery:
		scenery.set_dawn(f)
	if _env:
		for k: String in SKY:
			_env.sky.sky_material.set(k, (_night[k] as Color).lerp(SKY[k], f))
		_env.fog_light_color = (_night["fog"] as Color).lerp(Color(1.0, 0.72, 0.6), f)
		_env.ambient_light_color = (_night["ambient"] as Color).lerp(Color(1.0, 0.88, 0.8), f)
	if _sun:
		_sun.light_color = (_sun_night[0] as Color).lerp(Color(1.0, 0.9, 0.74), f)
		_sun.light_energy = lerpf(_sun_night[1], 1.5, f)


# ---------------------------------------------------------------- the look

## The trail: where the Echo is about to walk.
func _show_trail() -> void:
	var n := 0
	var i := 0
	while i < _track.size() - 10 and n < _dots.multimesh.instance_count:
		var s := 1.0 - 0.6 * float(i) / float(maxi(_track.size(), 1))     # bigger near the Echo
		_dots.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * s), _track[i].at + Vector3(0, 0.25, 0)))
		n += 1
		i += 8
	_dots.multimesh.visible_instance_count = n


func _show_light(fill: float, delta: float) -> void:
	_button_top.position.y = lerpf(_button_top.position.y, 0.14 if light == Light.READY else 0.04, 0.3)
	_button_mat.emission_energy_multiplier = (1.6 + 0.8 * sin(_time * 5.0)) if light == Light.READY else 0.1
	var bright := 1.0 if light == Light.FLARE else 0.0
	_beam_mat.albedo_color.a = move_toward(_beam_mat.albedo_color.a, 0.6 * bright + 0.12 * fill * (1.0 - bright), delta * 6.0)
	for k in _discs.size():
		_discs[k].scale = Vector3(maxf(fill, 0.01), 1, maxf(fill, 0.01))
		_discs[k].visible = fill > 0.0
		_beams[k].visible = _beam_mat.albedo_color.a > 0.01
		_lamp[k].light_energy = move_toward(_lamp[k].light_energy, 9.0 * bright, delta * 40.0)


## The light that hit it dies away slowly, even though its rings are gone already
## (the next phase's are built at once).
func _fade_light() -> void:
	_beam_mat.albedo_color.a = 0.6
	var fade := create_tween().set_parallel(true)
	fade.tween_property(_beam_mat, "albedo_color:a", 0.0, 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	for k in _beams.size():
		_beams[k].visible = true
		_beams[k].reparent(self)
		_lamp[k].reparent(self)
		_lamp[k].light_energy = 9.0
		fade.tween_property(_lamp[k], "light_energy", 0.0, 1.1)
		fade.tween_callback(_beams[k].queue_free).set_delay(1.15)
		fade.tween_callback(_lamp[k].queue_free).set_delay(1.15)
	_beams.clear()
	_lamp.clear()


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
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -4, 0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.13
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	m.material = MapProps.mat(color, 2.5)
	p.mesh = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- defeat

func _defeat() -> void:
	is_defeated = true
	defeated.emit()
	Sfx.play("boss_down")
	_dots.visible = false
	while TimeManager.is_rewinding or TimeManager.is_frozen:
		await get_tree().physics_frame
	await _play_dawn()

	# The exit rises in a flash of daylight.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var base := g.position
		g.position = base - Vector3(0, 3.0, 0)
		g.visible = true
		var rise := create_tween()
		rise.tween_property(g, "position", base, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Sfx.play("checkpoint")
		_burst(g.global_position + Vector3(0, 3.5, 0), 40, DAYLIGHT)
		await rise.finished
		g.set_deferred("monitoring", true)
	GameState.show_hint("The Echo has let go. The exit is open")
	is_finished = true


## The end, as a short shot with Tick locked, like the other bosses' ends.
## The Echo is only Tick's own mistakes, and you can't destroy those: you stop
## holding on to them. It falls to its knees, the moon slides off the sun with a
## great shake, the light goes through it, and it turns from black to white. It
## gets up, looks at Tick once more, and goes up into the morning.
##
## Rewinding is off during the shot and starts afresh after it, like after
## every boss: the past he could rewind to isn't the same arena.
func _play_dawn() -> void:
	TimeManager.end_level()
	var p := _player()
	while not shades.is_empty():
		_drop_shade(0)
	_machine.queue_free()
	if p:
		p.locked = true
		p.auto_walk = Vector3.ZERO
		# On the left of the picture, turned to the Echo in the middle of it.
		p.teleport(Transform3D(Basis(Vector3.UP, atan2(-2.6, 2.2)), to_global(Vector3(-2.6, 0.05, 2.2))))
		p.cam_yaw.rotation.y = 0.0
	# The two Echoes are one again.
	while ghosts.size() > 1:
		var other: EchoGhost = ghosts.pop_back()
		other.queue_free()
	if ghosts.is_empty():             # only in a test that skips the fight
		_appear(global_position)
	var echo := ghosts[0]
	echo.position = Vector3.ZERO
	echo.rotation.y = atan2(2.6, -2.2)              # towards Tick
	var kneel: Dictionary = TickAnimator.RECOVER_KEYS[1]
	_pose_echo(echo, 0.0, kneel)
	var cam := Camera3D.new()
	cam.fov = 55.0
	get_parent().add_child(cam)
	cam.global_position = to_global(Vector3(-1.3, 1.2, 5.6))
	cam.look_at(to_global(Vector3(-0.5, 2.1, 0)))      # the sun hangs over the Echo
	cam.current = true
	await _pause(0.9)

	# 1. The moon lets go of the sun, and everything shakes.
	Sfx.play("boom", 4.0)
	Sfx.play("grind", 0.0)
	_shake_shot(cam, 0.45, 2.2)
	_slide_moon(3.2, 1.0, 3.2)
	await _pause(1.5)
	# 2. The light goes through the Echo: from black to white.
	Sfx.play("flare", -2.0)
	echo.calm_down()
	var m := echo.body
	m.emission_enabled = true
	m.emission = DAYLIGHT
	m.emission_energy_multiplier = 0.0
	var white := create_tween().set_parallel(true)
	white.tween_property(m, "albedo_color", Color(1.0, 0.97, 0.9), 1.8)
	white.tween_property(m, "emission_energy_multiplier", 0.7, 1.8)
	await _pause(1.2)
	# 3. It gets up, and looks at him.
	var up := create_tween()
	up.tween_method(func(f: float): _pose_echo(echo, f, kneel), 0.0, 1.0, 1.1).set_trans(Tween.TRANS_SINE)
	await up.finished
	await _pause(0.7)
	# 4. It goes up into the morning, as light.
	for k in 4:
		_burst(echo.global_position + Vector3(0, 0.3 + k * 0.3, 0), 22, DAYLIGHT)
	for k in 5:
		get_tree().create_timer(k * 0.16, false).timeout.connect(Sfx.play.bind("chime", -8.0))
	var gone := create_tween().set_parallel(true)
	gone.tween_property(echo, "position:y", 5.0, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	gone.tween_property(echo, "scale", Vector3.ONE * 0.02, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await gone.finished
	_burst(echo.global_position, 50, DAYLIGHT)
	echo.queue_free()
	ghosts.clear()
	await _pause(0.5)

	if p and is_instance_valid(p):
		p.camera.current = true
		p.locked = false
	cam.queue_free()
	TimeManager.begin_level()         # a fresh, full rewind, from here on


## From kneeling (0) to standing straight (1).
func _pose_echo(g: EchoGhost, f: float, kneel: Dictionary) -> void:
	var rot := PackedVector3Array()
	for k in ["body", "head", "arm_l", "arm_r", "leg_l", "leg_r"]:
		rot.append((kneel[k] as Vector3).lerp(Vector3.ZERO, f))
	g.pose(rot, lerpf(kneel.bob, 0.0, f), lerpf(kneel.sq, 1.0, f))


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


## Shake the shot's own camera (Player.shake_camera only moves Tick's).
func _shake_shot(cam: Camera3D, strength: float, time: float) -> void:
	var shake := func(left: float) -> void:
		cam.h_offset = randf_range(-1, 1) * strength * left * left
		cam.v_offset = randf_range(-1, 1) * strength * left * left
	cam.create_tween().tween_method(shake, 1.0, 0.0, time)


# ---------------------------------------------------------------- building

## This phase's switch, its rings of light, the gold lines joining them on the
## floor, and the sweeper.
func _build_machine() -> void:
	if _machine:
		_machine.queue_free()
	_machine = Node3D.new()
	add_child(_machine)
	_discs.clear()
	_beams.clear()
	_lamp.clear()
	var ph := phase()
	var button: Vector3 = ph.button
	# The switch: a gold pad on a dark base.
	_machine.add_child(MapProps.cyl(BUTTON_RADIUS + 0.15, 0.06, MapProps.mat(Color(0.1, 0.08, 0.1), 0.0, 0.5, 0.5), button + Vector3(0, 0.03, 0)))
	_button_mat = MapProps.mat(Color(1.0, 0.72, 0.25), 1.6, 0.5, 0.35)
	_button_top = MapProps.cyl(BUTTON_RADIUS - 0.1, 0.1, _button_mat, button + Vector3(0, 0.14, 0))
	_machine.add_child(_button_top)
	# The rings. All the beams share one material, so they light up together.
	_beam_mat = MapProps.mat(Color(DAYLIGHT, 0.0), 1.5)
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var line_mat := MapProps.mat(Color(0.85, 0.6, 0.25), 0.6)
	for at: Vector3 in ph.rings:
		_machine.add_child(MapProps.ring(RING_RADIUS, 0.12, MapProps.mat(DAYLIGHT, 1.4), at + Vector3(0, 0.04, 0)))
		var fill := MapProps.mat(Color(DAYLIGHT, 0.5), 0.8)
		fill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var disc := MapProps.cyl(RING_RADIUS, 0.02, fill, at + Vector3(0, 0.04, 0))
		_machine.add_child(disc)
		_discs.append(disc)
		var beam := MapProps.cyl(RING_RADIUS, 40.0, _beam_mat, at + Vector3(0, 20.0, 0))
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_machine.add_child(beam)
		_beams.append(beam)
		var lamp := OmniLight3D.new()
		lamp.light_color = DAYLIGHT
		lamp.light_energy = 0.0
		lamp.omni_range = 9.0
		lamp.position = at + Vector3(0, 2.5, 0)
		_machine.add_child(lamp)
		_lamp.append(lamp)
		# A line of gold dashes from the switch to the ring.
		var way := (at - button).normalized()
		var from := BUTTON_RADIUS + 0.5
		while from < at.distance_to(button) - RING_RADIUS - 0.3:
			var dash := MapProps.box(Vector3(0.09, 0.02, 0.35), line_mat, button + way * from + Vector3(0, 0.02, 0))
			dash.rotation.y = atan2(way.x, way.z)
			_machine.add_child(dash)
			from += 0.75
	if ph.sweeper != 0.0:
		var s: Spinner = SPINNER_SCENE.instantiate()
		s.length = SWEEPER_LENGTH
		s.two_sided = true
		s.turn_speed = ph.sweeper
		_machine.add_child(s)


## The trail: many copies of one little ball, drawn in one go.
func _build_trail() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.1
	ball.height = 0.2
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = MapProps.mat(PINK, 1.2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = 60
	mm.visible_instance_count = 0
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = mm
	_dots.top_level = true        # its points are in world space
	add_child(_dots)
