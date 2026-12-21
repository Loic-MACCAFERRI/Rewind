class_name Stormcaller
extends Node3D
## THE STORMCALLER, World 5's boss: a storm (not a Keeper: it has no
## hour of its own). When the day broke into pieces, it began gathering the SHARDS before they could fall into the
## clouds, and it never stopped (LORE.md). A body of storm cloud, a gold mask, a
## crown of gold spikes, and the shards it has already caught circling round it.
##
## Put this node at the centre of the arena, at floor height. The arena's floor
## is an ordinary block of the level; this script builds the rest: the
## springs, the blinking blocks, the shard, the lightning and the Stormcaller.
##
## How the fight works
##   - A shard of the day floats high over the arena. Springs and blinking
##     blocks lead up to it (a different, longer climb for each hit: CLIMBS).
##   - Meanwhile the Stormcaller circles out of reach, and lightning strikes the
##     floor where you stand: a ring on the ground shows where, about a second
##     ahead. It never strikes high up: climbing is the way out of the storm.
##   - Touch the shard and the Stormcaller dives in to save it: it snatches the
##     shard out of your hands and its wind HURLS YOU OFF THE SKY. Then it stays
##     there for a moment, right where you were, the shard held to its chest.
##   - REWIND: you fly back the way you came, and the way you came goes
##     straight THROUGH it. It's gold, so it can't go back out of your way: you
##     burst through its chest. That's the hit (see _check_rammed). A trail of
##     blue lights shows the path you'd take.
##   - Too slow, and it leaves with the shard. It drops it at the same place a
##     few seconds later: climb again.
##   - After 3 hits it lets go of every shard, and its storm clears.
##
## How it treats time
##   Like every boss it's gold: rewinding doesn't move it or undo a hit, so this
##   node has no Rewindable. What it DOES to you can be undone, and that's the
##   weapon: in the other fights you rewind a box or a light, here it's Tick
##   himself. Only death pauses it, which makes falling into the clouds no
##   disaster: it waits up there while you decide to rewind.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Stormcaller"
@export var goal: NodePath                    ## hidden exit, shown once beaten
@export var defeat_caption := "storm cleared" ## shown on the boss bar when beaten

const MAX_HITS := 3
## Per phase (one per hit taken): seconds between two lightning volleys, how
## long the ring on the ground warns you, and how many bolts in a volley.
const PHASES := [
	{"gap": 2.4, "warn": 1.1, "bolts": 1},
	{"gap": 2.1, "warn": 1.0, "bolts": 2},
	{"gap": 1.8, "warn": 0.9, "bolts": 3},
]
const START_DELAY := 4.0      ## calm when the level starts, and after each hit
const BOLT_RADIUS := 1.4      ## a bolt kills this close to its middle...
const BOLT_HEIGHT := 2.5      ## ...up to this high above the floor

## The way up to the shard, per phase. Positions are on the top surface:
##   springs: where you take off
##   blocks:  [middle, start in the rhythm 0..1, gold?]. Gold ones don't rewind.
##   stones:  small islands that are always there
##   shard:   where the shard floats
## A spring throws Tick 4.9 m up, and he jumps 2 m up and about 4.5 m far.
const CLIMBS := [
	{"springs": [Vector3(-4.5, 0, 2.5)],
		"blocks": [[Vector3(-4.5, 3.9, -2.2), 0.0, false]],
		"stones": [],
		"shard": Vector3(-4.5, 5.2, -2.6)},
	{"springs": [Vector3(4.5, 0, 3.8)],
		"blocks": [[Vector3(4.5, 3.9, -0.6), 0.0, false], [Vector3(1.2, 5.3, -5.4), 0.8, false]],
		"stones": [],
		"shard": Vector3(1.2, 6.6, -5.6)},
	{"springs": [Vector3(0, 0, 5.2), Vector3(-6.0, 5.4, -6.6)],
		"blocks": [[Vector3(-3.8, 3.9, 3.4), 0.0, false], [Vector3(-6.2, 5.0, -1.4), 0.75, true],
			[Vector3(-0.6, 8.6, -6.6), 0.0, false]],
		"stones": [Vector3(-6.0, 5.4, -6.6)],
		"shard": Vector3(-0.4, 9.9, -6.6)},
]
const BLOCK_ON := 2.8         ## a blinking block is there this long...
const BLOCK_OFF := 1.2        ## ...and gone this long

