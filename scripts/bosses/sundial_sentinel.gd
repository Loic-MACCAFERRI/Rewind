class_name SundialSentinel
extends Node3D
## THE SUNDIAL SENTINEL, World 2's boss: you fight on the face of a giant
## sundial. The Sentinel is the gnomon, the tall stone column in the middle, and
## the sun circling the sky is its weapon.
##
## Put this node at the centre of the dial, at floor height. Like the Regulator it
## builds everything in code: the dial, the raised rim with its 12 hour plates,
## the column, and it takes over the level's sun (the DirectionalLight3D).
##
## How the fight works
##   - The sun goes round the sky, so the column's shadow sweeps round the dial
##     like the hand of a clock.
##   - Every few seconds the sun CHARGES (it hums and the light gets harsh) and
##     then FLARES: everything outside the column's shadow burns. Stay in the shadow.
##   - One hour plate on the rim glows gold, with a beam of light over it. Ride a
##     lift up to the rim, and be standing on that plate when the shadow points
##     at it (covers it). That's the Sentinel's hour, and it holds it: nothing
##     happens yet. Now REWIND: the sun goes back with you and the shadow slides
##     back over the plate the wrong way. The Sentinel's whole job is holding
##     the sun, and dragging it backwards cracks the column: one hit (see
##     _check_rewound). Then another plate lights up.
##   - Each hit makes the sun turn faster and flare more often, and the first
##     two throw you off the rim, back down onto the dial (_throw_down). The
##     fight pauses while Tick picks himself up, then the next phase starts.
##   - After 3 hits the sun sets (see _defeat) and the exit rises from the dial.
##
## How the shadow is used
##   The shadow you see is a real shadow: this script turns the level's sun, and
##   Godot's shadow mapping draws the column's shadow. "Am I in the shadow?" is
##   then answered with a little geometry (in_shadow): the column is a cylinder
##   of radius COLUMN_R, so its shadow on the ground is a strip COLUMN_R wide on
##   each side, starting at the column and pointing away from the sun.
##
## How it treats time
##   Like every boss, hits are never undone and the flares keep their rhythm
##   whatever you do (time-immune). But the SUN rewinds with you: a Rewindable
##   child records the sun's angle and height every frame, and plays them back
##   while you rewind, so the shadow slides back to where it was when you were
##   there. (record_transform is off: only the sun is rewound, not this node.)
##   The rewind stops at the defeat, so the sunset can't be undone.
##   And the rewind is your weapon here: the column only cracks when its sun
##   is pulled backwards over the glowing plate with Tick standing on it.
##   Only death pauses it (while you decide to rewind), like every other object.

signal health_changed(hits_left: int, max_hits: int)
signal defeated

@export var boss_name := "The Sundial Sentinel"
@export var goal: NodePath                    ## hidden exit, shown once beaten
@export var defeat_caption := "sunset"        ## shown on the boss bar when beaten

const MAX_HITS := 3
## Per phase (one phase per hits taken): how fast the sun goes round (degrees/s),
## the calm seconds between flares, and how long it charges before a flare.
const PHASES := [
	{"turn": 11.0, "gap": 4.0, "charge": 1.6},
	{"turn": 15.0, "gap": 3.2, "charge": 1.4},
	{"turn": 19.0, "gap": 2.6, "charge": 1.2},
]
const FLARE_TIME := 0.35      ## how long a flare burns (any frame of it kills)
const START_DELAY := 3.0      ## the sun comes down from noon before the first flare
const SUN_HEIGHT := 30.0      ## the sun's angle above the horizon during the fight (degrees)
const NOON_HEIGHT := 72.0     ## ...and at the start (High Noon's usual sun)
const THROW_SPEED := 9.0      ## how hard a hit throws you inwards, off the rim (m/s)...
const THROW_UP := 8.0         ## ...and upwards (m/s)
const INTERMISSION_MAX := 6.0 ## longest pause between phases (s), if Tick never reports he's up
const LEAD_TIME := 9.0        ## a new target plate is about this many seconds ahead of the shadow

const DIAL_R := 13.0          ## the dial floor (you fight on it)
const RIM_OUT := 16.5         ## the raised rim, from DIAL_R to RIM_OUT
const RIM_TOP := 4.0          ## too high to jump (a jump is about 2.1 m): take a lift
const RIM_BLOCKS := 48        ## the rim is a ring of stone blocks
const PLATE_R := 14.75        ## hour plates sit on the rim, this far from the centre
const PLATE_SIZE := 1.15      ## plate radius (standing within this counts)
const COLUMN_R := 2.0         ## the Sentinel: a column this wide...
const COLUMN_H := 16.0        ## ...and this tall (with its pointed cap)
const SHAFT_H := 13.5         ## the straight part, below the cap (it casts the full-width shadow)
const BAND_HEIGHTS := [4.5, 8.0, 11.5]   ## one gold band per hit it can take

const MAT_GOLD := preload("res://materials/gold.tres")
const MAT_METAL := preload("res://materials/metal.tres")

enum Sun { CALM, CHARGE, FLARE }

var hits := 0
var is_defeated := false      ## the fight is over (no more danger)
var is_finished := false      ## ...and the defeat animation is done, exit open
## While true (its introduction cutscene, SentinelIntro), the sun stays at noon
## and never flares. When it ends, the fight starts as usual: the sun comes
## down from noon, then the first flare.
var calm := false

