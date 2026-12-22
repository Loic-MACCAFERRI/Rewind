class_name Regulator
extends Node3D
## THE REGULATOR, World 1's boss: a giant clock whose pendulum sweeps the arena.
##
## Put this node at the centre of the arena, at floor height. It builds its own
## visuals in code (pendulum, clock face, gears), like the map props do.
##
## How the fight works
##   - The pendulum's bob skims the floor in the middle of its swing. It smashes
##     the crumbling tiles under it and kills you on contact.
##   - Its swing plane slowly turns, so the lane of danger sweeps round the
##     arena. A red line on the floor shows where it will pass.
##   - The clock is driven by a real gear train (GearTrain): a big crown gear
##     behind the clock face drives three branches of gears that run down the
##     machine wall, along beds on the floor and around the arena's rim, one
##     branch to each of the 3 plates (`plates`).
##   - Push a box onto a plate: the gear bites it, but the machine is too
##     strong going forwards and SPITS THE BOX OUT, flinging it back into the
##     arena (see _check_plates). Now REWIND: the box flies back along its path
##     and lands on the plate again, while the gear (gold, time-immune) keeps
##     turning forwards. Hit against its turn, the gear jams. The jam runs back
##     along the branch (gears stop and turn red one by one) and the branch
##     drops out of the crown: one hit. After each hit the pendulum swings
##     faster and turns quicker.
##   - After 3 hits the defeat plays (see _defeat): the machine runs down and
##     ticks backwards, the clock hands spin back, the pendulum loses its swing
##     and is reeled up, the floor rebuilds in a ring from the centre outwards,
##     and the exit (`goal`) rises out of the floor.
##
## How it treats time (the rule for every boss)
##   Bosses are TIME-IMMUNE: rewinding does not move the pendulum back and does
##   not undo a hit. That is why this script has no Rewindable child and no
##   _rewind_capture(). Rewinding still rebuilds the tiles (they are normal,
##   rewindable objects) and brings you back, so it's your way out of a mistake.
##   And it's your weapon: what the boss does to the world (spitting a box
##   out) is NOT time-immune, so a rewind undoes it, while the boss itself
##   carries on. Every boss is beaten this way: undo what it does.
##   The only time the boss waits is while you're dead (before you choose to
##   rewind), like every other object, so it doesn't swing at you while you
##   can't move.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Regulator"
@export var plates: Array[NodePath] = []     ## the 3 pressure plates boxes must reach
@export var goal: NodePath                    ## hidden exit, shown once beaten
## true: the tower is an open frame (pillars and beams, no walls or ceiling), so
## the level's landscape (Scenery) shows all around. false: a closed hall.
@export var open_air := false
@export var pivot_height := 31.0              ## the pendulum hangs from this high up
@export var length := 30.0                    ## pivot to the centre of the bob
@export var bob_radius := 1.3

const MAX_HITS := 3
## Swing per phase (one phase per hits taken): amplitude in degrees, seconds per
## full swing (there and back), and how fast the swing plane turns (degrees/s).
const PHASES := [
	{"amp": 38.0, "period": 3.2, "turn": 12.0},
	{"amp": 42.0, "period": 2.8, "turn": 18.0},
	{"amp": 46.0, "period": 2.4, "turn": 24.0},
]
const START_DELAY := 2.0      ## seconds of calm when the level starts
const KILL_HEIGHT := 1.9      ## bob lower than this (bottom above floor) can hit you
const SMASH_HEIGHT := 0.6     ## bob bottom lower than this breaks the tile under it
const BITE_TIME := 0.5        ## a box sits on a plate this long before the gear spits it out
const SPIT_SPEED := 6.5       ## ...flung towards the middle of the arena (m/s)...
const SPIT_UP := 10.0         ## ...and up (m/s): about 0.7 s in the air, 4.5 m away
## After a spit, a rewind that brings the box back onto the plate within this
## long is a hit. It's the rewind's 3 s plus a little: any rewind that can still
## reach the moment of the spit counts.
const SPIT_MEMORY := 3.5
const MAT_GOLD := preload("res://materials/gold.tres")
const MAT_METAL := preload("res://materials/metal.tres")
const MAT_WALL := preload("res://materials/wall.tres")

# The machine around the arena (relative to this node, the arena centre).
const ARENA_HALF := 11.25     ## half the width of the tiled floor
const RIM := 2.4              ## width of the rim / gear beds around it
const WALL_Z := -24.2         ## front face of the machine wall behind the clock
const GEAR_Z := -23.95        ## plane of the gears on that wall
const CROWN := Vector2(0, 15) ## centre of the clock (x, y) on the wall
const CROWN_R := 8.0
const BED_TOP := 0.6

