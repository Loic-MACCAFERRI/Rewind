class_name KeeperOfDawn
extends Node3D
## THE KEEPER OF DAWN, the final boss (World 7, the top of the Great Clock).
##
## Who it is (LORE.md, "The last night"): the Keeper who built Tick. Tick wound
## the clock's small springs; the great one, with its three keys, was the
## Keeper's own job, and every winding held a little less than the one before.
## Rather than wait for a last night with no dawn after it, the Keeper turned
## the whole clock backwards until it broke, and sealed itself in gold, out of
## time, to hold the world still. Tick has climbed all the way up to mend it.
## The Keeper begs him not to (KeeperIntro): winding it buys more mornings, but
## it starts the countdown to the last night again.
##
## So Tick doesn't fight his maker: he never hits it. He WINDS THE CLOCK
## FORWARD while the Keeper turns it back.
##
## Put this node at the centre of the clock face, at floor height. The face is
## an ordinary round block of the level; this script builds the rest: the
## markings, the hub with the Keeper on it, the hands, and the three keys.
##
## How the fight works
##   - Three big wind-up keys (like the one on Tick's back) stand round the
##     edge of the face. One glows: stand on its plate and it winds itself, a
##     little more every second you stay (WIND). Fully wound, it locks with a
##     clunk and the clock jumps forward: that's a "hit".
##   - The Keeper's clock HANDS sweep the face backwards. If one touches Tick,
##     it DRAGS HIM BACK IN TIME (TimeManager.pull_back): two seconds of forced
##     rewind, back along the path he took. Jump over them.
##   - The keys are part of the clock, not gold: a rewind unwinds them too. Being
##     dragged back undoes your winding, and so does rewinding yourself. Like the
##     Echo, this is a fight where you let time run forward.
##   - Each key wound brings the next phase:
##       1st: one long hand.
##       2nd: a faster long hand and a short one.
##       3rd: the short hand turns the other way, and the Keeper sends waves of
##            backward time out across the face (jump them too).
##
## How it treats time
##   The Keeper and its hands are gold, like every boss: rewinding doesn't touch
##   them, and only death pauses them. The keys have a Rewindable, so they
##   follow the rewind like any other object. A wound key is locked for good
##   (it stops recording): the clock has moved on.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Keeper of Dawn"
@export var goal: NodePath                    ## hidden exit, shown once beaten
@export var defeat_caption := "let go"        ## shown on the boss bar when beaten

const MAX_HITS := 3
const KEEPER_MODEL := preload("res://assets/characters/Keeper_rigged.glb")
const GLOW_SHADER := preload("res://shaders/immune_glow.gdshader")

const FACE_RADIUS := 9.0         ## the clock face (the level's round floor block)
const HUB_RADIUS := 1.5          ## the raised hub in the middle, where the Keeper stands
const HUB_HEIGHT := 0.6
const KEY_DISTANCE := 6.4        ## how far from the centre the keys stand
const PLATE_RADIUS := 1.25       ## a key's plate: stand inside it to wind
const HAND_HEIGHT := 0.4         ## the hands' top: a jump clears them easily
const HAND_WIDTH := 0.5
const TICK_RADIUS := 0.35        ## how wide Tick is, for touching a hand
const PULL_FRAMES := 120         ## a touch drags Tick back 2 seconds
const PULL_GRACE := 0.8          ## after being dragged back, a moment of safety

## Where the three keys stand (degrees round the face, 0 = straight ahead of
## -Z, going round anticlockwise: 90 is to the left of the hub, -X).
const KEY_ANGLES := [90.0, 330.0, 210.0]

## Each phase of the fight:
##   wind    seconds on the plate to wind this phase's key fully
##   hands   [length, speed]: degrees per second, positive = BACKWARDS
##           (anticlockwise seen from above; a clock lying face up runs
##           clockwise, so forwards is a negative turn about +Y)
##   wave    seconds between two waves of backward time (0 = no waves)
const PHASES := [
	{"wind": 3.0, "hands": [[8.6, 45.0]], "wave": 0.0},
	{"wind": 3.8, "hands": [[8.6, 62.0], [5.2, 30.0]], "wave": 0.0},
	{"wind": 4.4, "hands": [[8.6, 62.0], [5.2, -38.0]], "wave": 3.6},
]
const WAVE_SPEED := 6.0          ## metres per second, out from the hub
const WAVE_WARN := 0.9           ## the Keeper glows this long before a wave
const WAVE_HEIGHT := 0.35