var _sun_angle := -PI / 2.0   ## where the sun is, around the dial (radians, 0 = +X)
var _sun_height := NOON_HEIGHT
var _sun := Sun.CALM
var _timer := START_DELAY
var _target := -1             ## index of the glowing plate (-1 = none right now)
var _used: Array[bool] = []   ## plates already hit (never chosen again)
var _intermission := false    ## between phases: sun stopped, no flares (see _intermission_until_up)
var _turn_speed := 0.0        ## eases towards the phase's "turn" (and to 0 at the end)
var _ready_to_pull := false   ## Tick has stood on the target in its shadow ("Now rewind!" shown)

# Found or built in _ready:
var _light: DirectionalLight3D
var _base_energy := 1.6
var _base_color := Color.WHITE
var _env: Environment
var _plates: Array[MeshInstance3D] = []
var _numerals: Array[Label3D] = []
var _beam: MeshInstance3D
var _bands: Array[MeshInstance3D] = []
var _eye: Node3D              ## the gold ring on top: it turns to face the sun
var _eye_core: MeshInstance3D
var _eye_mat: StandardMaterial3D
var _plate_mat: StandardMaterial3D
var _lit_mat: StandardMaterial3D
var _spent_mat: StandardMaterial3D
var _column_parts: Array[Node] = []   ## the meshes that DO cast the shadow
var _column_cracks: Array = []      ## crack slabs on the column (they go when it breaks)
var _column_body: StaticBody3D        ## the column's collision (removed when it crumbles)
var _stone: StandardMaterial3D        ## the column's stone (its chunks reuse it)
var _home := Vector3.ZERO             ## where this node stands when the ground isn't shaking
var _quake := 0.0                     ## arena shake "trauma", 0..1, fades out
var _quake_strength := 0.0            ## metres, at full trauma
var _quake_fade := 1.0


func _ready() -> void:
	add_to_group("boss")
	_home = position
	_build_dial()
	_build_rim()
	_build_column()
	_take_over_sky()
	# The sun's history, for the rewind (see the note at the top).
	var history := Rewindable.new()
	history.record_transform = false
	add_child(history)
	_only_column_shadow.call_deferred()
	for i in 12:
		_used.append(false)
	var g := get_node_or_null(goal) as Area3D
	if g:
		g.visible = false
		g.set_deferred("monitoring", false)
	# The shadow starts pointing at the entrance (+Z): you begin in the shade.
	_sun_angle = -PI / 2.0
	_aim_sun()
	health_changed.emit(MAX_HITS - hits, MAX_HITS)


func hits_left() -> int:
	return MAX_HITS - hits


# ---------------------------------------------------------------- the sun

## Direction the shadow points, on the ground (x, z): straight away from the sun.
func shadow_dir() -> Vector2:
	return -Vector2(cos(_sun_angle), sin(_sun_angle))


## Is this point (world space) in the column's shadow?
func in_shadow(p: Vector3, margin := 0.0) -> bool:
	var rel := p - global_position
	var v := Vector2(rel.x, rel.z)
	var d := shadow_dir()
	var along := v.dot(d)              # how far out along the shadow
	var across := absf(v.cross(d))     # how far to the side of its middle line
	if along < 0.0 or across > COLUMN_R - margin:
		return false
	# The shadow slopes down away from the column: at `along` metres out it only
	# covers what is lower than SHAFT_H - along * tan(sun height).
	return rel.y < SHAFT_H - along * tan(deg_to_rad(_sun_height))


## What the Rewindable records each frame, and puts back while rewinding.
func _rewind_capture() -> Dictionary:
	return {"angle": _sun_angle, "height": _sun_height}


func _rewind_apply(s: Dictionary) -> void:
	if is_defeated:
		return            # the sunset is final
	_sun_angle = s.angle
	_sun_height = s.height
	_aim_sun()


## Point the level's sun (and so the sky's sun disc, which follows it) at the
## current angle and height.
func _aim_sun() -> void:
	if _light == null:
		return
	var h := deg_to_rad(_sun_height)
	var to_sun := Vector3(cos(h) * cos(_sun_angle), sin(h), cos(h) * sin(_sun_angle))
	# A light shines along its -Z axis, so -Z must point from the sun to the ground.
	_light.global_basis = Basis.looking_at(-to_sun, Vector3.UP)
	if _eye:
		_eye.rotation.y = -_sun_angle + PI / 2.0     # the ring faces the sun


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	var waiting := TimeManager.is_frozen and not TimeManager.is_rewinding
	if waiting:
		return
	_update_quake(delta)
	if calm:
		_aim_sun()
		return
	if is_defeated:
		_turn_speed = move_toward(_turn_speed, 0.0, delta * 8.0)
		_sun_angle += deg_to_rad(_turn_speed) * delta
		_aim_sun()
		return

	var ph: Dictionary = PHASES[mini(hits, PHASES.size() - 1)]
	# While rewinding, the Rewindable moves the sun back (_rewind_apply).
	if not TimeManager.is_rewinding:
		_turn_speed = move_toward(_turn_speed, 0.0 if _intermission else ph.turn, delta * (14.0 if _intermission else 6.0))
		_sun_angle = wrapf(_sun_angle + deg_to_rad(_turn_speed) * delta, -PI, PI)
		_sun_height = move_toward(_sun_height, SUN_HEIGHT, delta * (NOON_HEIGHT - SUN_HEIGHT) / START_DELAY)
	_aim_sun()
	if _intermission:
		# Calm between phases: the light settles back to normal, nothing can hurt you.
		if _light:
			_light.light_energy = lerpf(_light.light_energy, _base_energy, 1.0 - exp(-4.0 * delta))
			_light.light_color = _light.light_color.lerp(_base_color, 1.0 - exp(-4.0 * delta))
		_sun = Sun.CALM
		return
	_run_flares(delta, ph)
	_animate_target()

	if TimeManager.is_rewinding:
		# You can't be hurt while time runs backwards, but this is when you score.
		var rp := get_tree().get_first_node_in_group("player") as Player
		if rp and not rp.dead:
			_check_rewound(rp)
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or player.dead:
		return
	if _sun == Sun.FLARE and not in_shadow(player.global_position + Vector3(0, 0.3, 0), 0.3):
		player.die()
		return
	_check_target(player)


