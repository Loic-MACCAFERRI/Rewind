class_name Foreman
extends Node3D
## THE FOREMAN, World 4's boss: the smith inside the Great Clock, the one that
## MADE THE GOLD (LORE.md). A hulking iron figure with a furnace for a chest,
## holding a giant gold hammer over its anvil. Crates ride in on a belt; it
## hammers them flat, and a crate hammered flat turns to gold.
##
## Put this node at the centre of the foundry floor, at floor height. Like the
## other bosses it builds everything in code: the floor and its rails, the
## anvil, the belt, the crate chute, the Foreman and its hammer.
##
## How the fight works
##   - A crate drops out of the chute onto the belt, which runs AWAY from the
##     anvil: push the crate up the belt, against it, onto the anvil.
##   - The hammer has a rhythm (see _run_hammer): it rests up high, winds up
##     (the anvil glows red and the hammer climbs), SLAMS, stays down a moment,
##     then lifts again. Anything under it when it slams is crushed: Tick dies,
##     a crate is squashed flat.
##   - A squashed crate turns to gold when the hammer lifts, and is gone (a new
##     one comes down the chute). Unless you REWIND while the hammer is still
##     down: the crate grows back to its full size, but the hammer is gold, it
##     can't go back in time with it, and it's still pressing down. The crate
##     springs up inside the shut press and cracks the hammer: one hit (see
##     _check_sprung).
##   - Each hit makes the hammer quicker and the belt faster, and brings in a
##     GOLD SWEEPER (two in the last phase). Gold doesn't rewind: after a
##     rewind the sweepers are not where they were, so look before you let go.
##   - After 3 hits the hammer and the sweepers shatter, and the Foreman falls
##     flat on its face over its own anvil (_play_fall); then the exit rises.
##
## How it treats time
##   Like every boss it's gold: rewinding doesn't move the hammer or undo a
##   hit, so this node has no Rewindable. The crates are ordinary rewindable
##   boxes, and how flat they are (PushableBox.squash) is in their rewind
##   snapshots: that's the whole trick. Only death pauses the Foreman.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Foreman"
@export var goal: NodePath                    ## hidden exit, shown once beaten
@export var defeat_caption := "hammer broken" ## shown on the boss bar when beaten

const MAX_HITS := 3
## Per phase (one per hit taken): calm seconds between slams, how long the
## wind-up warns you, the belt's speed (m/s, away from the anvil) and how
## many gold sweepers turn on the floor.
## Tick pushes a box at 3.2 m/s (Player.push_speed) and the belt's speed is
## taken off that, so keep it well below: at 2 m/s the push takes 20 s, at 2.5
## the crate doesn't get anywhere.
const PHASES := [
	{"gap": 2.6, "windup": 1.0, "belt": 0.8, "sweepers": 0},
	{"gap": 2.1, "windup": 0.85, "belt": 1.0, "sweepers": 1},
	{"gap": 1.7, "windup": 0.75, "belt": 1.3, "sweepers": 2},
]
const START_DELAY := 3.0      ## calm when the level starts
const SLAM_TIME := 0.12       ## the fall
const HOLD_TIME := 1.6        ## the hammer stays down: your time to rewind
const LIFT_TIME := 0.7        ## ...then it lifts
const REST_Y := 4.2           ## hammer bottom above the anvil, resting
const WINDUP_Y := 5.8         ## ...at the top of the wind-up
const CRUSHED := 0.25         ## a crushed crate is this fraction of its height
const SPRUNG := 0.6           ## rewound back above this: it springs up, a hit
const STUCK_TIME := 2.0       ## a crate you can't get behind is replaced after this long
const GILD_HINTS := 2         ## say "too late" this many times, no more

# The foundry floor (relative to this node).
const HALF_W := 12.0          ## floor from x = -12 to 12...
const Z_BACK := -12.0         ## ...and from z = -12...
const Z_FRONT := 10.0         ## ...to 10
const BELT_HALF := 1.5        ## the belt: x from -1.5 to 1.5...
const BELT_Z0 := -3.2         ## ...from the anvil's front edge...
const BELT_Z1 := 7.0          ## ...to here
const ANVIL := Vector3(0, 0, -4.7)   ## the middle of the anvil
const ANVIL_HALF := 1.5       ## the anvil (and the hammer's head) is 3 x 3 m
const BODY_Z := -9.8          ## the Foreman stands here, behind its anvil
const CHUTE := Vector3(0, 5.5, 5.0)  ## crates drop from here onto the belt

const MAT_GOLD := preload("res://materials/gold.tres")
const BOX_SCENE := preload("res://scenes/objects/pushable_box.tscn")
const CONVEYOR_SCENE := preload("res://scenes/objects/conveyor.tscn")
const SWEEPER_SCENE := preload("res://scenes/objects/gold_spinner.tscn")
const FIRE := Color(1.0, 0.5, 0.18)