# The hall around it all. The pendulum's bob reaches at most
# length * sin(46 deg) + bob_radius = about 22.9 m from the centre, so the walls
# stand just beyond that (the bob must never swing through a wall).
const HALL_HALF := 24.0       ## side walls at x = +-24
const HALL_FRONT := 23.0      ## front wall (with the door you came in by)
const HALL_BACK := -25.4      ## back wall, behind the machine wall
const CEILING := 34.0         ## the pendulum hangs from a beam under it
const PIT_FLOOR := -40.0      ## far below: you fall out of the level long before
const DOOR_W := 6.0
const DOOR_H := 6.0

## While its cutscene plays (RegulatorIntro), the pendulum swings gently and
## a little higher, so it doesn't smash the floor, hurt anyone or turn its
## swing plane. wake() swings it up to its full fight swing, still harmless.
## Setting `calm` back to false starts the fight at once: the cutscene was
## the calm start, so there's no START_DELAY after it.
var calm := false:
	set(on):
		if calm and not on:
			_wait = 0.0
			create_tween().tween_property(self, "_reel", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
		elif on:
			_reel = CALM_REEL
			_amp = CALM_AMP
			_calm_amp = CALM_AMP
		calm = on

const CALM_AMP := 16.0        ## swing (degrees) while calm
const CALM_REEL := 0.1        ## pulled up by 0.75 * 10% of its length: the bob clears the floor
const WOKEN_REEL := 0.03      ## after wake(): just above the tiles
var _calm_amp := CALM_AMP     ## the swing calm mode eases to (wake() raises it)

var hits := 0
var is_defeated := false      ## the fight is over (no more danger)
var is_finished := false      ## ...and the defeat animation is done, exit open

var _swing := 0.0             ## where we are in the swing cycle (radians)
var _plane := 0.0             ## direction of the swing plane (radians around Y)
var _amp := 0.0               ## current amplitude (degrees), eases to the phase's value
var _wait := START_DELAY
var _reel := 0.0              ## 0..1: pulls the pendulum up after the defeat
var _tiles: Array[Node] = []
var _plates: Array[Area3D] = []
var _jammed: Array[bool] = []
var _bite: Array[float] = []           ## per plate: how long a box has sat on it
var _since_spit: Array[float] = []     ## per plate: seconds since it spat a box out
var _rim_points: Array[Vector3] = []   ## per plate: where its branch's last gear sits
var _train: GearTrain
var _hands: Array[MapMotion] = []      ## the clock's two hands

# Built in _ready:
var _pivot: Node3D            ## turns around Y (swing plane)
var _arm: Node3D              ## swings around Z (the actual pendulum angle)
var _bob: MeshInstance3D
var _rod: MeshInstance3D
var _lane: MeshInstance3D     ## the red warning line on the floor
var _lane_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("boss")
	_build_pendulum()
	_build_clock()
	_build_machine()
	_build_hall()
	_build_rails()
	# Hide the exit until the fight is won.
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)
	# The tiles this pendulum can reach (in practice: the arena floor).
	await get_tree().process_frame     # let every tile join its group first
	for t in get_tree().get_nodes_in_group("crumbling"):
		var d: Vector3 = ((t as Node3D).global_position - global_position) * Vector3(1, 0, 1)
		if d.length() < length:
			_tiles.append(t)
	health_changed.emit(MAX_HITS - hits, MAX_HITS)


func hits_left() -> int:
	return MAX_HITS - hits


## While calm: swing up to the full swing of the fight, the bob dropping to
## just above the tiles, over `time` seconds. Still harmless until `calm` ends.
func wake(time: float) -> void:
	_calm_amp = PHASES[0].amp
	create_tween().tween_property(self, "_reel", WOKEN_REEL, time).set_trans(Tween.TRANS_SINE)


## Where the middle of the clock face is (for cutscene cameras).
func clock_position() -> Vector3:
	return to_global(Vector3(CROWN.x, CROWN.y, WALL_Z))


## Where the pendulum's bob is right now.
func bob_position() -> Vector3:
	return _bob_pos()


## Where the plates are, the ones a box must reach to jam the gears.
func plate_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in _plates:
		out.append(p.global_position)
	return out


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	# Only death stops the boss (see the note at the top), not a rewind.
	var waiting := TimeManager.is_frozen and not TimeManager.is_rewinding
	_train.running = not waiting
	if waiting:
		return
	if is_defeated:
		# Out of energy: the swing dies down, then the pendulum is reeled up.
		_amp = move_toward(_amp, 0.0, delta * 9.0)
		if _amp < 3.0:
			_reel = minf(_reel + delta * 0.35, 1.0)
		_swing += delta * TAU / 3.4
		_pose()
		_lane.visible = false
		return

	if calm:
		_amp = move_toward(_amp, _calm_amp, delta * 8.0)
		_swing += delta * TAU / PHASES[0].period
		_pose()
		_lane.visible = false
		return
	_lane.visible = true

	var ph: Dictionary = PHASES[mini(hits, PHASES.size() - 1)]
	if _wait > 0.0:
		_wait -= delta
	else:
		# Phase and plane are integrated (added up frame by frame) instead of
		# computed from a clock, so changing speed after a hit never makes the
		# bob jump to a new spot.
		_amp = move_toward(_amp, ph.amp, delta * 8.0)
		_swing += delta * TAU / ph.period
		_plane += delta * deg_to_rad(ph.turn)
	_pose()

	# During a rewind the tiles are being rebuilt by their own history, and you
	# can't be hurt: just keep swinging. But a spat-out box flying back onto its
	# plate is a hit (_check_rewound_boxes).
	if TimeManager.is_rewinding:
		_check_rewound_boxes()
		return
	for k in _since_spit.size():
		_since_spit[k] += delta
	_smash_tiles()
	_hurt_player()
	_check_plates()