## The flare cycle: CALM -> CHARGE -> FLARE -> CALM ... The sun's light shows
## which part we're in: normal, then harsher and warmer, then blinding.
func _run_flares(delta: float, ph: Dictionary) -> void:
	_timer -= delta
	match _sun:
		Sun.CALM:
			if _timer <= 0.0:
				_sun = Sun.CHARGE
				_timer = ph.charge
				Sfx.play("charge", -2.0, 0.0)
		Sun.CHARGE:
			if _timer <= 0.0:
				_sun = Sun.FLARE
				_timer = FLARE_TIME
				Sfx.play("flare")
		Sun.FLARE:
			if _timer <= 0.0:
				_sun = Sun.CALM
				_timer = ph.gap
	# 0 when calm, rising to 1 through the charge, 1 during the flare.
	var heat := 0.0
	if _sun == Sun.CHARGE:
		heat = clampf(1.0 - _timer / ph.charge, 0.0, 1.0)
	elif _sun == Sun.FLARE:
		heat = 1.0
	if _light:
		var energy := _base_energy * (1.0 + 1.4 * heat * heat)
		if _sun == Sun.FLARE:
			energy = _base_energy * 4.5
		_light.light_energy = energy
		_light.light_color = _base_color.lerp(Color(1, 0.72, 0.42), heat)
	_eye_mat.emission_energy_multiplier = 0.6 + 5.0 * heat


## Time running forwards: standing on the glowing plate while the shadow
## covers it isn't a hit yet. It's the moment to rewind, so we say so.
func _check_target(player: Player) -> void:
	if _target < 0 or not player.is_on_floor():
		return
	if _on_target(player) and in_shadow(_plates[_target].global_position) and not _ready_to_pull:
		_ready_to_pull = true
		Sfx.play("chime")
		GameState.show_hint("Now rewind: drag the sun back!")


## Time running backwards: Tick (rewound too) is on the glowing plate while
## the shadow, going back, covers it. The sun is being pulled backwards over
## the Sentinel's hour: a hit.
func _check_rewound(player: Player) -> void:
	if _target >= 0 and _on_target(player) and in_shadow(_plates[_target].global_position):
		_hit(player)


func _on_target(player: Player) -> bool:
	var plate := _plates[_target].global_position
	var feet := player.global_position
	var flat := Vector2(feet.x - plate.x, feet.z - plate.z)
	return flat.length() < PLATE_SIZE and absf(feet.y - plate.y) < 0.6


func _hit(player: Player) -> void:
	var k := _target
	_used[k] = true
	_target = -1
	_ready_to_pull = false
	hits += 1
	_plates[k].material_override = _spent_mat
	_numerals[k].modulate = Color(0.45, 0.4, 0.35)
	_beam.visible = false
	_burst(_plates[k].global_position + Vector3(0, 0.4, 0), 30)
	# One of the column's gold bands goes dark.
	var band := _bands[hits - 1]
	_burst(band.global_position, 40)
	band.material_override = MapProps.mat(Color(0.18, 0.15, 0.14), 0.0, 0.3, 0.8)
	Sfx.play("door", 2.0)
	Sfx.play("crumble")
	health_changed.emit(MAX_HITS - hits, MAX_HITS)
	# The whole arena shudders and the column cracks, on the side the hit came from.
	var side := _plate_angle(k)
	quake(0.14, 0.8)
	player.shake_camera(0.3, 0.7)
	_crack_column(side, 0.9, BAND_HEIGHTS[hits - 1] + 1.5, 3.0)
	_crack_floor(side, PLATE_R - 2.2, 3.0)
	if hits >= MAX_HITS:
		is_defeated = true
		_defeat()
	else:
		GameState.show_hint("The Sentinel cracks and throws you down!")
		# The hit lands mid-rewind. Rewinding moves Tick, so the throw waits
		# until you let go (it would be undone frame by frame otherwise). If
		# you rewound right off the rim meanwhile, there's nothing to throw.
		if TimeManager.is_rewinding:
			await TimeManager.rewind_stopped
		if player.global_position.y > RIM_TOP - 1.0:
			_throw_down(player, _plates[k].global_position)
		await _intermission_until_up(player)
		if is_defeated:
			return
		# The next phase: faster sun, more flares (PHASES), and a new plate.
		_sun = Sun.CALM
		_timer = PHASES[mini(hits, PHASES.size() - 1)].gap
		GameState.show_hint(tr("Phase %d: the sun speeds up. %d to go") % [hits + 1, MAX_HITS - hits])
		Sfx.play("charge", -4.0, 0.0)
		_pick_target()