const GRAB_REACH := 1.3       ## Tick touches the shard from this close
const DIVE_TIME := 0.55       ## from the grab to the Stormcaller being there
## It stays with its shard this long: your time to rewind. Together with the
## dive it must stay under the 3 s a rewind can reach back.
const HOLD_TIME := 2.4
const GUST_REACH := 7.0       ## its wind throws Tick from this far
const GUST := Vector2(13.0, 5.5)     ## ...this fast: outwards, up
## Dragged back this close to its heart: a hit. A bit more than GRAB_REACH, so
## the way back always passes close enough, and small enough that Tick is above
## the last block again when it happens.
const RAM_REACH := 1.5
const LEAVE_TIME := 1.0
const SHARD_BACK := 2.5       ## seconds until a saved shard is there again
const MISS_HINTS := 2         ## say "too late" this many times, no more

const ORBIT_RADIUS := 18.0    ## it circles the arena this far out (clear of the camera)...
const ORBIT_HEIGHT := 6.5     ## ...and this high
const ORBIT_SPEED := 0.22     ## radians per second

const MAT_GOLD := preload("res://materials/gold.tres")
const SPRING_SCENE := preload("res://scenes/objects/bounce_pad.tscn")
const BLOCK_SCENE := preload("res://scenes/objects/phase_block.tscn")
const GOLD_BLOCK_SCENE := preload("res://scenes/objects/gold_phase_block.tscn")
const STORM := Color(0.27, 0.31, 0.42)      ## its clouds...
const CLEAR := Color(0.97, 0.98, 1.0)       ## ...and once the storm is over
const SPARK := Color(0.75, 0.95, 1.0)       ## lightning, and its eyes
const DAYLIGHT := Color(1.0, 0.93, 0.82)    ## the shards
const TRAIL := Color(0.1, 0.5, 1.0)         ## Tick's way back (the blue of his spring)

enum Mood { CIRCLE, DIVE, HOLD, LEAVE }

var hits := 0
var is_defeated := false      ## the fight is over (no more danger)
var is_finished := false      ## ...and the defeat is done, exit open
## While true (its introduction cutscene, StormcallerIntro), it only circles
## the arena: no lightning, and the shard shows up but can't be taken.
var calm := false

var _mood := Mood.CIRCLE
var _timer := 0.0
var _orbit := -PI / 2.0       ## its angle round the arena (it starts at the back)
var _from := Vector3.ZERO     ## where the current move (dive, leave) started
var _volley := START_DELAY    ## seconds until the next lightning
var _bolts: Array[Dictionary] = []   ## rings on the ground: {at, left, warn, node, disc}
var _shard_in := 1.0          ## seconds until the shard shows up (0 or less: it's there)
var _path: Array[Vector3] = []       ## where Tick was, each frame of the last 3 s
var _miss_hints := 0
var _hold_hinted := false
var _time := 0.0

# Built in _ready:
var _body: Node3D             ## the Stormcaller. Its origin is its HEART, where it holds the shard
var _clouds: Array[MeshInstance3D] = []
var _cloud_mat: StandardMaterial3D
var _mask: Node3D
var _hands: Array[Node3D] = []
var _hoard: Array[MeshInstance3D] = []   ## the shards circling round it
var _hoard_ring: Node3D
var _flicker: OmniLight3D     ## lightning inside its clouds
var _shard: Node3D            ## the shard you climb to
var _climb: Node3D            ## the springs and blocks of this phase
var _dots: MultiMeshInstance3D           ## the trail


func _ready() -> void:
	add_to_group("boss")
	_build_body()
	_build_shard()
	_build_trail()
	_build_climb()
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)
	_body.position = _orbit_spot()
	_face_tick(1.0)
	health_changed.emit(MAX_HITS - hits, MAX_HITS)


func hits_left() -> int:
	return MAX_HITS - hits


## The shard you can climb to is there now. For the tests.
func shard_ready() -> bool:
	return _shard_in <= 0.0 and _mood == Mood.CIRCLE and not is_defeated


## Where this phase's shard is, relative to this node.
func shard_spot() -> Vector3:
	return CLIMBS[mini(hits, MAX_HITS - 1)].shard


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	var p := _player()
	if p == null or is_defeated:
		return
	_remember_path(p)
	if TimeManager.is_frozen and not TimeManager.is_rewinding:
		_show_trail()
		return            # Tick is dead: everything waits for you to rewind or give up
	_time += delta
	if calm:
		_orbit += ORBIT_SPEED * delta
		_body.position = _body.position.lerp(_orbit_spot(), 1.0 - exp(-3.0 * delta))
		_face_tick(delta * 4.0)
		if _shard_in > 0.0:
			_run_shard(delta, p)              # (it only counts down while _shard_in > 0)
		_animate(delta)
		return
	_run_mood(delta, p)
	if is_defeated:
		return            # that was the last hit
	_run_lightning(delta, p)
	_animate(delta)
	_show_trail()