## Place the pendulum for the current angles.
func _pose() -> void:
	var angle := deg_to_rad(_amp) * sin(_swing)
	_pivot.rotation.y = _plane
	_arm.rotation.z = angle
	var l := length * (1.0 - 0.75 * _reel)
	_rod.mesh.set("height", l)
	_rod.position.y = -l / 2.0
	_bob.position.y = -l
	# The warning line shows how far the low part of the swing reaches.
	_lane.rotation.y = _plane
	var reach := _danger_reach()
	(_lane.mesh as BoxMesh).size = Vector3(reach * 2.0, 0.02, 0.35)
	# Brighter when the bob is close to the floor (the dangerous moment).
	var low := clampf(1.0 - (_bob_bottom() - 0.0) / 6.0, 0.0, 1.0)
	_lane_mat.albedo_color.a = 0.25 + 0.5 * low


## Horizontal distance from the centre within which the bob is low enough to hit you.
func _danger_reach() -> float:
	# The bob's centre is at pivot_height - length * cos(angle). Solve for the
	# angle at which its bottom is KILL_HEIGHT above the floor.
	var c := clampf((pivot_height - bob_radius - KILL_HEIGHT) / length, -1.0, 1.0)
	return length * sin(acos(c))


func _bob_pos() -> Vector3:
	return _bob.global_position


func _bob_bottom() -> float:
	return _bob_pos().y - bob_radius - global_position.y


func _smash_tiles() -> void:
	if _bob_bottom() > SMASH_HEIGHT:
		return
	var b := _bob_pos()
	for t in _tiles:
		var d := Vector2(t.global_position.x - b.x, t.global_position.z - b.z)
		if d.length() < bob_radius + 1.0:
			t.smash()


func _hurt_player() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or player.dead:
		return
	# Treat the player as a ball around their middle (they're about 1.8 m tall).
	var middle := player.global_position + Vector3(0, 0.9, 0)
	if middle.distance_to(_bob_pos()) < bob_radius + 0.55:
		player.die()


## Time running forwards: a box sitting on a plate is bitten by the gear, then
## spat out. That's not a hit yet (see _check_rewound_boxes).
func _check_plates() -> void:
	for k in _plates.size():
		if _jammed[k]:
			continue
		var box := _box_on(k)
		if box == null or box.is_flying():
			_bite[k] = 0.0
			continue
		if _bite[k] == 0.0:
			# The gear grabs it: a grinding noise and a few sparks.
			Sfx.play_at("push", box.global_position, 2.0)
			_burst(box.global_position + Vector3(0, box.size, 0), 10)
		_bite[k] += get_physics_process_delta_time()
		if _bite[k] >= BITE_TIME:
			_spit(k, box)


## The box on plate k, if there is one.
func _box_on(k: int) -> PushableBox:
	for body in _plates[k].get_overlapping_bodies():
		if body is PushableBox:
			return body
	return null


## The gear flings the box back into the arena. The fling is an ordinary,
## rewindable movement of the box: rewinding plays it backwards.
func _spit(k: int, box: PushableBox) -> void:
	_bite[k] = 0.0
	_since_spit[k] = 0.0
	var inward := global_position - _plates[k].global_position
	inward.y = 0.0
	box.launch(inward.normalized() * SPIT_SPEED + Vector3.UP * SPIT_UP)
	_burst(box.global_position + Vector3(0, box.size * 0.5, 0), 20)
	Sfx.play_at("bounce", box.global_position, 2.0)
	Sfx.play("crumble", -6.0)
	GameState.show_hint("The gear spits the box out! Rewind to fly it back in")


## Time running backwards: a box that the gear spat out comes flying back onto
## its plate. The gear is gold, so it doesn't rewind: it's still turning
## forwards when the box lands against its teeth. It jams: one hit.
func _check_rewound_boxes() -> void:
	for k in _plates.size():
		if _jammed[k] or _since_spit[k] > SPIT_MEMORY:
			continue
		var box := _box_on(k)
		if box:
			_hit(k, box)