## Between phases the fight holds its breath: the sun slows to a stop and
## there are no flares, while Tick picks himself up (his recover move, see
## Player.knock_back). It ends when the player sends `recovered`, or after
## INTERMISSION_MAX seconds of game time in case that never comes (say you
## rewound to before the throw).
func _intermission_until_up(player: Player) -> void:
	_intermission = true
	var up := [false]      # an Array, so the lambda below can change it
	var on_up := func(): up[0] = true
	player.recovered.connect(on_up, CONNECT_ONE_SHOT)
	var waited := 0.0
	while not up[0] and waited < INTERMISSION_MAX:
		await get_tree().physics_frame
		if not (TimeManager.is_frozen and not TimeManager.is_rewinding):
			waited += get_physics_process_delta_time()
	if player.recovered.is_connected(on_up):
		player.recovered.disconnect(on_up)
	await get_tree().create_timer(0.4, false).timeout
	_intermission = false


## After the 1st and 2nd hits the plate throws you off the rim, back down onto
## the dial. Without this you could stay up there and walk round with the
## shadow, plate to plate; now each hit means the lifts again, with the sun
## moving on meanwhile.
##   The numbers: thrown inwards at THROW_SPEED and up at THROW_UP, you fly
##   about 0.8 s (up 1.2 m, then down 5 m) and land about 6 m inside the rim,
##   well clear of it. knock_back() stops you steering back during the flight.
func _throw_down(player: Player, plate: Vector3) -> void:
	var inward := global_position - plate
	inward.y = 0.0
	player.knock_back(inward.normalized() * THROW_SPEED + Vector3.UP * THROW_UP, 0.8, true)
	Sfx.play("bounce", 2.0, 0.0)
	Sfx.play("flare", -6.0)
	# A ring of sparks bursting out of the plate.
	_burst(plate + Vector3(0, 0.2, 0), 60)


## Shake the whole arena: dial, rim, column and all. This node is the parent
## of everything the boss built, so moving it moves the lot, collision included
## (only by a few centimetres, so Tick just rides along). The level's lifts are
## not ours and stay still, which nobody notices mid-shake.
func quake(strength: float, time: float) -> void:
	_quake_strength = maxf(strength, _quake_strength * _quake * _quake)
	_quake = 1.0
	_quake_fade = 1.0 / time


func _update_quake(delta: float) -> void:
	if _quake <= 0.0:
		return
	_quake = maxf(_quake - delta * _quake_fade, 0.0)
	var amount := _quake_strength * _quake * _quake      # squared: a smooth fade
	position = _home + Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * amount


## CRACKS
## A crack is first drawn as lines on a flat sheet (2D), then laid onto a
## surface: the column (the sheet wrapped round it) or the floor (the sheet
## lying flat). That way one branching routine (_grow) serves both.
##
## _grow walks forward in short jagged steps, leaning back towards its main
## direction so it doesn't wander off, and now and then splits: a branch goes
## off at an angle and is grown the same way (recursion), thinner and shorter,
## and can split again itself (`depth` says how many more times). Each point
## also gets a time (distance / CRACK_SPEED), so the crack visibly runs along
## and the branches start when the main crack reaches them.
const CRACK_SPEED := 9.0      ## how fast a crack runs (m/s)


func _grow(lines: Array, start: Vector2, dir: float, length: float, width: float,
		depth: int, t0: float, max_r := INF) -> void:
	var pts: Array[Vector2] = [start]
	var times: Array[float] = [t0]
	var p := start
	var a := dir
	var travelled := 0.0
	while travelled < length:
		# A random kink, then pull a third of the way back towards `dir`.
		a = lerp_angle(a + randf_range(-0.6, 0.6), dir, 0.35)
		var step := randf_range(0.3, 0.65)
		var next := p + Vector2(cos(a), sin(a)) * step
		if next.length() > max_r:
			break
		p = next
		travelled += step
		pts.append(p)
		times.append(t0 + travelled / CRACK_SPEED)
		# Split now and then (not right at the start or the very end).
		if depth > 0 and travelled > 0.6 and travelled < length * 0.85 and randf() < 0.28:
			var side := 1.0 if randf() < 0.5 else -1.0
			_grow(lines, p, a + side * randf_range(0.5, 1.1), (length - travelled) * randf_range(0.35, 0.7),
					width * 0.65, depth - 1, times[-1], max_r)
	if pts.size() > 1:
		lines.append({"pts": pts, "times": times, "width": width})


## Lay 2D crack lines onto a surface as thin dark slabs with a hot orange glow.
## `place` turns a 2D point into a 3D one (relative to this node), `normal`
## gives "out of the surface" there, so the slabs lie flat on it. Lines get
## thinner towards their tips. Slabs are added to `into` if given (the column
## keeps its cracks, to remove them when it breaks). Returns the material, so
## the caller can make it flare.
func _lay_cracks(lines: Array, place: Callable, normal: Callable, glow: float, into: Array = []) -> StandardMaterial3D:
	var m := MapProps.mat(Color(0.08, 0.05, 0.04), 0.0, 0.0, 1.0)
	m.emission_enabled = true
	m.emission = Color(1, 0.45, 0.12)
	m.emission_energy_multiplier = glow
	var longest := 0.0
	for line in lines:
		var pts: Array[Vector2] = line.pts
		var n := pts.size() - 1
		for i in n:
			var a: Vector3 = place.call(pts[i])
			var b: Vector3 = place.call(pts[i + 1])
			var w: float = line.width * lerpf(1.0, 0.35, float(i) / n)
			var seg := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(w, 0.04, a.distance_to(b) + w * 0.5)
			seg.mesh = box
			seg.material_override = m
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# looking_at points the slab's -Z along the crack and its Y out of the surface.
			seg.transform = Transform3D(Basis.looking_at(b - a, normal.call((pts[i] + pts[i + 1]) / 2.0)), (a + b) / 2.0)
			seg.visible = false
			add_child(seg)
			into.append(seg)
			var when: float = line.times[i]
			longest = maxf(longest, when)
			get_tree().create_timer(when, false).timeout.connect(seg.show)
	# The glow flares as it opens, then settles to embers.
	var tw := create_tween()
	tw.tween_interval(longest + 0.2)
	tw.tween_property(m, "emission_energy_multiplier", 0.7, 1.5)
	return m