func _run_mood(delta: float, p: Player) -> void:
	match _mood:
		Mood.CIRCLE:
			_orbit += ORBIT_SPEED * delta
			_body.position = _body.position.lerp(_orbit_spot(), 1.0 - exp(-3.0 * delta))
			_face_tick(delta * 4.0)
			_run_shard(delta, p)
		Mood.DIVE:
			# Faster and faster, straight at the shard.
			_timer -= delta
			var f := 1.0 - clampf(_timer / DIVE_TIME, 0.0, 1.0)
			_body.position = _from.lerp(shard_spot(), f * f)
			_face_tick(delta * 10.0)
			if _timer <= 0.0:
				_snatch(p)
		Mood.HOLD:
			_body.position = shard_spot()
			if TimeManager.is_rewinding:
				# Its clock waits while you rewind: once you've understood what to
				# do and started in time, it can't slip away at the last moment.
				_check_rammed(p)
				return
			_face_tick(delta * 4.0)
			_timer -= delta
			if _timer <= 0.0:
				_leave(SHARD_BACK)
				if _miss_hints < MISS_HINTS:
					_miss_hints += 1
					GameState.show_hint("Too late: it kept the shard. Rewind while it's still there")
		Mood.LEAVE:
			_timer -= delta
			var f := 1.0 - clampf(_timer / LEAVE_TIME, 0.0, 1.0)
			_body.position = _from.lerp(_orbit_spot(), smoothstep(0.0, 1.0, f))
			_face_tick(delta * 4.0)
			if _timer <= 0.0:
				_mood = Mood.CIRCLE


## The shard appears at the top of the climb, and waits to be touched.
func _run_shard(delta: float, p: Player) -> void:
	var at := to_global(shard_spot())
	if _shard_in > 0.0:
		_shard_in -= delta
		if _shard_in <= 0.0:
			_shard.visible = true
			_shard.position = shard_spot()
			_burst(at, 24, DAYLIGHT)
			Sfx.play_at("chime", at, -2.0)
		return
	if TimeManager.is_rewinding or p.dead:
		return
	if (p.global_position + Vector3.UP * 0.6).distance_to(at) < GRAB_REACH:
		_grab()


## Tick has touched the shard. A shard of the day IS time, so it fills his
## spring: the rewind he's about to need is always there.
func _grab() -> void:
	TimeManager.meter = TimeManager.METER_MAX
	_mood = Mood.DIVE
	_timer = DIVE_TIME
	_from = _body.position
	Sfx.play("chime", -2.0)
	Sfx.play("charge", -2.0, 0.0)
	_burst(to_global(shard_spot()), 30, DAYLIGHT)


## It arrives, takes the shard, and its wind throws Tick off the sky: outwards,
## away from the middle of the arena.
func _snatch(p: Player) -> void:
	var at := to_global(shard_spot())
	_mood = Mood.HOLD
	_timer = HOLD_TIME
	_body.position = shard_spot()
	Sfx.play("boom", -2.0)
	Sfx.play("flare", -4.0)
	_wind_ring(at)
	p.shake_camera(0.35, 0.6)
	if TimeManager.is_rewinding or p.dead:
		return
	if p.global_position.distance_to(at) < GUST_REACH:
		var out := at - global_position
		out = Vector3(out.x, 0, out.z).normalized()
		p.knock_back(out * GUST.x + Vector3.UP * GUST.y, 0.8)
	if not _hold_hinted:
		_hold_hinted = true
		GameState.show_hint("It threw you off! Rewind: your way back goes right through it")


## Time running backwards drags Tick along the path he came, and it leads
## through the Stormcaller, who can't go back with him: a hit.
func _check_rammed(p: Player) -> void:
	var tick := p.global_position + Vector3.UP * 0.6
	if tick.distance_to(to_global(shard_spot())) < RAM_REACH:
		_hit(p)


## Fly back to its circle. The next shard shows up `shard_in` seconds after that.
func _leave(shard_in: float) -> void:
	_mood = Mood.LEAVE
	_timer = LEAVE_TIME
	_from = _body.position
	_shard.visible = false
	_shard_in = shard_in