# The fall at the end (see _play_fall).
const FALL_PIVOT_Z := BODY_Z + 0.9   ## its toes: the line it tips over
const FALL_REST_Y := 0.8      ## raised this much at the end, so its chest lies ON the floor
const LEAN_TIME := 0.7        ## it sways back...
const FALL_TIME := 1.1        ## ...then topples forwards
const LIE_TIME := 1.3         ## and the camera stays on it, lying there
## Where it lands, plus some room: x from -6 to 6, and z up to 4.5.
const LANDING_X := 6.0
const LANDING_Z := 4.5

enum Hammer { REST, WINDUP, SLAM, HOLD, LIFT }

var hits := 0
var is_defeated := false      ## the fight is over (no more danger)
var is_finished := false      ## ...and the defeat is done, exit open
## While true (its introduction cutscene, ForemanIntro), the hammer rests and no
## crate comes down. The fight starts when it's set back to false.
var calm := false

var _state := Hammer.REST
var _timer := START_DELAY
var _height := REST_Y         ## the hammer head's bottom, above the floor
var _slam_from := REST_Y
var _crate: PushableBox       ## the crate in play (null: the next one is coming)
var _crushed: PushableBox     ## the crate under the hammer, while it's down
var _respawn := 0.5           ## seconds until the next crate drops
var _crate_look: Material     ## the first crate's material, once the level's scenery has restyled it
var _stuck := 0.0             ## how long the crate has been out of reach (see _replace_stuck)
var _gild_hints := 0
var _rewind_hinted := false
var _quake := 0.0
var _home := Vector3.ZERO

# Built in _ready:
var _belt: Conveyor
var _sweepers: Array[Node3D] = []
var _hammer: Node3D           ## the hammer: head, handle and crossbar, moves up and down
var _head_mat: StandardMaterial3D
var _cracks: Array[MeshInstance3D] = []  ## glowing cracks on the head, one set per hit
var _arms: Array[MeshInstance3D] = []    ## upper arms, shoulder to hand
var _shoulders: Array[Vector3] = []
var _body: Node3D             ## everything of the Foreman but the hammer
var _grate_mat: StandardMaterial3D       ## the furnace in its chest
var _eye_mat: StandardMaterial3D
var _furnace_light: OmniLight3D
var _anvil_mat: StandardMaterial3D       ## the anvil's rim: glows red in the wind-up


func _ready() -> void:
	add_to_group("boss")
	_home = position
	_build_floor()
	_build_anvil()
	_build_belt()
	_build_foreman()
	_build_hammer()
	# The first crate is already waiting at the end of the belt. It's there
	# when the level loads, so the level's Scenery restyles it in the world's
	# look (it only restyles what exists at the start); the crates that come
	# down the chute later copy that look (see _drop_crates).
	_crate = _new_crate(Vector3(0, 0.0, BELT_Z1 - 0.8))
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)
	_pose()
	health_changed.emit(MAX_HITS - hits, MAX_HITS)


func hits_left() -> int:
	return MAX_HITS - hits


## The crate in play (null between crates). For the tests.
func crate() -> PushableBox:
	return _crate if is_instance_valid(_crate) else null


## Is this point (world space) on the anvil, under the hammer's head?
func on_anvil(p: Vector3, margin := 0.0) -> bool:
	var rel := p - to_global(ANVIL)
	return absf(rel.x) < ANVIL_HALF + margin and absf(rel.z) < ANVIL_HALF + margin


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	_update_quake()
	if TimeManager.is_frozen and not TimeManager.is_rewinding:
		return            # Tick is dead: everything waits for you to rewind or give up
	if is_defeated:
		return
	if calm:
		_pose()
		return
	# The hammer is gold: its rhythm goes on while you rewind.
	_run_hammer(delta)
	_pose()
	if TimeManager.is_rewinding:
		_check_sprung()
		return
	_replace_stuck(delta)
	_drop_crates(delta)


## The hammer's rhythm: REST -> WINDUP -> SLAM -> HOLD -> LIFT -> REST ...
func _run_hammer(delta: float) -> void:
	var ph: Dictionary = PHASES[mini(hits, PHASES.size() - 1)]
	_timer -= delta
	match _state:
		Hammer.REST:
			_height = move_toward(_height, REST_Y, delta * 3.0)
			_glow_anvil(0.0)
			if _timer <= 0.0:
				_state = Hammer.WINDUP
				_timer = ph.windup
				Sfx.play("charge", -6.0, 0.0)
		Hammer.WINDUP:
			# It heaves the hammer up, and the anvil glows red: get off it.
			var f := 1.0 - clampf(_timer / ph.windup, 0.0, 1.0)
			_height = lerpf(REST_Y, WINDUP_Y, sin(f * PI / 2.0))
			_glow_anvil(f)
			if _timer <= 0.0:
				_state = Hammer.SLAM
				_timer = SLAM_TIME
				_slam_from = _height
		Hammer.SLAM:
			var f := 1.0 - clampf(_timer / SLAM_TIME, 0.0, 1.0)
			var bottom := _lowest()
			_height = lerpf(_slam_from, bottom, f * f)
			_squash_under()
			if _timer <= 0.0:
				_height = bottom
				_impact()
		Hammer.HOLD:
			_glow_anvil(0.0)
			if _timer <= 0.0:
				_gild()
				_state = Hammer.LIFT
				_timer = LIFT_TIME
		Hammer.LIFT:
			_height = move_toward(_height, REST_Y, delta * (REST_Y / LIFT_TIME))
			if _timer <= 0.0:
				_state = Hammer.REST
				_timer = ph.gap