## A crack up the column's side, starting at the side facing `angle`, from
## height y0 towards y1. On the 2D sheet x is the distance round the column
## (radius * angle) and y is the height, so "up" is the direction PI / 2.
func _crack_column(angle: float, y0: float, y1: float, glow := 4.0) -> StandardMaterial3D:
	var lines := []
	_grow(lines, Vector2(angle * COLUMN_R, y0), PI / 2.0, y1 - y0, 0.17, 2, 0.0)
	var r := COLUMN_R + 0.02
	var place := func(q: Vector2) -> Vector3:
		var a := q.x / COLUMN_R
		return Vector3(cos(a) * r, q.y, sin(a) * r)
	var normal := func(q: Vector2) -> Vector3:
		var a := q.x / COLUMN_R
		return Vector3(cos(a), 0, sin(a))
	return _lay_cracks(lines, place, normal, glow, _column_cracks)


## A crack across the dial from the column's foot out towards `angle`. The 2D
## sheet is simply the floor seen from above (x, z); cracks stop before the rim.
func _crack_floor(angle: float, reach: float, glow := 4.0) -> void:
	var lines := []
	var start := Vector2(cos(angle), sin(angle)) * (COLUMN_R + 0.8)
	_grow(lines, start, angle, reach - COLUMN_R - 0.8, 0.22, 3, 0.15, DIAL_R - 0.4)
	var place := func(q: Vector2) -> Vector3: return Vector3(q.x, 0.015, q.y)
	var normal := func(_q: Vector2) -> Vector3: return Vector3.UP
	_lay_cracks(lines, place, normal, glow)


## Light up an unused plate a few seconds ahead of the shadow, so there's time
## to ride a lift and get there.
func _pick_target() -> void:
	var lead := deg_to_rad(PHASES[mini(hits, PHASES.size() - 1)].turn) * LEAD_TIME
	var d := shadow_dir()
	var want := atan2(d.y, d.x) + lead
	var best := -1
	var best_gap := INF
	for i in 12:
		if _used[i]:
			continue
		var gap := absf(angle_difference(want, _plate_angle(i)))
		if gap < best_gap:
			best_gap = gap
			best = i
	_target = best
	if best < 0:
		return
	_plates[best].material_override = _lit_mat
	_numerals[best].modulate = Color(1, 0.85, 0.4)
	_beam.visible = true
	_beam.global_position = _plates[best].global_position + Vector3(0, 5.0, 0)
	Sfx.play("checkpoint", -4.0)


## The target plate pulses so it's easy to spot.
func _animate_target() -> void:
	if _target < 0 and _wait_first_target():
		_pick_target()
	if _target >= 0:
		var t := Time.get_ticks_msec() / 1000.0
		_lit_mat.emission_energy_multiplier = 1.5 + 1.2 * sin(t * 6.0)


## The very first plate lights up once the sun has come down from noon.
func _wait_first_target() -> bool:
	return hits == 0 and _sun_height <= SUN_HEIGHT + 0.01 and not _used.has(true) and not is_defeated


## Angle of hour plate i around the dial: XII (i = 0) is straight ahead of the
## entrance (-Z) and the hours go clockwise seen from above, like a real dial.
func _plate_angle(i: int) -> float:
	return -PI / 2.0 + i * TAU / 12.0


# ---------------------------------------------------------------- defeat