func _hit(k: int, box: PushableBox) -> void:
	_jammed[k] = true
	hits += 1
	# The jam runs back along this plate's gears, and the machine (and the
	# pendulum, see PHASES) speeds up to make up for the lost branch.
	var jam_time := _train.jam(k)
	_train.speed = 0.25 * (1.0 + 0.4 * hits)
	_burst(_rim_points[k] + Vector3(0, 0.8, 0), 30)
	# The box is swallowed by the plate. The real box is removed at once (so a
	# rewind can't bring it back) and a plain copy of its mesh sinks in its place.
	var red := MapProps.mat(Color(0.95, 0.3, 0.25), 1.5, 0.5, 0.4)
	var sink := MeshInstance3D.new()
	sink.mesh = (box.get_node("Mesh") as MeshInstance3D).mesh
	sink.material_override = red
	add_child(sink)
	sink.global_position = box.global_position + Vector3(0, box.size * 0.5, 0)
	box.queue_free()
	var tw := create_tween()
	tw.tween_property(sink, "global_position:y", sink.global_position.y - box.size * 0.8, 0.8)
	Sfx.play("door", 2.0)
	Sfx.play("crumble")
	health_changed.emit(MAX_HITS - hits, MAX_HITS)
	if hits >= MAX_HITS:
		is_defeated = true          # harmless from this moment on
		await get_tree().create_timer(jam_time, false).timeout
		_defeat()
	else:
		GameState.show_hint(tr("A gear jams! %d to go. The pendulum speeds up") % (MAX_HITS - hits))


## The defeat sequence. Each step waits for the one before (await), which
## reads like a script for a cutscene. Timers are created with
## process_always = false, so pausing the game pauses the sequence too.
func _defeat() -> void:
	is_defeated = true
	defeated.emit()
	Sfx.play("boss_down")
	# Normally all three branches are jammed by now; this covers a defeat
	# triggered from code (tests, debugging).
	for k in _jammed.size():
		if not _jammed[k]:
			_jammed[k] = true
			_train.jam(k)
	var crown_pos := to_global(Vector3(CROWN.x, CROWN.y, GEAR_Z + 0.4))
	_burst(crown_pos, 70)

	# Filmed from the way in, with Tick on the solid floor there (BossShot):
	# the arena's own floor may be mostly holes by now.
	var shot := await BossShot.begin(self, Vector3(0, 0.05, 17.5))

	# 1. The machine runs down, the pendulum losing its swing over Tick...
	shot.glide(to_global(Vector3(1.9, 1.5, 22.6)), to_global(Vector3(0, 8.0, -12.0)),
			to_global(Vector3(1.6, 1.4, 21.8)), to_global(Vector3(0, 9.5, -12.0)), 2.2)
	shot.shake(0.25, 1.0)
	create_tween().tween_property(_train, "speed", 0.0, 1.8).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(2.0, false).timeout

	#    ...then the clock, close: it ticks BACKWARDS for a moment (it's a game
	#    about rewinding, after all) and stops. The hands spin back with it.
	shot.glide(to_global(Vector3(-6.0, 9.0, -8.0)), clock_position(),
			to_global(Vector3(-4.0, 11.0, -10.5)), clock_position(), 2.8)
	Sfx.play("rewind_start", -6.0)
	var tw := create_tween()
	tw.tween_property(_train, "speed", -2.5, 0.35)
	tw.tween_property(_train, "speed", 0.0, 1.0).set_ease(Tween.EASE_OUT)
	for h in _hands:
		var ht := create_tween()
		ht.tween_property(h, "spin_speed", 9.0, 0.6)
		ht.tween_property(h, "spin_speed", 0.0, 1.8).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(2.6, false).timeout
	Sfx.play("snap", -8.0, 0.0)

	# 2. The dawn lets go: the light it held back all this time comes over the
	#    tower, and the floor rebuilds in a ring that grows from the centre.
	#    Each tile's rewind history is wiped as it comes back, so rewinding
	#    can't break it again.
	shot.glide(to_global(Vector3(13.0, 11.0, 17.0)), to_global(Vector3(0, 0.0, -1.0)),
			to_global(Vector3(10.5, 8.5, 15.0)), to_global(Vector3(0, 0.5, 0)), 4.0)
	_let_the_dawn_in(2.5)
	var longest := 0.0
	for t in _tiles:
		var d := ((t as Node3D).global_position - global_position) * Vector3(1, 0, 1)
		var delay := d.length() * 0.06
		longest = maxf(longest, delay)
		get_tree().create_timer(delay, false).timeout.connect(func():
			t.restore(true)
			if t.rewindable:
				t.rewindable.clear_history())
	await get_tree().create_timer(longest + 0.3, false).timeout

	# 3. The exit rises out of the floor in a flash of light.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.85, 0.5)
		light.omni_range = 14.0
		light.light_energy = 0.0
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
		_burst(base + Vector3(0, 0.5, 0), 40)
		await rise.finished
		g.set_deferred("monitoring", true)
	await get_tree().create_timer(0.5, false).timeout
	shot.end()
	GameState.show_hint("The Regulator stops. The exit is open")
	is_finished = true