## How low the hammer goes: down to the anvil, or onto a crushed crate.
func _lowest() -> float:
	var c := crate()
	if c and _crate_on_anvil(c) and not TimeManager.is_rewinding:
		return c.size * CRUSHED
	return 0.0


## While the hammer falls onto a crate, the crate gets flatter with it. Its
## `squash` is recorded every frame like everything else about it, so a
## rewind plays the crushing backwards.
func _squash_under() -> void:
	var c := crate()
	if c == null or TimeManager.is_rewinding or not _crate_on_anvil(c):
		return
	c.squash = clampf(_height / c.size, CRUSHED, 1.0)


func _crate_on_anvil(c: PushableBox) -> bool:
	return on_anvil(c.global_position) and c.global_position.y < global_position.y + 0.5 and not c.is_flying()


## The hammer hits the anvil.
func _impact() -> void:
	_state = Hammer.HOLD
	_timer = HOLD_TIME
	var player := get_tree().get_first_node_in_group("player") as Player
	quake(0.1, 0.5)
	Sfx.play("door", 4.0)
	Sfx.play("crumble", -2.0)
	_burst(to_global(ANVIL) + Vector3(0, 0.3, 0), 24, FIRE)
	if player and not player.dead:
		var d := player.global_position.distance_to(to_global(ANVIL))
		player.shake_camera(clampf(0.5 - d * 0.03, 0.08, 0.4), 0.5)
		if not TimeManager.is_rewinding and on_anvil(player.global_position, 0.3) \
				and player.global_position.y < global_position.y + 2.5:
			player.die()
	var c := crate()
	if c and not TimeManager.is_rewinding and _crate_on_anvil(c):
		_crushed = c
		c.squash = CRUSHED
		if not _rewind_hinted:
			_rewind_hinted = true
			GameState.show_hint("Crushed! Rewind while the hammer is down")


## Time running backwards while the hammer is down on a crushed crate: the
## crate grows back (its own rewind), against the gold hammer that stays
## down. Once it's back above SPRUNG, it has burst the press open: a hit.
func _check_sprung() -> void:
	if _state != Hammer.HOLD or not is_instance_valid(_crushed):
		return
	if _crushed.squash > SPRUNG:
		_hit()


## The hammer lifts off a crate it crushed: the crate is gold now, and lost.
## A flattened gold copy slides off the anvil into the slot beside it, and the
## real crate is removed at once, so no rewind can bring it back.
func _gild() -> void:
	if not is_instance_valid(_crushed):
		_crushed = null
		return
	var c := _crushed
	_crushed = null
	_remember_look(c)
	var ingot := MeshInstance3D.new()
	ingot.mesh = (c.get_node("Mesh") as MeshInstance3D).mesh
	ingot.material_override = MAT_GOLD
	add_child(ingot)
	ingot.global_transform = (c.get_node("Mesh") as MeshInstance3D).global_transform
	c.queue_free()
	_crate = null
	_respawn = 1.2
	_burst(ingot.global_position + Vector3(0, 0.3, 0), 20, Color(1.0, 0.85, 0.4))
	Sfx.play("socket", -4.0)
	var tw := create_tween()
	tw.tween_property(ingot, "position:x", ANVIL.x + ANVIL_HALF + 1.2, 0.5).set_delay(0.3)
	tw.tween_property(ingot, "position:y", -1.0, 0.4)
	tw.tween_callback(ingot.queue_free)
	if _gild_hints < GILD_HINTS:
		_gild_hints += 1
		GameState.show_hint("Too late: it's gold now. Rewind while the hammer is down")


## You can only push a crate, never pull it: once it's against a rail or behind
## the anvil you can't get it back. Such a crate breaks up after a moment and
## a new one comes down the chute, so a bad push never ends the fight.
func _replace_stuck(delta: float) -> void:
	var c := crate()
	if c == null or _state == Hammer.HOLD:
		_stuck = 0.0
		return
	var at := to_local(c.global_position)
	var room := c.size / 2.0 + 0.9      # what Tick needs to get behind it
	var lost := absf(at.x) > HALF_W - room or at.z > Z_FRONT - room or at.z < ANVIL.z - ANVIL_HALF
	_stuck = _stuck + delta if lost else 0.0
	if _stuck < STUCK_TIME:
		return
	_stuck = 0.0
	_remember_look(c)
	_burst(c.global_position + Vector3(0, 0.6, 0), 24, Color(0.55, 0.75, 1.0))
	Sfx.play_at("crumble", c.global_position, -4.0)
	c.queue_free()
	_crate = null
	_respawn = 0.8