## The sun sets: it sinks to the horizon and turns orange, the sky follows.
## Meanwhile the column cracks all over, shakes, and breaks apart into chunks
## that tumble down and crumble away (_crumble). Then the exit rises from the dial.
func _defeat() -> void:
	is_defeated = true
	_target = -1
	_beam.visible = false
	defeated.emit()
	Sfx.play("boss_down")
	_burst(_eye.global_position, 70)
	_sun = Sun.CALM
	# The lifts glide to a stop: no more need to climb.
	var level := owner if owner else get_parent()
	for lift in level.find_children("*", "MovingPlatform", true, false):
		lift.create_tween().tween_property(lift, "speed_scale", 0.0, 2.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)

	# Filmed low across the dial (BossShot), Tick by the entrance, out of the
	# way of the falling stone. The sun is put behind the column at the cut, so
	# it goes down where we're looking.
	var shot := await BossShot.begin(self, Vector3(0, 0.05, 10.0))
	_turn_speed = 0.0
	_sun_angle = -PI / 2.0 - 0.3
	shot.glide(to_global(Vector3(-2.6, 1.2, 12.4)), to_global(Vector3(0, 7.0, 0)),
			to_global(Vector3(-2.2, 1.3, 12.0)), to_global(Vector3(0, 7.5, 0)), 2.4)

	# 1. Sunset: the sun's height, its light and the sky are all tweened together.
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "_sun_height", 6.0, 3.0).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	if _light:
		tw.tween_property(_light, "light_color", Color(1, 0.55, 0.3), 3.0)
		tw.tween_property(_light, "light_energy", _base_energy * 0.8, 3.0)
	if _env:
		var sky := _env.sky.sky_material as ProceduralSkyMaterial
		if sky:
			tw.tween_property(sky, "sky_horizon_color", Color(0.98, 0.58, 0.36), 3.0)
			tw.tween_property(sky, "sky_top_color", Color(0.2, 0.22, 0.48), 3.0)
	tw.tween_property(_eye_mat, "emission_energy_multiplier", 0.0, 2.0)

	# 2. The column cracks all over, glowing hotter and hotter while the ground
	#    shakes harder (one quake per crack, each a bit stronger)...
	var glows: Array[StandardMaterial3D] = []
	for i in 5:
		var a := TAU * i / 5.0 + randf_range(-0.3, 0.3)
		glows.append(_crack_column(a, 0.9, SHAFT_H - randf_range(0.0, 3.0), 3.0))
		quake(0.08 + 0.05 * i, 0.5)
		shot.shake(0.12 + 0.06 * i, 0.5)
		Sfx.play("shake", 0.0)
		await get_tree().create_timer(0.28, false).timeout
	for g_mat in glows:
		create_tween().tween_property(g_mat, "emission_energy_multiplier", 9.0, 0.3)
	await get_tree().create_timer(0.35, false).timeout

	# 3. ...and breaks into pieces that tumble down and crumble away.
	_crumble()
	quake(0.35, 1.4)
	shot.shake(0.6, 1.3)
	shot.glide(to_global(Vector3(11.0, 6.5, 17.0)), to_global(Vector3(0, 4.5, 0)),
			to_global(Vector3(10.0, 5.5, 16.0)), to_global(Vector3(0, 3.0, 0)), 2.2)
	Sfx.play("crumble", 4.0)
	Sfx.play("door", 4.0)
	await get_tree().create_timer(2.2, false).timeout

	#    Nothing stands on the dial any more. Over Tick's shoulder, the first
	#    sunset since the break.
	shot.glide(to_global(Vector3(1.5, 1.7, 12.4)), to_global(Vector3(-2.5, 3.0, -20.0)),
			to_global(Vector3(1.3, 1.6, 12.1)), to_global(Vector3(-2.5, 3.2, -20.0)), 4.0)
	create_tween().tween_property(self, "_sun_height", 2.0, 3.6).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(2.0, false).timeout

	# 4. The exit rises out of the dial in a flash of light.
	var g := get_node_or_null(goal) as Area3D
	if g:
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.8, 0.5)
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
		_burst(g.global_position + Vector3(0, 3.5, 0), 40)
		await rise.finished
		g.set_deferred("monitoring", true)
	await get_tree().create_timer(0.5, false).timeout
	shot.end()
	GameState.show_hint("The sun sets on the Sentinel. The exit is open")
	is_finished = true


## The column breaks apart. Its meshes and collision go, and in their place
## come chunks of stone: rings of wedge-shaped blocks, layer by layer, plus the
## gold cap and the eye. Each chunk is a RigidBody3D, so Godot's physics makes
## it fall, bounce and tumble. They're pushed outwards a little (more the
## higher up they are), shrink away after a few seconds, and are deleted.
##   Chunks sit on physics layer 6 ("debris") and only collide with layer 1
##   (the world): Tick walks through them and they can't block the exit.
func _crumble() -> void:
	for part in _column_parts + _bands:
		(part as Node3D).visible = false
	_eye.visible = false
	for c in _column_cracks:
		c.queue_free()
	_column_body.queue_free()
	var layers := 8
	var per_ring := 5
	var h := SHAFT_H / layers
	var chunks: Array[RigidBody3D] = []
	for L in layers:
		var y := h * (L + 0.5)
		var turn := randf() * TAU
		for i in per_ring:
			var a := turn + TAU * i / per_ring
			var out := Vector3(cos(a), 0, sin(a))
			# A wedge's outer face is about 2 r sin(36 deg) wide; boxes a bit
			# smaller than that leave cracks between them, which looks right.
			var size := Vector3(COLUMN_R * 1.0, h * 0.92, 2.0 * COLUMN_R * sin(PI / per_ring) * 0.85)
			# Chunks at a band's height take the band's look (dark once it was hit).
			var mat: Material = _stone
			for j in BAND_HEIGHTS.size():
				if absf(y - BAND_HEIGHTS[j]) < h * 0.5:
					mat = _bands[j].material_override if _bands[j].material_override else MAT_GOLD
			var c := _chunk(MapProps.box(size, mat), size, out * COLUMN_R * 0.55 + Vector3(0, y, 0), -a)
			c.linear_velocity = out * randf_range(1.0, 2.5) * (0.4 + y / SHAFT_H) + Vector3(0, randf_range(0.0, 2.0), 0)
			chunks.append(c)
	# The cap, and the eye with it.
	var cap := MapProps.cyl(COLUMN_R, COLUMN_H - SHAFT_H, MAT_GOLD, Vector3.ZERO, 0.05, 16)
	var cap_c := _chunk(cap, Vector3(COLUMN_R * 1.4, COLUMN_H - SHAFT_H, COLUMN_R * 1.4), Vector3(0, (COLUMN_H + SHAFT_H) / 2.0, 0), 0.0)
	cap_c.linear_velocity = Vector3(randf_range(-2, 2), 2.0, randf_range(-2, 2))
	chunks.append(cap_c)
	var ring := MapProps.ring(1.3, 0.3, MAT_GOLD)
	ring.rotation.x = PI / 2.0
	var eye_c := _chunk(ring, Vector3(2.6, 2.6, 0.6), _eye.position, _eye.rotation.y)
	eye_c.linear_velocity = Vector3(randf_range(-3, 3), 3.0, randf_range(-3, 3))
	chunks.append(eye_c)
	for c in chunks:
		c.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
	# A cloud of dust and sparks where the column stood.
	_dust(Vector3(0, SHAFT_H * 0.5, 0))
	_burst(to_global(Vector3(0, SHAFT_H * 0.6, 0)), 80)
	# Crumble away: each chunk shrinks to nothing at a slightly different moment.
	for c in chunks:
		var tw := c.create_tween()
		tw.tween_interval(randf_range(2.4, 3.4))
		tw.tween_property(c.get_child(0), "scale", Vector3.ONE * 0.01, 0.8).set_ease(Tween.EASE_IN)
		tw.tween_callback(c.queue_free)