func _orbit_spot() -> Vector3:
	return Vector3(cos(_orbit) * ORBIT_RADIUS, ORBIT_HEIGHT + sin(_time * 1.1) * 0.6, sin(_orbit) * ORBIT_RADIUS)


## Turn its mask (its +Z side) towards Tick, by at most `f` of the way.
func _face_tick(f: float) -> void:
	var p := _player()
	if p == null:
		return
	var d := to_local(p.global_position) - _body.position
	if Vector2(d.x, d.z).length() > 0.5:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(d.x, d.z), minf(f, 1.0))


# ---------------------------------------------------------------- lightning

## Volleys of lightning on the floor. Only the first bolt aims at Tick; the
## others land where he's running to, and at random.
func _run_lightning(delta: float, p: Player) -> void:
	var ph: Dictionary = PHASES[mini(hits, PHASES.size() - 1)]
	if _mood == Mood.CIRCLE and not TimeManager.is_rewinding:
		_volley -= delta
	if _volley <= 0.0:
		_volley = ph.gap
		var at := to_local(p.global_position)
		var ahead := at + Vector3(p.velocity.x, 0, p.velocity.z) * float(ph.warn) * 0.9
		var high := at.y > BOLT_HEIGHT        # up there he's safe: it strikes anywhere
		for k in int(ph.bolts):
			var spot := at if k == 0 else ahead
			if high or k == 2:
				spot = Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
			elif k == 1 and ahead.distance_to(at) < BOLT_RADIUS * 1.5:
				spot = at + Vector3(BOLT_RADIUS * 2.2, 0, 0).rotated(Vector3.UP, randf() * TAU)
			_warn_bolt(Vector3(clampf(spot.x, -7.5, 7.5), 0, clampf(spot.z, -7.5, 7.5)), ph.warn)
	# The lightning is the Stormcaller's, so it's outside of time too: it keeps
	# coming while you rewind (Player.die ignores it then).
	for i in range(_bolts.size() - 1, -1, -1):
		var b := _bolts[i]
		b.left -= delta
		var f := clampf(1.0 - b.left / b.warn, 0.01, 1.0)
		(b.disc as Node3D).scale = Vector3(f, 1, f)         # the disc fills the ring: then it strikes
		if b.left <= 0.0:
			_strike(b.at, p)
			(b.node as Node3D).queue_free()
			_bolts.remove_at(i)


func _warn_bolt(at: Vector3, warn: float) -> void:
	var n := Node3D.new()
	n.position = at + Vector3(0, 0.04, 0)
	n.add_child(MapProps.ring(BOLT_RADIUS, 0.12, MapProps.mat(Color(1.0, 0.25, 0.22), 1.6)))
	var fill := MapProps.mat(Color(1.0, 0.3, 0.25, 0.45), 0.8)
	fill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var disc := MapProps.cyl(BOLT_RADIUS, 0.02, fill)
	n.add_child(disc)
	add_child(n)
	_bolts.append({"at": at, "left": warn, "warn": warn, "node": n, "disc": disc})
	Sfx.play_at("tick", to_global(at), 0.0)


func _strike(at: Vector3, p: Player) -> void:
	_draw_bolt(at)
	Sfx.play_at("snap", to_global(at), 2.0)
	Sfx.play_at("boom", to_global(at), -8.0)
	_burst(to_global(at) + Vector3(0, 0.2, 0), 20, SPARK)
	var d := to_local(p.global_position) - at
	p.shake_camera(clampf(0.25 - d.length() * 0.02, 0.0, 0.25), 0.3)
	if Vector2(d.x, d.z).length() < BOLT_RADIUS and d.y < BOLT_HEIGHT and d.y > -1.0:
		p.die()


## A jagged bolt from high up down to `at`, gone in a fifth of a second.
func _draw_bolt(at: Vector3) -> void:
	var n := Node3D.new()
	add_child(n)
	var m := MapProps.mat(SPARK, 6.0)
	var from := at
	for k in 9:
		var to := at + Vector3(randf_range(-1.1, 1.1), (k + 1) * 2.4, randf_range(-1.1, 1.1))
		var piece := MapProps.box(Vector3(0.16, 0.16, from.distance_to(to)), m)
		n.add_child(piece)
		piece.look_at_from_position(to_global((from + to) / 2.0), to_global(to), Vector3.RIGHT)
		from = to
	var light := OmniLight3D.new()
	light.light_color = SPARK
	light.light_energy = 6.0
	light.omni_range = 12.0
	light.position = at + Vector3(0, 2, 0)
	n.add_child(light)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.18)
	tw.tween_callback(n.queue_free)