## A new crate falls out of the chute when there's none in play.
func _drop_crates(delta: float) -> void:
	if crate() != null:
		return
	_respawn -= delta
	if _respawn > 0.0:
		return
	_crate = _new_crate(CHUTE)
	Sfx.play_at("land", _crate.global_position, -4.0)


func _new_crate(at: Vector3) -> PushableBox:
	var c: PushableBox = BOX_SCENE.instantiate()
	c.position = at             # set before it enters the tree: that's where it respawns from
	add_child(c)
	var mesh := c.get_node("Mesh") as MeshInstance3D
	if _crate_look:
		mesh.material_override = _crate_look
	return c


## Keep a crate's (restyled) material for the next ones, before it's freed.
func _remember_look(c: PushableBox) -> void:
	if _crate_look == null and is_instance_valid(c):
		_crate_look = (c.get_node("Mesh") as MeshInstance3D).material_override


# ---------------------------------------------------------------- hits

func _hit() -> void:
	hits += 1
	var c := _crushed
	_crushed = null
	_remember_look(c)
	_crate = null
	_respawn = 2.0
	var at := c.global_position + Vector3(0, 0.6, 0)
	c.queue_free()
	# The crate bursts out, the hammer jumps up, cracked.
	_burst(at, 40, Color(0.55, 0.75, 1.0))
	_burst(at + Vector3(0, 1.0, 0), 40, FIRE)
	_crack_head()
	_state = Hammer.LIFT
	_timer = LIFT_TIME + 1.2      # it staggers a moment before the next blow
	_height = REST_Y * 0.6
	quake(0.18, 0.9)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player.shake_camera(0.35, 0.7)
	Sfx.play("door", 2.0)
	Sfx.play("crumble")
	health_changed.emit(MAX_HITS - hits, MAX_HITS)
	if hits >= MAX_HITS:
		_defeat()
		return
	_apply_phase()
	if hits == 1:
		GameState.show_hint(tr("The hammer cracks! A gold sweeper starts up. %d to go") % (MAX_HITS - hits))
	else:
		GameState.show_hint(tr("Two gold sweepers now. They don't rewind! %d to go") % (MAX_HITS - hits))


## Belt speed and sweepers for the current phase.
func _apply_phase() -> void:
	var ph: Dictionary = PHASES[mini(hits, PHASES.size() - 1)]
	_belt.speed = ph.belt
	# Each sweeper turns round a hub beside the belt; its bar reaches just
	# past the belt's middle, so it crosses the path you push along.
	var hubs := [[Vector3(-6.2, 0, 1.0), 62.0, 0.0], [Vector3(6.2, 0, -0.5), -74.0, 180.0]]
	while _sweepers.size() < ph.sweepers:
		var h: Array = hubs[_sweepers.size()]
		var s: Node3D = SWEEPER_SCENE.instantiate()
		s.set("length", 6.6)
		s.set("turn_speed", h[1])
		s.set("start_angle", h[2])
		s.position = h[0]
		add_child(s)
		_sweepers.append(s)
		_burst(s.global_position + Vector3(0, 0.6, 0), 30, Color(1.0, 0.85, 0.4))


# ---------------------------------------------------------------- the look

## Put the hammer at _height, and the arms holding it.
func _pose() -> void:
	if not is_instance_valid(_hammer):
		return
	_hammer.position = Vector3(ANVIL.x, _height, ANVIL.z)
	# The arms reach from the shoulders to the ends of the crossbar on top.
	for k in _arms.size():
		var hand := _hammer.position + Vector3((-1.0 if k == 0 else 1.0) * 2.3, 5.6, 0)
		var s := _shoulders[k]
		var arm := _arms[k]
		arm.position = (s + hand) / 2.0
		arm.look_at_from_position(arm.position, hand, Vector3.UP)
		arm.scale = Vector3(1, 1, s.distance_to(hand))


func _glow_anvil(f: float) -> void:
	_anvil_mat.emission_energy_multiplier = 0.3 + 4.0 * f
	_anvil_mat.albedo_color = Color(0.35, 0.3, 0.3).lerp(Color(1.0, 0.25, 0.15), f)


## A set of glowing cracks on the hammer's head (one more set per hit).
func _crack_head() -> void:
	var m := MapProps.mat(FIRE, 4.0)
	var head := _hammer.get_node("Head") as Node3D
	var rng := RandomNumberGenerator.new()
	rng.seed = hits * 7
	for i in 5:
		var crack := MapProps.box(Vector3(0.08, rng.randf_range(0.5, 1.3), 0.04), m)
		var side := rng.randi_range(0, 3)
		var along := rng.randf_range(-1.2, 1.2)
		match side:
			0: crack.position = Vector3(along, 0, 1.52)
			1: crack.position = Vector3(along, 0, -1.52)
			2:
				crack.position = Vector3(1.52, 0, along)
				crack.rotation.y = PI / 2.0
			_:
				crack.position = Vector3(-1.52, 0, along)
				crack.rotation.y = PI / 2.0
		crack.rotation.z = rng.randf_range(-0.6, 0.6)
		head.add_child(crack)
		_cracks.append(crack)
	_head_mat.albedo_color = _head_mat.albedo_color.darkened(0.15)