const GOLD := Color(1.0, 0.78, 0.3)
const DAWN := Color(1.0, 0.82, 0.58)
const BRASS := Color(0.72, 0.55, 0.3)

## The sky, from "the moment before dawn" (as the fight starts) to sunrise.
const SKY := {
	"sky_top_color": Color(0.3, 0.45, 0.75),
	"sky_horizon_color": Color(1.0, 0.78, 0.5),
	"ground_horizon_color": Color(1.0, 0.78, 0.5),
	"ground_bottom_color": Color(0.45, 0.4, 0.5),
}

## True while KeeperIntro plays: the hands stand still and touch nobody, the
## keys can't be wound, and the Keeper only watches Tick.
var calm := false

var hits := 0
var is_defeated := false         ## the fight is over (no more danger)
var is_finished := false         ## ...and the ending shot is done, exit open
var pulls := 0                   ## how many times Tick was dragged back (for tests)

var keeper: Node3D               ## the Keeper's model
var keys: Array[ClockKey] = []
var hands: Array[Node3D] = []    ## this phase's hands (each turns about +Y)

var _hand_speed: Array[float] = []
var _hand_length: Array[float] = []
var _grace := 0.0
var _wave_t := 0.0               ## counts up to the next wave
var _waves: Array[Dictionary] = []   ## {node, r}: rings of backward time going out
var _warned := false             ## the Keeper is glowing for the next wave
var _hinted := {}
var _was_on_plate := false
var _anim: AnimationPlayer
var _mesh: MeshInstance3D
var _gold: ShaderMaterial        ## the Keeper's own gold shimmer (sealed out of time)
var _halo: OmniLight3D
var _face_hands: Node3D          ## holds the hands
var _env: Environment
var _night := {}
var _sun: DirectionalLight3D
var _sun_night: Array = []
var _day := 0.0                  ## 0 = before dawn, 1 = sunrise


func _ready() -> void:
	add_to_group("boss")
	# After Tick has moved (0) and taken his pose (10).
	process_physics_priority = 20
	_build_face()
	_build_hub()
	_build_keeper()
	_build_keys()
	_face_hands = Node3D.new()
	_face_hands.name = "Hands"
	add_child(_face_hands)
	_build_hands()
	_find_sky.call_deferred()
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)


func hits_left() -> int:
	return MAX_HITS - hits


func phase() -> Dictionary:
	return PHASES[mini(hits, MAX_HITS - 1)]


## The key Tick has to wind now (null once all three are wound).
func active_key() -> ClockKey:
	return keys[hits] if hits < keys.size() else null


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
		_turn_keeper(p, delta)
		return
	# The hands and the waves are gold: they keep going through any rewind.
	for i in hands.size():
		hands[i].rotation.y += deg_to_rad(_hand_speed[i]) * delta
	_run_waves(delta)
	_turn_keeper(p, delta)
	_grace = maxf(_grace - delta, 0.0)
	if TimeManager.is_rewinding:
		return            # the keys are being rewound (their Rewindable does it)

	var local := to_local(p.global_position)
	var flat := Vector2(local.x, local.z)
	var feet := local.y
	if _grace <= 0.0 and (_touches_hand(flat, feet) or _touches_wave(flat, feet)):
		_drag_back(p)
		return
	_wind(flat, feet, delta)


## Winding: inside the glowing key's plate (even in the air, so you can jump a
## hand without leaving it), the key turns a little more every frame.
func _wind(flat: Vector2, feet: float, delta: float) -> void:
	var key := active_key()
	if key == null:
		return
	var on := flat.distance_to(Vector2(key.position.x, key.position.z)) < PLATE_RADIUS and feet < 2.5
	if on and not _was_on_plate:
		Sfx.play("plate_down", -4.0)
	_was_on_plate = on
	if not on:
		return
	key.progress = minf(key.progress + delta / float(phase().wind), 1.0)
	if key.progress >= 1.0:
		_hit(key)