func _clear_bolts() -> void:
	for b in _bolts:
		(b.node as Node3D).queue_free()
	_bolts.clear()


# ---------------------------------------------------------------- the trail

## Remember where Tick was, so his way back can be shown. (His Rewindable keeps
## the same thing, with much more in it; this is only for the eye.)
func _remember_path(p: Player) -> void:
	if TimeManager.is_rewinding:
		_path.pop_back()
	elif not TimeManager.is_frozen:
		_path.append(p.global_position + Vector3.UP * 0.6)
		if _path.size() > TimeManager.MAX_FRAMES:
			_path.pop_front()


## Blue lights along Tick's way back, one every few frames, while the
## Stormcaller stands in it.
func _show_trail() -> void:
	_dots.visible = _mood == Mood.HOLD and not is_defeated
	if not _dots.visible:
		return
	var n := 0
	var i := _path.size() - 4        # (not on Tick himself)
	while i >= 0 and n < _dots.multimesh.instance_count:
		_dots.multimesh.set_instance_transform(n, Transform3D(Basis(), _path[i]))
		n += 1
		i -= 3
	_dots.multimesh.visible_instance_count = n


# ---------------------------------------------------------------- hits

func _hit(p: Player) -> void:
	var at := to_global(shard_spot())      # (before `hits` moves on to the next one)
	hits += 1
	_burst(at, 60, DAYLIGHT)
	_burst(at, 40, SPARK)
	_wind_ring(at)
	p.shake_camera(0.5, 0.9)
	Sfx.play("snap", 2.0)
	Sfx.play("boom", 0.0)
	Sfx.play("crumble", 0.0)
	_crack_mask()
	_clear_bolts()
	_calm_wind(p)
	_volley = START_DELAY
	_leave(3.0)
	health_changed.emit(MAX_HITS - hits, MAX_HITS)
	if hits >= MAX_HITS:
		_defeat()
		return
	if hits == 1:
		GameState.show_hint(tr("You burst right through it! The climb gets longer. %d to go") % (MAX_HITS - hits))
	else:
		GameState.show_hint(tr("Careful, the gold block doesn't rewind! %d to go") % (MAX_HITS - hits))
	_next_climb()


## The wind that threw Tick is spent. Without this, letting go of the rewind
## right at the hit would give him back the speed of that moment, which is the
## speed of being thrown: off the sky again, after doing everything right. So he
## gets a little hop instead, and lands on the last block. (If he rewinds
## further, to before the wind, his own speed of that moment is right.)
func _calm_wind(p: Player) -> void:
	await TimeManager.rewind_stopped
	if is_instance_valid(p) and not p.dead and p._knocked > 0.0:
		p.knock_back(Vector3.UP * 4.0, 0.0)


## The way up changes. The old one stays a moment, so Tick isn't dropped the
## instant he's back on it.
func _next_climb() -> void:
	await get_tree().create_timer(2.2, false).timeout
	while TimeManager.is_rewinding or TimeManager.is_frozen:
		await get_tree().physics_frame
	if not is_defeated:
		_build_climb()


# ---------------------------------------------------------------- the look

func _animate(delta: float) -> void:
	# Its clouds breathe, and lightning flickers inside them.
	for k in _clouds.size():
		_clouds[k].scale = Vector3.ONE * (1.0 + 0.05 * sin(_time * 1.7 + k * 1.3))
	_flicker.light_energy = 5.0 if fmod(_time * 1.3, 2.3) < 0.12 or fmod(_time, 3.1) < 0.07 else 0.6
	_hoard_ring.rotation.y += delta * 0.8
	# Its hands: open at its sides, or closed round the shard at its heart.
	for k in _hands.size():
		var side := -1.0 if k == 0 else 1.0
		var want := Vector3(side * 2.9, 0.2 + 0.25 * sin(_time * 1.4 + k), 0.6)
		if _mood == Mood.HOLD:
			want = Vector3(side * 0.95, -0.1, 0.5)
		_hands[k].position = _hands[k].position.lerp(want, 1.0 - exp(-9.0 * delta))
	_shard.rotation.y += delta * 1.5