func quake(strength: float, time: float) -> void:
	_quake = strength
	create_tween().tween_property(self, "_quake", 0.0, time)


func _update_quake() -> void:
	if _quake <= 0.001:
		position = _home
		return
	position = _home + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * _quake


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
	p.gravity = Vector3(0, -9, 0)
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.16
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	m.material = MapProps.mat(color, 4.0)
	p.mesh = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- defeat

## The gold shatters, the Foreman falls over, and the exit rises.
func _defeat() -> void:
	is_defeated = true
	defeated.emit()
	Sfx.play("boss_down")
	var player := get_tree().get_first_node_in_group("player") as Player
	# The fight is won: the sweepers can't hurt any more. Their sensors look for
	# nothing from now on (turning `monitoring` off would make the spinner's own
	# script, which still asks them what they touch, print errors).
	for s in _sweepers:
		(s.get_node("Arm/Hazard") as Area3D).collision_mask = 0
	# 1. The hammer, cracked all over, shakes.
	for i in 3:
		_crack_head()
		quake(0.08 + 0.05 * i, 0.5)
		if player:
			player.shake_camera(0.15 + 0.08 * i, 0.5)
		Sfx.play("shake")
		await get_tree().create_timer(0.4, false).timeout
	# 2. Everything gold shatters: the hammer, head and handle, and the sweepers.
	var gold := Color(1.0, 0.82, 0.35)
	var head := _hammer.get_node("Head") as Node3D
	for k in 4:
		_burst(head.global_position + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)),
				40, gold)
	for k in 3:
		_burst(_hammer.global_position + Vector3(0, 2.0 + k * 1.5, 0), 16, gold)
	_hammer.queue_free()
	for s in _sweepers:
		for k in 4:
			_burst((s.get_node("Arm") as Node3D).to_global(Vector3(k * 2.0, 0.55, 0)), 12, gold)
		s.queue_free()
	_sweepers.clear()
	if crate():                       # (it could be lying where the Foreman lands)
		_burst(crate().global_position + Vector3(0, 0.6, 0), 24, Color(0.55, 0.75, 1.0))
		crate().queue_free()
	_crate = null
	_belt.speed = 0.0
	Sfx.play("crumble", 4.0)
	quake(0.25, 0.8)
	# 3. The last hit lands while you rewind: let that rewind end first.
	while TimeManager.is_rewinding or TimeManager.is_frozen:
		await get_tree().physics_frame
	# 4. It falls.
	await _play_fall(player)

	# 5. The exit rises in a flash of light.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var light := OmniLight3D.new()
		light.light_color = FIRE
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
		_burst(g.global_position + Vector3(0, 3.5, 0), 40, FIRE)
		await rise.finished
		g.set_deferred("monitoring", true)
	GameState.show_hint("The Foreman's hammer is broken. The exit is open")
	is_finished = true