## Is Tick touching one of the hands? A hand is a long, low bar from the hub
## out along its own -Z. We measure how far Tick's middle is from that bar's
## centre line (a segment), seen from above, and check he's low enough.
func _touches_hand(flat: Vector2, feet: float) -> bool:
	if feet > HAND_HEIGHT:
		return false
	for i in hands.size():
		var a := hands[i].rotation.y
		var dir := Vector2(-sin(a), -cos(a))         # the hand's -Z, seen from above
		var along := clampf(flat.dot(dir), 0.0, _hand_length[i])
		if along < HUB_RADIUS:
			continue                                  # under the hub: it can't reach there
		if flat.distance_to(dir * along) < HAND_WIDTH * 0.5 + TICK_RADIUS:
			return true
	return false


func _touches_wave(flat: Vector2, feet: float) -> bool:
	if feet > WAVE_HEIGHT:
		return false
	for w in _waves:
		if absf(flat.length() - float(w.r)) < 0.3 + TICK_RADIUS:
			return true
	return false


## The Keeper's time catches Tick: two seconds of forced rewind. He slides back
## along the way he came, and the key he was winding unwinds with him.
func _drag_back(p: Player) -> void:
	pulls += 1
	_grace = PULL_GRACE + PULL_FRAMES / 60.0
	TimeManager.pull_back(PULL_FRAMES)
	Sfx.play("rewind_start", 2.0)
	Sfx.play("grind", -2.0)
	p.shake_camera(0.4, 0.5)
	_burst(p.global_position + Vector3(0, 0.6, 0), 24, GOLD)
	var key := active_key()
	if key and key.progress > 0.05:
		_hint("unwound", "Being dragged back unwinds the key.\nJump over the Keeper's hands")
	else:
		_hint("dragged", "The Keeper's hands drag you back in time: jump over them")


## Waves of backward time: every few seconds in the last phase, the Keeper
## glows (a warning), then a gold ring runs out across the face.
func _run_waves(delta: float) -> void:
	var every: float = phase().wave
	if every > 0.0:
		_wave_t += delta
		if not _warned and _wave_t > every - WAVE_WARN:
			_warned = true
			Sfx.play("charge", -6.0)
			create_tween().tween_property(_halo, "light_energy", 6.0, WAVE_WARN)
		if _wave_t >= every:
			_wave_t = 0.0
			_warned = false
			_send_wave()
	for i in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		w.r = float(w.r) + WAVE_SPEED * delta
		var ring := w.node as MeshInstance3D
		var r: float = w.r
		ring.scale = Vector3(r, 1.0, r)
		if r > FACE_RADIUS + 0.5:
			ring.queue_free()
			_waves.remove_at(i)


func _send_wave() -> void:
	Sfx.play("flare", -4.0)
	create_tween().tween_property(_halo, "light_energy", 1.5, 0.4)
	# A ring of radius 1 (one thin torus), scaled out as it goes: scaling only
	# X and Z makes it wider without making it taller.
	var ring := MapProps.ring(1.0, 0.06, MapProps.mat(GOLD, 3.0), Vector3(0, 0.15, 0))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_waves.append({"node": ring, "r": HUB_RADIUS})


## The Keeper turns slowly to watch Tick.
func _turn_keeper(p: Player, delta: float) -> void:
	var to := to_local(p.global_position)
	var want := atan2(to.x, to.z)                  # the model looks along +Z
	keeper.rotation.y = lerp_angle(keeper.rotation.y, want, minf(delta * 1.5, 1.0))


# ---------------------------------------------------------------- hits