## A dark crack down the mask, one more per hit.
func _crack_mask() -> void:
	var m := MapProps.mat(Color(0.35, 0.2, 0.08), 0.0)      # dark: light would hide its face
	var x: float = [0.35, -0.5, 0.0][mini(hits - 1, 2)]
	var y := 0.75
	for k in 4:
		var piece := MapProps.box(Vector3(0.07, 0.42, 0.05), m, Vector3(x, y, _mask_front(x, y)))
		piece.rotation.z = 0.5 if k % 2 == 0 else -0.5
		_mask.add_child(piece)
		x += 0.1 if k % 2 == 0 else -0.1
		y -= 0.36


## How far forward the mask's rounded front is at (x, y): it's a ball squeezed
## to 2.4 x 3 x 0.8 m.
func _mask_front(x: float, y: float) -> float:
	return 0.4 * sqrt(maxf(1.0 - pow(x / 1.2, 2) - pow(y / 1.5, 2), 0.0)) + 0.02


## A ring of wind racing outwards.
func _wind_ring(at: Vector3) -> void:
	var m := MapProps.mat(Color(0.9, 0.97, 1.0, 0.7), 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var r := MapProps.ring(1.0, 0.12, m)
	add_child(r)
	r.global_position = at
	var tw := create_tween().set_parallel(true)
	tw.tween_property(r, "scale", Vector3(9, 3, 9), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(r.queue_free)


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
	p.scale_amount_max = 0.16
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	m.material = MapProps.mat(color, 3.0)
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
	# The last hit lands while you rewind: let that rewind end first.
	while TimeManager.is_rewinding or TimeManager.is_frozen:
		await get_tree().physics_frame
	await _play_letting_go()

	# The exit rises in a flash of daylight.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var light := OmniLight3D.new()
		light.light_color = DAYLIGHT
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
		_burst(g.global_position + Vector3(0, 3.5, 0), 40, DAYLIGHT)
		await rise.finished
		g.set_deferred("monitoring", true)
	GameState.show_hint("The Stormcaller let the shards go. The exit is open")
	is_finished = true


## The end, as a short shot with Tick locked, like the Foreman's fall. It isn't
## a villain: it was trying to save the day, piece by piece, by never letting
## go. So it isn't destroyed. A last clap of thunder shakes the sky, it opens
## its hands, the shards fly home one by one, its mask drops off, and what is
## left is an ordinary white cloud that drifts apart in the sun.
##
## Tick may be anywhere now, even falling past the edge, so he's put on the
## arena at the camera cut. Rewinding is off during the shot and starts afresh
## after it: the blocks he'd rewind onto are gone.
func _play_letting_go() -> void:
	TimeManager.end_level()
	var p := _player()
	if p:
		p.locked = true
		p.auto_walk = Vector3.ZERO
		p.teleport(Transform3D(Basis(), to_global(Vector3(0, 0.05, 4.5))))     # facing it
	_climb.queue_free()
	_climb = null
	_body.position = Vector3(0, 5.2, -6.0)
	_body.rotation = Vector3.ZERO
	var cam := Camera3D.new()
	cam.fov = 60.0
	get_parent().add_child(cam)
	cam.global_position = to_global(Vector3(5.5, 2.2, 9.5))
	cam.look_at(to_global(Vector3(-0.6, 4.6, -4.0)))
	cam.current = true

	# 1. Thunder: it shudders, and the whole picture with it.
	for k in 3:
		_draw_bolt([Vector3(-5.0, 0, -3.0), Vector3(5.5, 0, -5.0), Vector3(0, 0, -7.5)][k])
		Sfx.play("snap", 2.0)
		Sfx.play("boom", 4.0)
		_shake_shot(cam, 0.35 + 0.2 * k, 0.5)
		var jolt := create_tween()
		jolt.tween_property(_body, "rotation:z", 0.16 if k % 2 == 0 else -0.16, 0.1)
		jolt.tween_property(_body, "rotation:z", 0.0, 0.25)
		await _pause(0.42)

	# 2. It opens its hands, and the shards fly home.
	var open := create_tween().set_parallel(true)
	for k in _hands.size():
		var side := -1.0 if k == 0 else 1.0
		open.tween_property(_hands[k], "position", Vector3(side * 3.3, 1.6, 0.8), 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for k in _hoard.size():
		var s := _hoard[k]
		s.reparent(self)
		var fly := create_tween()
		fly.tween_interval(0.3 + k * 0.14)
		fly.tween_callback(Sfx.play.bind("chime", -10.0))
		fly.tween_property(s, "position", s.position + Vector3((k - 3.5) * 2.5, 34, -8), 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fly.tween_callback(s.queue_free)
	# 3. The storm goes out of its clouds...
	var clear := create_tween().set_parallel(true)
	clear.tween_property(_cloud_mat, "albedo_color", CLEAR, 1.8)
	clear.tween_property(_cloud_mat, "emission", CLEAR, 1.8)
	clear.tween_property(_flicker, "light_energy", 0.0, 0.5)
	await _pause(1.5)
	# 4. ...and the mask falls off it, over the edge of the sky.
	_mask.reparent(self)
	var drop := create_tween().set_parallel(true)
	drop.tween_property(_mask, "position:y", -26.0, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_property(_mask, "position:z", -10.5, 1.0)      # clear of the arena's edge
	drop.tween_property(_mask, "rotation:x", -2.2, 1.5)
	await _pause(0.9)
	# 5. What's left drifts apart.
	var drift := create_tween().set_parallel(true)
	for h in _hands:
		drift.tween_property(h, "scale", Vector3.ONE * 0.01, 1.2)
	for k in _clouds.size():
		var away := Vector3(_clouds[k].position.x * 1.2 + (0.8 if k % 2 == 0 else -0.8), 0.8, 0.0)
		drift.tween_property(_clouds[k], "position", _clouds[k].position + away, 1.8).set_trans(Tween.TRANS_SINE)
		drift.tween_property(_clouds[k], "scale", Vector3.ONE * 0.01, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await drift.finished
	_body.queue_free()
	_mask.queue_free()

	if p and is_instance_valid(p):
		p.camera.current = true
		p.locked = false
	cam.queue_free()
	TimeManager.begin_level()         # a fresh, full rewind, from here on


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


## Shake the shot's own camera (Player.shake_camera only moves Tick's).
func _shake_shot(cam: Camera3D, strength: float, time: float) -> void:
	var shake := func(left: float) -> void:
		cam.h_offset = randf_range(-1, 1) * strength * left * left
		cam.v_offset = randf_range(-1, 1) * strength * left * left
	cam.create_tween().tween_method(shake, 1.0, 0.0, time)


# ---------------------------------------------------------------- building

## The springs, blinking blocks and stones of this phase's climb.
func _build_climb() -> void:
	if _climb:
		for n in _climb.get_children():
			_burst((n as Node3D).global_position, 10, SPARK)
		_climb.queue_free()
	_climb = Node3D.new()
	var c: Dictionary = CLIMBS[mini(hits, MAX_HITS - 1)]
	for at: Vector3 in c.stones:
		_climb.add_child(_stone(at))
	for at: Vector3 in c.springs:
		var spring: Node3D = SPRING_SCENE.instantiate()
		spring.position = at
		_climb.add_child(spring)
	for b: Array in c.blocks:
		var block: PhaseBlock = (GOLD_BLOCK_SCENE if b[2] else BLOCK_SCENE).instantiate()
		block.size = Vector3(3, 0.5, 3)
		block.on_time = BLOCK_ON
		block.off_time = BLOCK_OFF
		block.phase = b[1]
		block.position = (b[0] as Vector3) - Vector3(0, 0.25, 0)
		_climb.add_child(block)
	add_child(_climb)


## A small island: a slab with a rough point of rock hanging under it.
func _stone(at: Vector3) -> StaticBody3D:
	var stone := StaticBody3D.new()
	stone.position = at
	var size := Vector3(3.2, 0.6, 3.2)
	stone.add_child(MapProps.box(size, MapProps.mat(Color(0.9, 0.88, 0.82), 0.0, 0.0, 0.8), Vector3(0, -0.3, 0)))
	stone.add_child(MapProps.cyl(0.3, 1.8, MapProps.mat(Color(0.62, 0.58, 0.55), 0.0, 0.0, 0.9), Vector3(0, -1.5, 0), 1.7, 7))
	var s := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	s.shape = box
	s.position = Vector3(0, -0.3, 0)
	stone.add_child(s)
	return stone


## The Stormcaller: a heap of round storm clouds tapering to a tail, a gold
## mask with a crown of spikes, and two gold hands. Its heart is at the origin.
func _build_body() -> void:
	_body = Node3D.new()
	add_child(_body)
	_cloud_mat = MapProps.mat(STORM, 0.25, 0.0, 1.0)   # glows a little, so its shaded side isn't black
	for c in [[0.0, 0.2, -1.5, 1.7], [-1.5, 1.0, -1.4, 1.4], [1.5, 1.0, -1.4, 1.4], [0.0, 1.9, -1.5, 1.6],
			[-2.5, 0.5, -1.2, 0.95], [2.5, 0.5, -1.2, 0.95], [-0.9, -1.3, -1.4, 1.2], [0.9, -1.4, -1.4, 1.15],
			[0.1, -2.5, -1.5, 1.05], [0.5, -3.5, -1.7, 0.75], [0.2, -4.3, -2.0, 0.5], [0.0, 3.4, -1.1, 1.25]]:
		var ball := MapProps.ball(c[3], _cloud_mat, Vector3(c[0], c[1], c[2]))
		_body.add_child(ball)
		_clouds.append(ball)
	_flicker = OmniLight3D.new()
	_flicker.light_color = SPARK
	_flicker.omni_range = 9.0
	_flicker.position = Vector3(0, 1.2, 1.2)
	_body.add_child(_flicker)
	# The mask.
	_mask = Node3D.new()
	_mask.position = Vector3(0, 3.5, 0.1)
	_body.add_child(_mask)
	var face := MapProps.ball(0.5, MAT_GOLD)
	face.scale = Vector3(2.4, 3.0, 0.8)
	_mask.add_child(face)
	var eye_mat := MapProps.mat(SPARK, 5.0)
	for x: float in [-0.45, 0.45]:
		var eye := MapProps.box(Vector3(0.5, 0.13, 0.06), eye_mat, Vector3(x, 0.2, _mask_front(x, 0.2)))
		eye.rotation = Vector3(0, x * 0.5, -x * 0.6)     # drooping outwards: sad more than angry
		_mask.add_child(eye)
	for k in 7:
		var a := (k - 3) * 0.36
		var tall := 1.5 - absf(k - 3) * 0.2
		var spike := MapProps.cyl(0.14, tall, MAT_GOLD,
				Vector3(sin(a) * (1.1 + tall / 2.0), cos(a) * (1.4 + tall / 2.0), -0.1), 0.0, 8)
		spike.rotation.z = -a
		_mask.add_child(spike)
	# The hands: a palm and four fingers each.
	for k in 2:
		var hand := Node3D.new()
		hand.position = Vector3(-2.9 if k == 0 else 2.9, 0.2, 0.6)
		var palm := MapProps.ball(0.5, MAT_GOLD)
		palm.scale = Vector3(0.6, 1.0, 0.9)
		hand.add_child(palm)
		for f in 4:
			var finger := MapProps.box(Vector3(0.14, 0.16, 0.6), MAT_GOLD, Vector3(0, 0.33 - f * 0.22, 0.6))
			finger.rotation.y = 0.35 if k == 0 else -0.35
			hand.add_child(finger)
		_body.add_child(hand)
		_hands.append(hand)
	# The shards it has already caught.
	_hoard_ring = Node3D.new()
	_hoard_ring.position = Vector3(0, 0.6, -1.4)
	_body.add_child(_hoard_ring)
	for k in 8:
		var s := _crystal(0.22 + 0.06 * (k % 3))
		var a := k * TAU / 8.0
		s.position = Vector3(cos(a) * 3.9, 0.5 * sin(a * 2.0), sin(a) * 3.9)
		_hoard_ring.add_child(s)
		_hoard.append(s)


## A shard of the day. (A ball with only 4 sides and 1 ring between its poles
## is an eight-sided crystal.)
func _crystal(r: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 3.6
	mesh.radial_segments = 4
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = MapProps.mat(DAYLIGHT, 1.6, 0.0, 0.2)
	return mi


## The shard you climb to, with a beam of daylight so it's seen from anywhere.
func _build_shard() -> void:
	_shard = Node3D.new()
	_shard.add_child(_crystal(0.42))
	var m := MapProps.mat(Color(1.0, 0.95, 0.85, 0.3), 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shard.add_child(MapProps.cyl(0.14, 40.0, m, Vector3(0, 21.0, 0), 0.14, 12))
	var light := OmniLight3D.new()
	light.light_color = DAYLIGHT
	light.omni_range = 6.0
	light.light_energy = 2.0
	_shard.add_child(light)
	_shard.visible = false
	add_child(_shard)


## The trail: many copies of one little ball, drawn in one go.
func _build_trail() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.18
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = MapProps.mat(TRAIL, 0.9)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = 60
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = mm
	_dots.top_level = true        # its points are in world space
	_dots.visible = false
	add_child(_dots)