## The first morning since the break: the level's sun and sky warm up over
## `time` seconds, and stay that way. (On a copy of the sky: the file belongs to
## every World 1 level.)
func _let_the_dawn_in(time: float) -> void:
	var level := owner if owner else get_parent()
	var sun := level.get_node_or_null("Sun") as DirectionalLight3D
	var we := level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var tw := create_tween().set_parallel(true)
	tw.tween_callback(Sfx.play.bind("chime", -4.0))
	if sun:
		tw.tween_property(sun, "light_color", Color(1.0, 0.82, 0.58), time)
		tw.tween_property(sun, "light_energy", sun.light_energy * 1.35, time)
	if we:
		we.environment = we.environment.duplicate(true)
		tw.tween_property(we.environment, "fog_light_color", Color(0.95, 0.78, 0.76), time)
		var sky: ProceduralSkyMaterial = null
		if we.environment.sky:
			sky = we.environment.sky.sky_material as ProceduralSkyMaterial
		if sky:
			for part in ["sky_horizon_color", "ground_horizon_color"]:
				tw.tween_property(sky, part, Color(1.0, 0.8, 0.66), time)


## A one-shot shower of little glowing sparks.
func _burst(pos: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.1
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.75, 0.35)
	cube.material = m
	p.mesh = cube
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.5
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- building

func _build_pendulum() -> void:
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, pivot_height, 0)
	add_child(_pivot)
	# The housing it hangs from: a wide gold drum that turns with the plane.
	_pivot.add_child(MapProps.cyl(3.0, 1.6, MAT_GOLD, Vector3(0, 0.6, 0), 2.6, 24))
	_arm = Node3D.new()
	_pivot.add_child(_arm)
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.18
	rod_mesh.bottom_radius = 0.18
	rod_mesh.height = length
	_rod = MeshInstance3D.new()
	_rod.mesh = rod_mesh
	_rod.material_override = MAT_METAL
	_arm.add_child(_rod)
	var ball := SphereMesh.new()
	ball.radius = bob_radius
	ball.height = bob_radius * 2.0
	_bob = MeshInstance3D.new()
	_bob.mesh = ball
	_bob.material_override = MAT_GOLD
	_arm.add_child(_bob)
	# A flat disc through the bob, like a real clock pendulum.
	var disc := MapProps.cyl(bob_radius * 1.35, 0.3, MAT_GOLD)
	disc.rotation.x = PI / 2
	_bob.add_child(disc)

	_lane_mat = StandardMaterial3D.new()
	_lane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lane_mat.albedo_color = Color(1, 0.25, 0.2, 0.5)
	_lane = MeshInstance3D.new()
	_lane.mesh = BoxMesh.new()
	_lane.material_override = _lane_mat
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lane.position.y = 0.03
	add_child(_lane)
	_pose()


## The clock face, on a tall machine wall behind the arena.
func _build_clock() -> void:
	var face := MapProps.mat(Color(0.9, 0.92, 0.98), 0.3)
	var dark := MapProps.mat(Color(0.12, 0.14, 0.2), 0.0, 0.4, 0.5)
	var clock := MapProps.clock(7.0, face, MAT_GOLD, dark, 0.5)
	clock.position = Vector3(CROWN.x, CROWN.y, GEAR_Z + 0.45)   # in front of the crown gear
	add_child(clock)
	for c in clock.get_children():
		if c is MapMotion:
			_hands.append(c)
	add_child(MapProps.box(Vector3(30, 25, 1.2), MAT_METAL, Vector3(0, 12.5, WALL_Z - 0.6)))