## One falling chunk: a RigidBody3D holding `mesh`, with a box collision shape of
## `size`, at `pos` (relative to this node), turned `yaw` around Y.
func _chunk(mesh: MeshInstance3D, size: Vector3, pos: Vector3, yaw: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 32        # layer 6, "debris"
	body.collision_mask = 1          # lands on the world, ignores the player
	body.mass = 2.0
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.position = pos
	body.rotation.y = yaw
	return body


## A puff of pale dust: slow, big, soft particles that drift down.
func _dust(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	var quad := SphereMesh.new()
	quad.radius = 0.6
	quad.height = 1.2
	quad.radial_segments = 6
	quad.rings = 3
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.85, 0.78, 0.66, 0.35)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = m
	p.mesh = quad
	p.amount = 40
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(COLUMN_R, SHAFT_H * 0.5, COLUMN_R)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -1.5, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.2
	add_child(p)
	p.position = pos
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)


## A one-shot shower of little glowing sparks.
func _burst(pos: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.12
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.8, 0.4)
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
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- building

## The level's sun and sky. The environment is duplicated first: it's a shared
## file (every High Noon level uses it), and the sunset must only change this level.
func _take_over_sky() -> void:
	var level := owner if owner else get_parent()
	for n in level.find_children("*", "DirectionalLight3D", true, false):
		_light = n
		break
	if _light:
		_base_energy = _light.light_energy
		_base_color = _light.light_color
		_light.shadow_enabled = true
	for n in level.find_children("*", "WorldEnvironment", true, false):
		var we := n as WorldEnvironment
		_env = we.environment.duplicate(true)
		# Less light bounced in from the sky = a darker, clearer shadow to hide in.
		_env.ambient_light_energy = 0.45
		we.environment = _env
		break