## The fall, as a short shot from the side with Tick locked, like the Warden's
## swallow: nothing left to lean on, the Foreman sways back, throws up its arms
## and topples forwards over its anvil. The whole foundry jumps when it lands.
##
## It lands where you may well be standing, so Tick is put in front of the
## landing spot at the camera cut, where you don't see it happen. Rewinding is
## off during the shot and starts afresh after it: rewinding to a moment when
## you stood there would put you INSIDE the Foreman.
func _play_fall(player: Player) -> void:
	TimeManager.end_level()
	var player_cam: Camera3D = null
	if player:
		player_cam = player.camera
		player.locked = true
		player.auto_walk = Vector3.ZERO
		player.velocity = Vector3.ZERO
		var at := to_local(player.global_position)
		if absf(at.x) < LANDING_X and at.z < LANDING_Z + 1.0:
			at = Vector3(clampf(at.x, -2.0, 2.0), 0.05, LANDING_Z + 2.0)
		player.teleport(Transform3D(Basis(), to_global(at)))      # facing the Foreman
	# The camera is NOT a child of the Foreman: quake() shakes this node, and a
	# camera shaking along with it would see nothing move.
	var cam := Camera3D.new()
	cam.fov = 66.0
	get_parent().add_child(cam)
	cam.global_position = to_global(Vector3(11.0, 3.4, 10.5))
	cam.look_at(to_global(Vector3(-2.0, 3.6, -3.5)))
	cam.current = true

	# Hang the body and the arms on a pivot at its toes, and tip that over.
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 0, FALL_PIVOT_Z)
	add_child(pivot)
	_body.reparent(pivot)
	var shoulders: Array[Node3D] = []
	for k in _arms.size():
		# Each arm gets a pivot of its own at the shoulder, so it can swing.
		var sh := Node3D.new()
		pivot.add_child(sh)
		sh.position = _shoulders[k] - pivot.position
		var arm := _arms[k]
		arm.reparent(sh, false)
		arm.transform = Transform3D(Basis.from_scale(Vector3(1, 1, 4.5)), Vector3(0, 0, 2.25))
		sh.rotation = Vector3(0.5, 0, 0)          # (an arm points along +Z; + tips it down)
		shoulders.append(sh)

	# It sways back, arms flung up, the furnace flickering.
	Sfx.play("charge", -2.0, 0.0)
	var lean := create_tween().set_parallel(true)
	lean.tween_property(pivot, "rotation:x", -0.1, LEAN_TIME).set_trans(Tween.TRANS_SINE)
	for k in shoulders.size():
		lean.tween_property(shoulders[k], "rotation:x", -1.35, LEAN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	lean.tween_property(_furnace_light, "light_energy", 1.0, LEAN_TIME).set_trans(Tween.TRANS_BOUNCE)
	await lean.finished
	# Then over it goes, faster and faster.
	var fall := create_tween().set_parallel(true)
	fall.tween_property(pivot, "rotation:x", PI / 2.0, FALL_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(pivot, "position:y", FALL_REST_Y, FALL_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await fall.finished

	# CRASH. The floor, the camera and Tick all jump.
	quake(0.45, 1.4)
	_shake_shot(cam, 0.9, 1.5)
	for snd in ["door", "crumble", "land"]:
		Sfx.play(snd, 6.0)
	_dust(Vector3(0, 0.2, -3.5), Vector3(5.0, 0.1, 5.5))
	for at in [Vector3(-3.5, 0.3, -2.5), Vector3(3.5, 0.3, -2.5), Vector3(0, 0.3, 2.2)]:
		_burst(to_global(at), 40, FIRE)
	if player and is_instance_valid(player):
		player.velocity = Vector3(0, 5.0, 0)
	# One small bounce, and the fire goes out of it.
	var settle := create_tween()
	settle.tween_property(pivot, "rotation:x", PI / 2.0 - 0.07, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	settle.tween_property(pivot, "rotation:x", PI / 2.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	settle.tween_callback(Sfx.play.bind("land", 2.0))
	var out := create_tween().set_parallel(true)
	out.tween_property(_grate_mat, "emission_energy_multiplier", 0.0, 1.2)
	out.tween_property(_grate_mat, "albedo_color", Color(0.15, 0.12, 0.11), 1.2)   # cold iron
	out.tween_property(_eye_mat, "emission_energy_multiplier", 0.0, 1.2)
	out.tween_property(_eye_mat, "albedo_color", Color(0.1, 0.09, 0.09), 1.2)
	out.tween_property(_furnace_light, "light_energy", 0.0, 1.2)
	await get_tree().create_timer(LIE_TIME, false).timeout

	# Back to Tick, still trembling a little.
	if player_cam and is_instance_valid(player_cam):
		player_cam.current = true
		player.locked = false
		player.shake_camera(0.2, 0.6)
	cam.queue_free()
	TimeManager.begin_level()         # a fresh, full rewind, from here on


## Shake the shot's own camera (Player.shake_camera only moves Tick's). Same
## idea: slide the picture about, and square the fading so it dies out softly.
func _shake_shot(cam: Camera3D, strength: float, time: float) -> void:
	var shake := func(left: float) -> void:
		cam.h_offset = randf_range(-1, 1) * strength * left * left
		cam.v_offset = randf_range(-1, 1) * strength * left * left
	cam.create_tween().tween_method(shake, 1.0, 0.0, time)


## Clouds of dust from a whole area of the floor (`half`: half its size).
func _dust(at: Vector3, half: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 90
	p.lifetime = 1.8
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = half
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -1.0, 0)
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.9
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	var dm := MapProps.mat(Color(0.72, 0.6, 0.5, 0.45))
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = dm
	p.mesh = m
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- building

## The foundry floor: iron plates in four pieces round the belt, a rail all
## round (you can't fall off), and molten metal glowing far below.
func _build_floor() -> void:
	var iron := MapProps.mat(Color(0.36, 0.33, 0.31), 0.0, 0.55, 0.55)
	var dark := MapProps.mat(Color(0.18, 0.16, 0.15), 0.0, 0.5, 0.6)
	var body := StaticBody3D.new()
	add_child(body)
	var w := HALF_W * 2.0
	# [x0, x1, z0, z1]: left and right of the belt, behind the anvil, in front of the belt.
	for r in [[-HALF_W, -BELT_HALF, Z_BACK, Z_FRONT], [BELT_HALF, HALF_W, Z_BACK, Z_FRONT],
			[-BELT_HALF, BELT_HALF, Z_BACK, ANVIL.z - ANVIL_HALF], [-BELT_HALF, BELT_HALF, BELT_Z1, Z_FRONT]]:
		var size := Vector3(r[1] - r[0], 1.0, r[3] - r[2])
		var pos := Vector3((r[0] + r[1]) / 2.0, -0.5, (r[2] + r[3]) / 2.0)
		_solid(body, size, pos, iron)
	# Rivet lines, every 3 m, so you can read distances.
	for k in range(-3, 4):
		body.add_child(MapProps.box(Vector3(w, 0.02, 0.08), dark, Vector3(0, 0.005, k * 3.0)))
	# The rail: a low iron wall round the edge (crates stop on it too).
	var h := 1.0
	_solid(body, Vector3(w + 1.0, h, 0.5), Vector3(0, h / 2.0, Z_FRONT + 0.25), dark)
	_solid(body, Vector3(0.5, h, Z_FRONT - Z_BACK), Vector3(-HALF_W - 0.25, h / 2.0, (Z_FRONT + Z_BACK) / 2.0), dark)
	_solid(body, Vector3(0.5, h, Z_FRONT - Z_BACK), Vector3(HALF_W + 0.25, h / 2.0, (Z_FRONT + Z_BACK) / 2.0), dark)
	_solid(body, Vector3(w + 1.0, 14.0, 0.8), Vector3(0, 7.0 - 1.0, Z_BACK - 0.4), dark)   # the back wall
	# An invisible wall over the rail, so a jump can't take you over it.
	var barrier := StaticBody3D.new()
	barrier.collision_layer = 16          # layer 5, "player_barrier"
	barrier.collision_mask = 0
	for b in [[Vector3(w, 8, 0.4), Vector3(0, 4, Z_FRONT + 0.2)],
			[Vector3(0.4, 8, Z_FRONT - Z_BACK), Vector3(-HALF_W - 0.2, 4, (Z_FRONT + Z_BACK) / 2.0)],
			[Vector3(0.4, 8, Z_FRONT - Z_BACK), Vector3(HALF_W + 0.2, 4, (Z_FRONT + Z_BACK) / 2.0)]]:
		var s := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = b[0]
		s.shape = box
		s.position = b[1]
		barrier.add_child(s)
	add_child(barrier)
	# Molten metal far below, and its glow.
	var molten := MapProps.mat(Color(0.75, 0.28, 0.08), 0.8)   # dim: it's far below, not a lamp
	add_child(MapProps.box(Vector3(80, 0.5, 80), molten, Vector3(0, -9.0, 0)))
	var glow := OmniLight3D.new()
	glow.light_color = FIRE
	glow.light_energy = 1.5
	glow.omni_range = 30.0
	glow.position = Vector3(0, -5, 0)
	add_child(glow)
	# Gears turning on the back wall, as in all of World 4.
	var brass := MapProps.mat(Color(0.85, 0.68, 0.36), 0.0, 0.7, 0.35)
	var copper := MapProps.mat(Color(0.78, 0.45, 0.3), 0.0, 0.75, 0.35)
	for gd in [[-8.5, 6.5, 3.0, 16, 0.25, copper], [-4.2, 9.5, 1.8, 10, -0.42, brass],
			[8.0, 7.0, 2.6, 14, -0.28, brass], [4.2, 10.2, 1.4, 8, 0.52, copper]]:
		var gear := MapProps.gear(gd[2], gd[3], 0.4, gd[5], gd[4])
		gear.position = Vector3(gd[0], gd[1], Z_BACK + 0.2)   # (map gears already stand upright, facing +Z)
		add_child(gear)


func _solid(body: StaticBody3D, size: Vector3, pos: Vector3, m: Material) -> void:
	body.add_child(MapProps.box(size, m, pos))
	var s := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	s.shape = box
	s.position = pos
	body.add_child(s)


## The anvil: a steel block set into the floor (its top level with it), with
## a rim that glows red while the hammer winds up.
func _build_anvil() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	_solid(body, Vector3(ANVIL_HALF * 2.0, 1.0, ANVIL_HALF * 2.0), ANVIL + Vector3(0, -0.5, 0),
			MapProps.mat(Color(0.5, 0.52, 0.56), 0.0, 0.8, 0.3))
	_anvil_mat = MapProps.mat(Color(0.35, 0.3, 0.3), 0.3)
	var s := ANVIL_HALF * 2.0
	for r in [[Vector3(s, 0.04, 0.16), Vector3(0, 0.01, ANVIL_HALF - 0.08)],
			[Vector3(s, 0.04, 0.16), Vector3(0, 0.01, -ANVIL_HALF + 0.08)],
			[Vector3(0.16, 0.04, s), Vector3(ANVIL_HALF - 0.08, 0.01, 0)],
			[Vector3(0.16, 0.04, s), Vector3(-ANVIL_HALF + 0.08, 0.01, 0)]]:
		add_child(MapProps.box(r[0], _anvil_mat, ANVIL + r[1]))
	# The slot beside it, where gilded crates slide away.
	add_child(MapProps.box(Vector3(1.4, 0.04, 2.4), MapProps.mat(Color(0.05, 0.04, 0.04)),
			ANVIL + Vector3(ANVIL_HALF + 1.2, 0.01, 0)))


## The belt (it runs away from the anvil) and the chute over its far end.
func _build_belt() -> void:
	_belt = CONVEYOR_SCENE.instantiate()
	_belt.size = Vector3(BELT_HALF * 2.0, 0.5, BELT_Z1 - BELT_Z0)
	_belt.speed = PHASES[0].belt
	# A belt runs along its own -Z, where its arrows point: turned round, that's
	# +Z, away from the anvil. (A negative speed would run it against its arrows.)
	_belt.rotation.y = PI
	_belt.position = Vector3(0, -0.25, (BELT_Z0 + BELT_Z1) / 2.0)
	add_child(_belt)
	var iron := MapProps.mat(Color(0.22, 0.2, 0.2), 0.0, 0.6, 0.5)
	var pipe := MapProps.cyl(1.0, 9.0, iron, CHUTE + Vector3(0, 5.5, 0), 1.0, 24)
	add_child(pipe)
	add_child(MapProps.ring(1.0, 0.16, MapProps.mat(FIRE, 1.5), CHUTE + Vector3(0, 1.0, 0)))
	# A beam from the back wall holding the chute up.
	add_child(MapProps.box(Vector3(0.6, 0.6, CHUTE.z - Z_BACK), iron,
			Vector3(0, CHUTE.y + 8.0, (CHUTE.z + Z_BACK) / 2.0)))


## The Foreman: legs, a furnace for a chest with a glowing grate, a head with
## a gold mask, and two arms (posed every frame by _pose, holding the hammer).
func _build_foreman() -> void:
	_body = Node3D.new()
	add_child(_body)
	var iron := MapProps.mat(Color(0.25, 0.23, 0.22), 0.0, 0.6, 0.45)
	var dark := MapProps.mat(Color(0.12, 0.11, 0.11), 0.0, 0.5, 0.6)
	var c := Vector3(0, 0, BODY_Z)
	var solid := StaticBody3D.new()
	_body.add_child(solid)
	# Legs and hips.
	for x in [-1.8, 1.8]:
		_solid(solid, Vector3(1.6, 3.2, 1.8), c + Vector3(x, 1.6, 0), iron)
	_solid(solid, Vector3(5.2, 1.2, 2.4), c + Vector3(0, 3.6, 0), dark)
	# The chest: a furnace.
	_solid(solid, Vector3(6.4, 4.4, 3.4), c + Vector3(0, 6.4, 0), iron)
	_grate_mat = MapProps.mat(FIRE, 3.0)
	_body.add_child(MapProps.box(Vector3(3.0, 2.0, 0.1), _grate_mat, c + Vector3(0, 6.2, 1.72)))
	for k in 5:
		_body.add_child(MapProps.box(Vector3(0.14, 2.2, 0.16), dark, c + Vector3(-1.2 + k * 0.6, 6.2, 1.78)))
	_furnace_light = OmniLight3D.new()
	_furnace_light.light_color = FIRE
	_furnace_light.light_energy = 4.0
	_furnace_light.omni_range = 16.0
	_furnace_light.position = c + Vector3(0, 6.2, 3.0)
	_body.add_child(_furnace_light)
	# Shoulders, and a chimney on its back puffing smoke.
	for x in [-3.6, 3.6]:
		_body.add_child(MapProps.ball(1.1, dark, c + Vector3(x, 8.2, 0.2)))
		_shoulders.append(c + Vector3(x, 8.2, 0.6))
	_body.add_child(MapProps.cyl(0.6, 4.0, dark, c + Vector3(1.8, 10.5, -1.2), 0.5))
	# The head: a gold mask with two glowing slits.
	_solid(solid, Vector3(2.4, 2.0, 2.2), c + Vector3(0, 9.6, 0.2), iron)
	_body.add_child(MapProps.box(Vector3(2.2, 1.6, 0.2), MAT_GOLD, c + Vector3(0, 9.6, 1.35)))
	_eye_mat = MapProps.mat(FIRE, 5.0)
	for x in [-0.5, 0.5]:
		_body.add_child(MapProps.box(Vector3(0.6, 0.14, 0.1), _eye_mat, c + Vector3(x, 9.8, 1.47)))
	# The arms: a unit-long box each, stretched by _pose().
	for k in 2:
		var arm := MapProps.box(Vector3(0.9, 0.9, 1.0), iron)
		add_child(arm)
		_arms.append(arm)


## The hammer: a gold head 3 x 3 m (solid: you can stand on it), a thick
## handle, and a crossbar at the top that the Foreman's hands hold.
func _build_hammer() -> void:
	_hammer = Node3D.new()
	add_child(_hammer)
	_head_mat = MAT_GOLD.duplicate()
	var head := StaticBody3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.7, 0)
	_hammer.add_child(head)
	head.add_child(MapProps.box(Vector3(3.0, 1.4, 3.0), _head_mat))
	var s := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 1.4, 3.0)
	s.shape = box
	head.add_child(s)
	var iron := MapProps.mat(Color(0.22, 0.2, 0.2), 0.0, 0.6, 0.45)
	_hammer.add_child(MapProps.cyl(0.35, 4.2, iron, Vector3(0, 1.4 + 2.1, 0)))
	_hammer.add_child(MapProps.box(Vector3(5.0, 0.5, 0.6), iron, Vector3(0, 5.6, 0)))