## A key is fully wound: it locks, the clock lurches forward, the sky gets a
## little lighter, and the Keeper staggers. Then the next phase.
func _hit(key: ClockKey) -> void:
	key.lock()
	hits += 1
	_was_on_plate = false
	health_changed.emit(hits_left(), MAX_HITS)
	Sfx.play("socket", 2.0)
	Sfx.play("boom", -4.0)
	var p := _player()
	if p:
		p.shake_camera(0.5, 0.7)
	_burst(key.global_position + Vector3(0, 1.5, 0), 40, DAWN)
	# The hands jump forward a whole hour (30 degrees), all at once: the clock
	# moves on, however hard the Keeper holds it back.
	for h in hands:
		var t := create_tween()
		t.tween_property(h, "rotation:y", h.rotation.y - deg_to_rad(30.0), 0.25) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var stagger := create_tween()
	stagger.tween_property(keeper, "scale", Vector3.ONE * 0.94, 0.12)
	stagger.tween_property(keeper, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_set_day(float(hits) / MAX_HITS * 0.6, 1.5)
	if hits >= MAX_HITS:
		_defeat()
		return
	_build_hands.call_deferred()
	keys[hits].wake()
	match hits:
		1:
			GameState.show_hint("The clock moved forward. Now wind the next key")
		2:
			GameState.show_hint("Last key. Its waves drag you back too: jump them")


func _defeat() -> void:
	is_defeated = true
	defeated.emit()
	Sfx.play("boss_down")
	for w in _waves:
		(w.node as Node).queue_free()
	_waves.clear()
	while TimeManager.is_rewinding or TimeManager.is_frozen:
		await get_tree().physics_frame
	await _play_dawn()

	# The exit rises in the first light of the morning.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var base := g.position
		g.position = base - Vector3(0, 3.0, 0)
		g.visible = true
		var rise := create_tween()
		rise.tween_property(g, "position", base, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Sfx.play("checkpoint")
		_burst(g.global_position + Vector3(0, 3.5, 0), 40, DAWN)
		await rise.finished
		g.set_deferred("monitoring", true)
	GameState.show_hint("The Great Clock is running again. The exit is open")
	is_finished = true


## The end, as a short shot with Tick locked, like the other bosses' ends.
## The Keeper doesn't fall: it lets go. Its hands stop, then turn FORWARD,
## slowly, ticking. Its gold fades (it lets its hour back into time), and it
## turns to the horizon as the sun comes up at last. Tick stands beside it.
##
## Rewinding is off during the shot and starts afresh after it, like after
## every boss.
func _play_dawn() -> void:
	TimeManager.end_level()
	var p := _player()
	if p:
		p.locked = true
		p.auto_walk = Vector3.ZERO
		# In front of the hub, a little to the side, facing the Keeper.
		var at := Vector3(-1.2, 0.05, 3.6)
		p.teleport(Transform3D(Basis(Vector3.UP, atan2(at.x, at.z)), to_global(at)))
		p.cam_yaw.rotation.y = 0.0
	keeper.rotation.y = atan2(-1.2, 3.6)             # looking down at Tick
	var cam := Camera3D.new()
	cam.fov = 55.0
	get_parent().add_child(cam)
	# (Clear of the keys' posts, which stand just outside each plate.)
	cam.global_position = to_global(Vector3(-4.0, 2.0, 7.6))
	cam.look_at(to_global(Vector3(-0.3, 2.4, 0)))
	cam.current = true

	# 1. The hands stop. Silence.
	for h in hands:
		create_tween().tween_property(h, "rotation:y", h.rotation.y + 0.1, 0.8) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_hand_speed.fill(0.0)
	await _pause(1.4)
	# 2. The Keeper lets go: its gold fades. The shimmer is ADDED on top of
	#    the model (blend_add), so fading its colour to black fades it out.
	Sfx.play("chime", -4.0)
	var fade := func(c: Color) -> void: _gold.set_shader_parameter("glow_color", c)
	create_tween().tween_method(fade, GOLD, Color.BLACK, 2.0)
	create_tween().tween_property(_halo, "light_energy", 0.0, 2.0)
	await _pause(2.1)
	if _mesh:
		_mesh.material_overlay = null
	# 3. The hands turn forward, one tick at a time.
	for k in 6:
		Sfx.play("tick", -4.0, 0.0)
		for h in hands:
			create_tween().tween_property(h, "rotation:y", h.rotation.y - deg_to_rad(6.0), 0.12)
		await _pause(0.55)
	# 4. It turns to the horizon, and the sun comes up.
	var turn := create_tween()
	turn.tween_property(keeper, "rotation:y", PI, 1.6).set_trans(Tween.TRANS_SINE)
	_set_day(1.0, 4.0)
	var wide := create_tween().set_parallel(true)
	wide.tween_property(cam, "global_position", to_global(Vector3(-1.5, 3.0, 10.5)), 4.0).set_trans(Tween.TRANS_SINE)
	await _pause(4.2)
	for k in 5:
		get_tree().create_timer(k * 0.18, false).timeout.connect(Sfx.play.bind("chime", -8.0))
	await _pause(1.2)

	if p and is_instance_valid(p):
		p.camera.current = true
		p.locked = false
	cam.queue_free()
	TimeManager.begin_level()         # a fresh, full rewind, from here on


func _hint(id: String, text: String) -> void:
	if _hinted.has(id):
		return
	_hinted[id] = true
	GameState.show_hint(text)


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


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
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.6, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- the sky

## Like the Echo, we light the sky by hand: a copy of the level's environment
## (so the file on disk never changes), blended from its own colours to SKY.
func _find_sky() -> void:
	var level := get_tree().current_scene
	if level == null:
		return
	var we := level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		_env = we.environment.duplicate(true)
		we.environment = _env
		var m := _env.sky.sky_material
		for k: String in SKY:
			_night[k] = m.get(k)
		_night["ambient"] = _env.ambient_light_color
		_night["fog"] = _env.fog_light_color
	_sun = level.get_node_or_null("Sun") as DirectionalLight3D
	if _sun:
		_sun_night = [_sun.light_color, _sun.light_energy, _sun.rotation.x]


func _set_day(to: float, seconds: float) -> void:
	create_tween().tween_method(_apply_day, _day, to, seconds).set_trans(Tween.TRANS_SINE)


func _apply_day(f: float) -> void:
	_day = f
	if _env and not _night.is_empty():
		var m := _env.sky.sky_material
		for k: String in SKY:
			m.set(k, (_night[k] as Color).lerp(SKY[k], f))
		_env.ambient_light_color = (_night.ambient as Color).lerp(DAWN, f)
		_env.fog_light_color = (_night.fog as Color).lerp(SKY.sky_horizon_color, f)
	if _sun and not _sun_night.is_empty():
		_sun.light_color = (_sun_night[0] as Color).lerp(DAWN, f)
		_sun.light_energy = lerpf(_sun_night[1], 1.3, f)
		# The sun climbs from just on the horizon (the level starts it there).
		_sun.rotation.x = lerpf(_sun_night[2], deg_to_rad(-16.0), f)


# ---------------------------------------------------------------- building

## The face's markings, drawn just above the round floor block: a brass rim,
## twelve hour marks, and a minute mark every 6 degrees. Nothing here collides.
func _build_face() -> void:
	var brass := MapProps.mat(BRASS, 0.0, 0.7, 0.35)
	var ink := MapProps.mat(Color(0.2, 0.17, 0.22), 0.0, 0.3, 0.6)
	var face := MapProps.cyl(FACE_RADIUS - 0.05, 0.02, MapProps.mat(Color(0.93, 0.88, 0.78), 0.0, 0.0, 0.8), Vector3(0, 0.01, 0))
	add_child(face)
	# The tower under the face, going down into the clouds (just to be seen:
	# you fall past it if you step off the edge).
	var stone := MapProps.mat(Color(0.42, 0.38, 0.45), 0.0, 0.1, 0.8)
	add_child(MapProps.cyl(FACE_RADIUS + 0.25, 0.5, brass, Vector3(0, -0.3, 0)))
	add_child(MapProps.cyl(FACE_RADIUS - 0.4, 60.0, stone, Vector3(0, -30.5, 0)))
	for k in 3:
		add_child(MapProps.ring(FACE_RADIUS - 0.25, 0.3, brass, Vector3(0, -4.0 - k * 6.0, 0)))
	add_child(MapProps.ring(FACE_RADIUS - 0.15, 0.12, brass, Vector3(0, 0.03, 0)))
	for k in 60:
		var a := deg_to_rad(k * 6.0)
		var hour := k % 5 == 0
		var size := Vector3(0.18, 0.03, 0.9) if hour else Vector3(0.06, 0.025, 0.35)
		var r := FACE_RADIUS - (0.85 if hour else 0.55)
		var mark := MapProps.box(size, brass if hour else ink, Vector3(-sin(a) * r, 0.03, -cos(a) * r))
		mark.rotation.y = a
		add_child(mark)


## The hub: a raised drum in the middle (solid: Tick can't walk through the
## Keeper), with a gear turning on its side.
func _build_hub() -> void:
	var brass := MapProps.mat(BRASS, 0.0, 0.75, 0.3)
	add_child(MapProps.cyl(HUB_RADIUS, HUB_HEIGHT, brass, Vector3(0, HUB_HEIGHT / 2.0, 0)))
	add_child(MapProps.ring(HUB_RADIUS, 0.08, MapProps.mat(GOLD, 1.5), Vector3(0, HUB_HEIGHT, 0)))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = HUB_RADIUS
	cyl.height = HUB_HEIGHT + 4.0                  # the Keeper's height too: no climbing on it
	shape.shape = cyl
	shape.position.y = cyl.height / 2.0
	body.add_child(shape)
	add_child(body)


## The Keeper's model (the same one as in the opening, at its crank), on the
## hub, playing its idle animation, with the gold shimmer of things that are
## out of time (the same shader as every gold object).
func _build_keeper() -> void:
	keeper = KEEPER_MODEL.instantiate()
	keeper.name = "Keeper"
	keeper.position.y = HUB_HEIGHT
	add_child(keeper)
	_anim = keeper.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim:
		_anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		_anim.play("Idle")
	_mesh = keeper.find_child("KeeperMesh", true, false) as MeshInstance3D
	_gold = ShaderMaterial.new()
	_gold.shader = GLOW_SHADER
	if _mesh:
		_mesh.material_overlay = _gold
	_halo = OmniLight3D.new()
	_halo.light_color = GOLD
	_halo.light_energy = 1.5
	_halo.omni_range = 7.0
	_halo.position.y = HUB_HEIGHT + 3.0
	add_child(_halo)


func _build_keys() -> void:
	for i in KEY_ANGLES.size():
		var a := deg_to_rad(KEY_ANGLES[i])
		var key := ClockKey.new()
		key.name = "Key%d" % (i + 1)
		key.position = Vector3(-sin(a) * KEY_DISTANCE, 0, -cos(a) * KEY_DISTANCE)
		key.rotation.y = a                            # its bow faces the hub
		add_child(key)
		keys.append(key)
	keys[0].wake()


## This phase's hands. They keep the angle the long hand had, so a new phase
## doesn't make it jump.
func _build_hands() -> void:
	var start := hands[0].rotation.y if not hands.is_empty() else 0.0
	for h in hands:
		h.queue_free()
	hands.clear()
	_hand_speed.clear()
	_hand_length.clear()
	var mat := MapProps.mat(GOLD, 0.8, 0.8, 0.3)
	for i in phase().hands.size():
		var spec: Array = phase().hands[i]
		var pivot := Node3D.new()
		pivot.rotation.y = start + i * PI * 0.66
		_face_hands.add_child(pivot)
		var length: float = spec[0]
		var bar := MapProps.box(Vector3(HAND_WIDTH, HAND_HEIGHT - 0.05, length - HUB_RADIUS), mat,
				Vector3(0, (HAND_HEIGHT - 0.05) / 2.0, -(HUB_RADIUS + length) / 2.0))
		pivot.add_child(bar)
		# A pointed tip, like a clock hand: a box turned 45 degrees.
		var tip := MapProps.box(Vector3(0.7, HAND_HEIGHT - 0.05, 0.7), mat, Vector3(0, (HAND_HEIGHT - 0.05) / 2.0, -length + 0.15))
		tip.rotation.y = PI / 4.0
		pivot.add_child(tip)
		hands.append(pivot)
		_hand_speed.append(spec[1])
		_hand_length.append(length)


# ================================================================= a key

## One of the three wind-up keys: a plate on the face, and a big key standing
## on it, like the one on Tick's back. `progress` (0..1) is how far it's wound:
## the key turns with it and a gold ring fills round the plate.
##
## It has a Rewindable, so rewinding unwinds it (that's the point: see the top
## of this file). Once locked (fully wound), it stops recording and ignores
## the rewind: the clock has moved on for good.
class ClockKey extends Node3D:
	var progress := 0.0
	var locked := false
	var awake := false             ## the glowing one: the key to wind now

	var _bow: Node3D               ## the turning part (shaft + bow)
	var _fill: MeshInstance3D      ## the gold disc that grows with progress
	var _plate_mat: StandardMaterial3D
	var _light: OmniLight3D
	var _rewind: Rewindable

	func _ready() -> void:
		var brass := MapProps.mat(KeeperOfDawn.BRASS, 0.0, 0.75, 0.3)
		# Brass, like the rest of the clock (a dark plate read as a hole).
		_plate_mat = MapProps.mat(Color(0.55, 0.44, 0.3), 0.0, 0.6, 0.45)
		add_child(MapProps.cyl(KeeperOfDawn.PLATE_RADIUS, 0.06, _plate_mat, Vector3(0, 0.03, 0)))
		add_child(MapProps.ring(KeeperOfDawn.PLATE_RADIUS, 0.07, brass, Vector3(0, 0.06, 0)))
		var fill_mat := MapProps.mat(KeeperOfDawn.DAWN, 1.2)
		_fill = MapProps.cyl(KeeperOfDawn.PLATE_RADIUS - 0.1, 0.02, fill_mat, Vector3(0, 0.07, 0))
		_fill.scale = Vector3(0.001, 1, 0.001)
		add_child(_fill)
		# The key stands just outside the plate, on the side away from the hub
		# (the key's -Z points outwards), so it never blocks Tick. Its post is
		# the shaft; the bow on top (two loops, like the key on Tick's back)
		# turns about the post as it winds.
		var back := Vector3(0, 0, -(KeeperOfDawn.PLATE_RADIUS + 0.6))
		add_child(MapProps.cyl(0.18, 2.2, brass, back + Vector3(0, 1.1, 0)))
		_bow = Node3D.new()
		_bow.position = back + Vector3(0, 2.2, 0)
		add_child(_bow)
		_bow.add_child(MapProps.box(Vector3(0.18, 0.5, 0.18), brass, Vector3(0, 0.25, 0)))
		# The bow: two solid wings, like a butterfly (open rings looked like
		# scissors). A flat cylinder stands up when turned about X.
		for side in [-1.0, 1.0]:
			var wing := MapProps.cyl(0.42, 0.12, brass, Vector3(side * 0.4, 0.85, 0))
			wing.rotation.x = PI / 2.0
			wing.scale = Vector3(1.0, 1.0, 1.25)      # a little taller than wide
			_bow.add_child(wing)
		_bow.add_child(MapProps.cyl(0.16, 0.2, brass, Vector3(0, 0.85, 0)))
		_light = OmniLight3D.new()
		_light.light_color = KeeperOfDawn.DAWN
		_light.light_energy = 0.0
		_light.omni_range = 4.0
		_light.position = Vector3(0, 1.5, 0)
		add_child(_light)
		_rewind = Rewindable.new()
		_rewind.record_transform = false
		add_child(_rewind)

	## Glow: this is the one to wind now.
	func wake() -> void:
		awake = true
		_plate_mat.emission_enabled = true
		_plate_mat.emission = KeeperOfDawn.DAWN
		_plate_mat.emission_energy_multiplier = 0.4
		create_tween().tween_property(_light, "light_energy", 1.6, 0.6)

	func lock() -> void:
		progress = 1.0
		locked = true
		awake = false
		_rewind.time_immune = true   # stops recording: rewinding can't unwind it now
		_plate_mat.emission_energy_multiplier = 1.0
		_light.light_energy = 2.5

	func _process(_delta: float) -> void:
		# The key turns three times while it winds; the disc grows.
		_bow.rotation.y = progress * TAU * 3.0
		var s := maxf(progress, 0.001)
		_fill.scale = Vector3(s, 1, s)

	func _rewind_capture() -> Dictionary:
		return {"w": progress}

	func _rewind_apply(state: Dictionary) -> void:
		if not locked:
			progress = state.w