## The gear train: the crown gear behind the clock, and one branch per plate:
##   wall:  a chain from the crown down to the floor,
##   bevel: a gearbox where the drive turns from the wall onto the floor,
##   floor: a chain of flat gears along a bed and the rim, ending beside the plate.
func _build_machine() -> void:
	_train = GearTrain.new()
	add_child(_train)
	var crown := _train.add_gear(Vector3(CROWN.x, CROWN.y, GEAR_Z), CROWN_R, Basis(), -1, -1, 1.0, MAT_GOLD)
	var flat := Basis(Vector3.RIGHT, -PI / 2)      # gear axle pointing up: lying on the floor
	var rim_c := ARENA_HALF + RIM / 2.0              # centre line of the rim (12.45)
	var made_beds := {}
	for k in plates.size():
		var plate := get_node(plates[k]) as Area3D
		_plates.append(plate)
		_bite.append(0.0)
		_since_spit.append(INF)
		_jammed.append(false)
		var rel := to_local(plate.global_position)
		# Which side of the arena is this plate nearest? Its gears end on that rim.
		var bx: float
		var rim_pt: Vector3
		var wall_path: Array[Vector3] = []
		if absf(rel.x) > absf(rel.z):
			bx = signf(rel.x) * rim_c
			rim_pt = Vector3(bx, BED_TOP + 0.17, rel.z)
			wall_path.append(Vector3(bx * 0.75, 8.0, GEAR_Z))   # bend on the way down
		else:
			bx = rel.x
			rim_pt = Vector3(bx, BED_TOP + 0.17, -rim_c)
		wall_path.append(Vector3(bx, 1.9, GEAR_Z))
		_rim_points.append(to_global(rim_pt))
		var down := _train.add_chain(crown, wall_path, k)
		# Bevel: the first floor gear turns with the last wall gear (through a
		# gearbox, the metal block that hides where they meet).
		var start := Vector3(bx, BED_TOP + 0.17, GEAR_Z + 1.45)
		var turn := _train.add_gear(start, 0.9, flat, k, -1, -_train.ratio_of(down[-1]))
		add_child(MapProps.box(Vector3(1.5, 1.1, 1.5), MAT_METAL, Vector3(bx, BED_TOP + 0.5, GEAR_Z + 0.45)))
		var floor_path: Array[Vector3] = [rim_pt]
		_train.add_chain(turn, floor_path, k, 0.9, 0.6)
		# A bed for the floor gears to lie on, from the rim to the wall.
		if not made_beds.has(bx):
			made_beds[bx] = true
			var z0 := -ARENA_HALF - RIM
			_solid_box(Vector3(RIM, 1.6, z0 - WALL_Z), Vector3(bx, BED_TOP - 0.8, (z0 + WALL_Z) / 2.0))
	_train.speed = 0.25


## A block you can stand on (a StaticBody3D with a box shape and a mesh).
## `shadow` off: it doesn't block the sun. The hall's walls and ceiling use that,
## or the sun (which is outside) would leave the whole hall in shadow.
func _solid_box(size: Vector3, pos: Vector3, mat: Material = MAT_WALL, shadow := true) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	if not shadow:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)
	add_child(body)