## Only the column may cast a shadow on the dial. With a low sun, the 4 m rim
## and the lifts would throw big shadows of their own, which look exactly like
## a safe place but aren't (in_shadow only knows about the column). So the rim,
## the dial and the lifts are made not to cast shadows. Called deferred: the
## lifts are the level's own nodes and must be ready first.
func _only_column_shadow() -> void:
	var level := owner if owner else get_parent()
	var lifts := level.find_children("*", "MovingPlatform", true, false)
	for root in [self] + lifts:
		for g in root.find_children("*", "GeometryInstance3D", true, false):
			if not _column_parts.has(g):
				(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The dial: a round stone floor with hour lines, on a wide base that goes
## down into the haze.
func _build_dial() -> void:
	var stone := MapProps.mat(Color(0.86, 0.8, 0.68), 0.0, 0.0, 0.85)
	var dark := MapProps.mat(Color(0.5, 0.42, 0.32), 0.0, 0.0, 0.9)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = DIAL_R + 0.2         # tucked under the rim, so there's no gap at its foot
	cyl.height = 1.0
	shape.shape = cyl
	shape.position.y = -0.5
	floor_body.add_child(shape)
	floor_body.add_child(MapProps.cyl(DIAL_R + 0.2, 1.0, stone, Vector3(0, -0.5, 0), -1.0, 64))
	add_child(floor_body)
	# The base under it all (just to look at: you can't get there).
	add_child(MapProps.cyl(RIM_OUT + 0.5, 40.0, dark, Vector3(0, -21.0, 0), RIM_OUT - 3.0, 48))
	# Hour lines from the column to the rim, and a ring where they end.
	for i in 12:
		var a := _plate_angle(i)
		var line := MapProps.box(Vector3(DIAL_R - 3.4, 0.02, 0.14), dark)
		line.position = Vector3(cos(a), 0, sin(a)) * (3.0 + (DIAL_R - 3.4) / 2.0) + Vector3(0, 0.01, 0)
		line.rotation.y = -a
		add_child(line)
	var ring := MapProps.ring(DIAL_R - 0.6, 0.12, dark, Vector3(0, 0.0, 0))
	ring.scale.y = 0.15
	add_child(ring)


## The rim: a ring of stone blocks, 4 m high, with the 12 hour plates on top,
## a numeral on its inner face for each, a low parapet on the outer edge and an
## invisible wall (layer 5, only the player bumps into it) so you can't fall off.
func _build_rim() -> void:
	var stone_a := MapProps.mat(Color(0.8, 0.72, 0.58), 0.0, 0.0, 0.85)
	var stone_b := MapProps.mat(Color(0.74, 0.66, 0.53), 0.0, 0.0, 0.85)
	var width := RIM_OUT - DIAL_R
	var mid := (RIM_OUT + DIAL_R) / 2.0
	var length := TAU * RIM_OUT / RIM_BLOCKS + 0.05     # long enough to close the gaps
	for i in RIM_BLOCKS:
		var a := TAU * (i + 0.5) / RIM_BLOCKS
		var dir := Vector3(cos(a), 0, sin(a))
		var body := StaticBody3D.new()
		body.position = dir * mid + Vector3(0, (RIM_TOP - 1.0) / 2.0, 0)
		body.rotation.y = -a              # the block's X axis points out from the centre
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(width, RIM_TOP + 1.0, length)
		shape.shape = b
		body.add_child(shape)
		body.add_child(MapProps.box(b.size, stone_a if i % 2 == 0 else stone_b))
		# Parapet on the outer edge, and the invisible wall above it.
		body.add_child(MapProps.box(Vector3(0.4, 0.7, length), stone_b, Vector3(width / 2.0 - 0.2, (RIM_TOP + 1.0) / 2.0 + 0.35, 0)))
		add_child(body)
		var wall := StaticBody3D.new()
		wall.collision_layer = 16          # layer 5, "player_barrier"
		wall.collision_mask = 0
		wall.position = dir * (RIM_OUT - 0.2) + Vector3(0, RIM_TOP + 3.0, 0)
		wall.rotation.y = -a
		var ws := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(0.4, 6.0, length)
		ws.shape = wb
		wall.add_child(ws)
		add_child(wall)

	_plate_mat = MapProps.mat(Color(0.85, 0.68, 0.32), 0.0, 0.6, 0.4)
	_lit_mat = MapProps.mat(Color(1, 0.8, 0.35), 1.5, 0.6, 0.3)
	_spent_mat = MapProps.mat(Color(0.3, 0.26, 0.22), 0.0, 0.2, 0.8)
	const ROMAN := ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
	for i in 12:
		var a := _plate_angle(i)
		var dir := Vector3(cos(a), 0, sin(a))
		var plate := MapProps.cyl(PLATE_SIZE, 0.06, _plate_mat, dir * PLATE_R + Vector3(0, RIM_TOP + 0.02, 0), -1.0, 24)
		add_child(plate)
		_plates.append(plate)
		var num := Label3D.new()
		num.text = ROMAN[i]
		num.font_size = 110
		num.outline_size = 0
		num.pixel_size = 0.012
		num.modulate = Color(0.35, 0.27, 0.18)
		num.shaded = true
		add_child(num)
		num.position = dir * (DIAL_R - 0.03) + Vector3(0, RIM_TOP * 0.55, 0)
		# A Label3D is read from its +Z side, so +Z must face the centre.
		num.basis = Basis.looking_at(dir, Vector3.UP)
		_numerals.append(num)

	# The beam of light over the target plate.
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(1, 0.82, 0.4, 0.32)
	_beam = MapProps.cyl(PLATE_SIZE * 0.9, 10.0, beam_mat, Vector3.ZERO, -1.0, 24)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)


## The Sentinel itself: a stone column with three gold bands (its health), a
## pointed gold cap, and on top a gold ring with a glowing core, its eye,
## which always faces the sun and blazes when a flare is coming.
func _build_column() -> void:
	var stone := MapProps.mat(Color(0.78, 0.7, 0.56), 0.0, 0.0, 0.8)
	_stone = stone
	var body := StaticBody3D.new()
	_column_body = body
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = COLUMN_R
	cyl.height = SHAFT_H
	shape.shape = cyl
	shape.position.y = SHAFT_H / 2.0
	body.add_child(shape)
	add_child(body)
	# A stepped plinth, the shaft and the cap.
	add_child(MapProps.cyl(COLUMN_R + 0.7, 0.5, stone, Vector3(0, 0.25, 0), -1.0, 32))
	add_child(MapProps.cyl(COLUMN_R + 0.35, 0.5, stone, Vector3(0, 0.75, 0), -1.0, 32))
	# The shaft is a plain cylinder, not tapered: in_shadow() relies on that.
	var shaft := MapProps.cyl(COLUMN_R, SHAFT_H, stone, Vector3(0, SHAFT_H / 2.0, 0), -1.0, 32)
	var cap := MapProps.cyl(COLUMN_R, COLUMN_H - SHAFT_H, MAT_GOLD, Vector3(0, (COLUMN_H + SHAFT_H) / 2.0, 0), 0.05, 32)
	for part in [shaft, cap]:
		add_child(part)
		_column_parts.append(part)
	for y in BAND_HEIGHTS:
		var band := MapProps.cyl(COLUMN_R + 0.08, 0.5, MAT_GOLD, Vector3(0, y, 0), -1.0, 32)
		add_child(band)
		_bands.append(band)
	# The eye: a ring standing on edge over the cap, turned towards the sun.
	_eye = Node3D.new()
	_eye.position = Vector3(0, COLUMN_H + 1.4, 0)
	add_child(_eye)
	var ring := MapProps.ring(1.3, 0.3, MAT_GOLD)
	ring.rotation.x = PI / 2.0
	_eye.add_child(ring)
	_eye_mat = MapProps.mat(Color(1, 0.75, 0.35), 0.6)
	_eye_core = MapProps.ball(0.75, _eye_mat)
	_eye.add_child(_eye_core)
	_eye.add_child(MapProps.box(Vector3(0.3, 1.0, 0.3), MAT_GOLD, Vector3(0, -1.2, 0)))