## The clock tower's inside: four walls, a ceiling with the beams the pendulum
## hangs from, tall windows, pillars that hold the arena up out of a deep shaft,
## and lamps. Everything is plain boxes, built in code like the rest of the boss.
## With `open_air` it's the ruin of that tower, open to the dawn: only the back
## wall, the pillars and the beams are left (no side or front walls, windows,
## ceiling, shaft floor or entrance door), so you see the gorge around you.
func _build_hall() -> void:
	var first_new := get_child_count()
	var dark := MapProps.mat(Color(0.07, 0.08, 0.12), 0.0, 0.0, 0.9)
	var glass := MapProps.mat(Color(0.62, 0.78, 1.0), 1.6)
	var h := CEILING - PIT_FLOOR
	var mid_y := (CEILING + PIT_FLOOR) / 2.0
	var depth := HALL_FRONT - HALL_BACK
	var mid_z := (HALL_FRONT + HALL_BACK) / 2.0
	var width := HALL_HALF * 2.0 + 2.0

	# Walls and ceiling (1 m thick, just outside the given lines).
	_solid_box(Vector3(width, h, 1), Vector3(0, mid_y, HALL_BACK - 0.5), MAT_WALL, false)
	if open_air:
		_build_frame(width, depth, mid_z, h, mid_y)
		return
	for side in [-1.0, 1.0]:
		_solid_box(Vector3(1, h, depth + 2), Vector3(side * (HALL_HALF + 0.5), mid_y, mid_z), MAT_WALL, false)
		# Front wall, either side of the door.
		var part := HALL_HALF - DOOR_W / 2.0
		_solid_box(Vector3(part, h, 1), Vector3(side * (DOOR_W / 2.0 + part / 2.0), mid_y, HALL_FRONT + 0.5), MAT_WALL, false)
	_solid_box(Vector3(DOOR_W, CEILING - DOOR_H, 1), Vector3(0, (CEILING + DOOR_H) / 2.0, HALL_FRONT + 0.5), MAT_WALL, false)
	_solid_box(Vector3(DOOR_W, -PIT_FLOOR, 1), Vector3(0, PIT_FLOOR / 2.0, HALL_FRONT + 0.5), MAT_WALL, false)
	_solid_box(Vector3(width, 1, depth + 2), Vector3(0, CEILING + 0.5, mid_z), MAT_WALL, false)
	_solid_box(Vector3(width, 1, depth + 2), Vector3(0, PIT_FLOOR - 0.5, mid_z), dark, false)

	# The door you came in by: a short passage, closed behind you.
	var passage_z := HALL_FRONT + 2.5
	_solid_box(Vector3(DOOR_W + 2, 1, 4), Vector3(0, -0.5, passage_z))                # its floor
	_solid_box(Vector3(10, 1, HALL_FRONT - 20.9), Vector3(0, -0.5, (HALL_FRONT + 20.9) / 2.0))  # up to the entrance
	_solid_box(Vector3(DOOR_W, DOOR_H, 0.4), Vector3(0, DOOR_H / 2.0, passage_z + 1.6), MAT_METAL)
	add_child(MapProps.box(Vector3(DOOR_W + 0.6, 0.4, 0.6), MAT_GOLD, Vector3(0, DOOR_H + 0.2, HALL_FRONT - 0.1)))
	for side in [-1.0, 1.0]:
		add_child(MapProps.box(Vector3(0.4, DOOR_H, 0.6), MAT_GOLD, Vector3(side * (DOOR_W / 2.0 + 0.2), DOOR_H / 2.0, HALL_FRONT - 0.1)))

	# Pillars along the side walls, with a tall window between each pair, and
	# a lamp on each pillar.
	var z := HALL_BACK + 4.0
	var k := 0
	while z < HALL_FRONT - 2.0:
		for side in [-1.0, 1.0]:
			var x: float = side * (HALL_HALF - 0.4)
			_solid_box(Vector3(0.8, h, 1.6), Vector3(x, mid_y, z), MAT_METAL, false)
			add_child(MapProps.box(Vector3(1.2, 0.5, 2.0), MAT_GOLD, Vector3(x, 26.0, z)))     # a ring of trim
			if z + 4.0 < HALL_FRONT - 1.0:
				add_child(MapProps.box(Vector3(0.1, 13.0, 3.6), glass, Vector3(side * (HALL_HALF - 0.05), 17.0, z + 4.0)))
			if k % 2 == 0:
				_lamp(Vector3(side * (HALL_HALF - 1.1), 9.0, z))
		z += 8.0
		k += 1

	# Ceiling beams, crossing over the centre, and the mount the pendulum's
	# drum hangs from.
	for beam in [MapProps.box(Vector3(width, 1.6, 1.6), MAT_METAL, Vector3(0, CEILING - 0.8, 0)),
			MapProps.box(Vector3(1.6, 1.6, depth), MAT_METAL, Vector3(0, CEILING - 0.8, mid_z))]:
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)
	# A collar joining the top of the drum (pivot + 1.4 m) to the beam above it.
	var drum_top := pivot_height + 1.4
	add_child(MapProps.cyl(1.0, 1.2, MAT_METAL, Vector3(0, drum_top + 0.2, 0)))
	add_child(MapProps.cyl(1.4, 0.4, MAT_GOLD, Vector3(0, CEILING - 1.8, 0)))

	# The arena stands on four pillars rising out of the shaft.
	var c := ARENA_HALF + RIM / 2.0
	for p in [Vector2(-c, -c), Vector2(c, -c), Vector2(-c, c), Vector2(c, c)]:
		add_child(MapProps.box(Vector3(2.4, -1.0 - PIT_FLOOR, 2.4), MAT_METAL, Vector3(p.x, (PIT_FLOOR - 1.0) / 2.0, p.y)))

	# Nothing in the hall casts a shadow: the sun is outside, so the walls,
	# beams and windows would otherwise throw big dark bands across the arena.
	# The light inside is "faked" as if it came in through the windows.
	for i in range(first_new, get_child_count()):
		for g in get_child(i).find_children("*", "GeometryInstance3D", true, false) + [get_child(i)]:
			if g is GeometryInstance3D:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The open tower: pillars down each side (with gold trim and lamps, as in the
## closed hall), beams along the top joining them into a frame, the cross beams
## the pendulum hangs from, and the four pillars under the arena. Nothing
## casts a shadow, as in the closed hall.
func _build_frame(width: float, depth: float, mid_z: float, h: float, mid_y: float) -> void:
	var first_new := get_child_count()
	var top := CEILING - 0.8
	var z := HALL_BACK + 4.0
	var k := 0
	var last_z := z
	while z < HALL_FRONT - 2.0:
		for side in [-1.0, 1.0]:
			var x: float = side * (HALL_HALF - 0.4)
			_solid_box(Vector3(0.8, h, 1.6), Vector3(x, mid_y, z), MAT_METAL, false)
			add_child(MapProps.box(Vector3(1.2, 0.5, 2.0), MAT_GOLD, Vector3(x, 26.0, z)))
			if k % 2 == 0:
				_lamp(Vector3(side * (HALL_HALF - 1.1), 9.0, z))
		last_z = z
		z += 8.0
		k += 1
	# Beams along each side and across the front: the top of the frame.
	var run := last_z - HALL_BACK
	for side in [-1.0, 1.0]:
		add_child(MapProps.box(Vector3(1.2, 1.2, run), MAT_METAL, Vector3(side * (HALL_HALF - 0.4), top, HALL_BACK + run / 2.0)))
	add_child(MapProps.box(Vector3(width - 2.0, 1.2, 1.2), MAT_METAL, Vector3(0, top, last_z)))
	# The cross beams over the centre, and the mount the drum hangs from.
	add_child(MapProps.box(Vector3(width - 2.0, 1.6, 1.6), MAT_METAL, Vector3(0, top, 0)))
	add_child(MapProps.box(Vector3(1.6, 1.6, last_z - HALL_BACK), MAT_METAL, Vector3(0, top, (last_z + HALL_BACK) / 2.0)))
	var drum_top := pivot_height + 1.4
	add_child(MapProps.cyl(1.0, 1.2, MAT_METAL, Vector3(0, drum_top + 0.2, 0)))
	add_child(MapProps.cyl(1.4, 0.4, MAT_GOLD, Vector3(0, CEILING - 1.8, 0)))
	var c := ARENA_HALF + RIM / 2.0
	for p in [Vector2(-c, -c), Vector2(c, -c), Vector2(-c, c), Vector2(c, c)]:
		add_child(MapProps.box(Vector3(2.4, -1.0 - PIT_FLOOR, 2.4), MAT_METAL, Vector3(p.x, (PIT_FLOOR - 1.0) / 2.0, p.y)))
	for i in range(first_new, get_child_count()):
		for g in get_child(i).find_children("*", "GeometryInstance3D", true, false) + [get_child(i)]:
			if g is GeometryInstance3D:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A wall lamp: a gold bracket, a glowing globe and a warm light.
func _lamp(pos: Vector3) -> void:
	var inward := -signf(pos.x)
	add_child(MapProps.box(Vector3(0.9, 0.15, 0.3), MAT_GOLD, pos + Vector3(-inward * 0.2, -0.4, 0)))
	add_child(MapProps.ball(0.35, MapProps.mat(Color(1, 0.85, 0.6), 3.0), pos + Vector3(inward * 0.2, 0, 0)))
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.82, 0.6)
	light.omni_range = 16.0
	light.light_energy = 1.4
	add_child(light)
	light.position = pos + Vector3(inward * 0.8, 0, 0)


## Keeps you off the rim (the arena's low walls, where the gears lie): you could
## otherwise jump up and walk round the edge, safe from the pendulum.
##   - A railing along every edge you could reach shows it's off limits. It is
##     only waist high, because the bob swings just 2 m above the rim's inner edge.
##   - The real stop is an invisible box over the whole rim, on physics layer 5
##     ("player_barrier"). The player collides with that layer, but the camera
##     and the boxes don't, so the camera never bumps into thin air.
func _build_rails() -> void:
	var e := ARENA_HALF + 0.15                 # just inside the rim's inner edge
	var door := 5.0                            # half the width of the entrance strip
	var front := ARENA_HALF + RIM              # front edge of the rim pieces beside the entrance
	for seg in [
			[Vector3(-e, 0, -e), Vector3(-e, 0, e)], [Vector3(e, 0, -e), Vector3(e, 0, e)],
			[Vector3(-e, 0, -e), Vector3(e, 0, -e)],
			[Vector3(-e, 0, e), Vector3(-door - 0.15, 0, e)], [Vector3(door + 0.15, 0, e), Vector3(e, 0, e)],
			[Vector3(-door - 0.15, 0, e), Vector3(-door - 0.15, 0, front)],
			[Vector3(door + 0.15, 0, e), Vector3(door + 0.15, 0, front)]]:
		_railing(seg[0], seg[1])
	var c := ARENA_HALF + RIM / 2.0
	var tall := 5.0
	var y := BED_TOP + tall / 2.0
	_barrier(Vector3(RIM, tall, 2.0 * front), Vector3(-c, y, 0))
	_barrier(Vector3(RIM, tall, 2.0 * front), Vector3(c, y, 0))
	_barrier(Vector3(2.0 * ARENA_HALF, tall, RIM), Vector3(0, y, -c))
	var piece := ARENA_HALF - door
	for side in [-1.0, 1.0]:
		_barrier(Vector3(piece, tall, RIM), Vector3(side * (door + piece / 2.0), y, c))


## Posts every ~2.2 m between a and b (on the rim), a gold top rail and a middle rail.
func _railing(a: Vector3, b: Vector3) -> void:
	var height := 1.1
	var along := b - a
	var n := maxi(1, ceili(along.length() / 2.2))
	for i in n + 1:
		var p := a + along * (float(i) / n)
		add_child(MapProps.box(Vector3(0.16, height, 0.16), MAT_METAL, p + Vector3(0, BED_TOP + height / 2.0, 0)))
	var mid := (a + b) / 2.0
	var size := Vector3(absf(along.x) + 0.16, 0.12, absf(along.z) + 0.16)
	add_child(MapProps.box(size, MAT_GOLD, mid + Vector3(0, BED_TOP + height, 0)))
	add_child(MapProps.box(size * Vector3(1, 0.6, 1), MAT_METAL, mid + Vector3(0, BED_TOP + height * 0.5, 0)))


## An invisible wall only the player bumps into (layer 5, see _build_rails).
func _barrier(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 16      # layer 5 = bit value 16 (layers count 1, 2, 4, 8, 16...)
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
