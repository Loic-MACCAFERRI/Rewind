class_name MapWorld
extends Node3D
## The 3D part of the world map: one floating island per world, a spot (pad)
## for every level, little tile paths between them, bridges of stepping stones
## between islands, decorations, the camera, the light and the sky.
##
## Everything is built in code in _ready(), from the level list in GameState,
## so adding a level or a world adds a pad or an island by itself.
##
## Layout: island w sits at x = w * SPACING. Each island's pads are listed in
## PADS (in metres, relative to the island centre, on the ground plane).
## The camera looks at the islands from +Z, so tall decorations go at the back
## (negative z) where they never hide a pad.

const SPACING := 46.0      ## distance between island centres
const BRIDGE_DROP := 9.0   ## how far below its place a bridge's stone waits (see play_bridge)
const PAD_Y := 0.16        ## height Tick stands at on a pad / tile

## Pad spots per world (x, z), left to right. A world with more levels than
## listed here gets extra spots in a zig-zag (see _layout). A boss level always
## goes on BOSS_SPOT, at the back right of its island, after the 5th pad.
const PADS := [
	[Vector2(-13, 2.5), Vector2(-7.5, -2.5), Vector2(-1.5, 2.0), Vector2(5, -2.5), Vector2(12, 1.0)],
	[Vector2(-12.5, 0.5), Vector2(-7, -3.5), Vector2(-0.5, 0.0), Vector2(5.5, 3.0), Vector2(12, -1.0)],
	[Vector2(-13, 1.5), Vector2(-7.5, 3.5), Vector2(-1.5, -0.5), Vector2(4.5, -3.5), Vector2(12, 0.5)],
	[Vector2(-13, -1.0), Vector2(-7.5, 3.0), Vector2(-1.5, -1.5), Vector2(4.5, 2.5), Vector2(12, -0.5)],
	[Vector2(-12.5, 2.0), Vector2(-6.5, -2.5), Vector2(-0.5, 2.5), Vector2(5.5, -2.0), Vector2(12, 1.5)],
	[Vector2(-13, 0.0), Vector2(-7, 3.5), Vector2(-1, 0.5), Vector2(5, -3.0), Vector2(12, 0.5)],
	[],   # the Great Clock: only its boss (on BOSS_SPOT)
]

## Each world's look on the map. Sky and fog come from the world's own
## Environment file (the one its levels use), sun values match tools/levelgen.py.
## "night" (0..1) brings out the stars and hides the clouds.
const THEMES := [
	{   # First Light: cool blue dusk, the slate grid of the first levels
		"env": "res://environment/default_env.tres",
		"sun": Color(1, 0.95, 0.88), "energy": 1.2, "pitch": -55.0,
		"ground": Color(0.34, 0.38, 0.47), "line": Color(0.46, 0.51, 0.62),
		"under": Color(0.2, 0.23, 0.31), "path": Color(0.62, 0.68, 0.8), "night": 0.0,
	},
	{   # High Noon: warm sandstone under a high sun
		"env": "res://environment/world_2_env.tres",
		"sun": Color(1, 0.92, 0.78), "energy": 1.6, "pitch": -72.0,
		"ground": Color(0.5, 0.41, 0.31), "line": Color(0.58, 0.48, 0.37),
		"under": Color(0.36, 0.28, 0.22), "path": Color(0.92, 0.86, 0.74), "night": 0.0,
	},
	{   # Midnight: dark violet stone in moonlight
		"env": "res://environment/world_3_env.tres",
		"sun": Color(0.62, 0.7, 1), "energy": 0.75, "pitch": -40.0,
		"ground": Color(0.19, 0.19, 0.23), "line": Color(0.26, 0.25, 0.33),
		"under": Color(0.12, 0.11, 0.18), "path": Color(0.56, 0.52, 0.74), "night": 1.0,
	},
	{   # Clockwork: dark copper plates in a smoky orange evening
		"env": "res://environment/world_4_env.tres",
		"sun": Color(1, 0.72, 0.48), "energy": 1.15, "pitch": -30.0,
		"ground": Color(0.3, 0.23, 0.2), "line": Color(0.4, 0.3, 0.25),
		"under": Color(0.17, 0.12, 0.1), "path": Color(0.95, 0.7, 0.55), "night": 0.0,
	},
	{   # Skyward: pale stone high in a clear mint sky
		"env": "res://environment/world_5_env.tres",
		"sun": Color(1, 0.97, 0.9), "energy": 1.4, "pitch": -60.0,
		"ground": Color(0.42, 0.5, 0.52), "line": Color(0.5, 0.58, 0.6),
		"under": Color(0.36, 0.43, 0.46), "path": Color(0.95, 1.0, 0.97), "night": 0.0,
	},
	{   # Eclipse: dark red rock under a black sun
		"env": "res://environment/world_6_env.tres",
		"sun": Color(1, 0.55, 0.5), "energy": 0.7, "pitch": -35.0,
		"ground": Color(0.2, 0.15, 0.17), "line": Color(0.29, 0.2, 0.23),
		"under": Color(0.1, 0.07, 0.09), "path": Color(0.85, 0.55, 0.62), "night": 1.0,
	},
	{   # The Great Clock: cream and brass, the moment before dawn
		"env": "res://environment/world_7_env.tres",
		"sun": Color(1, 0.72, 0.55), "energy": 1.0, "pitch": -18.0,
		"ground": Color(0.6, 0.54, 0.46), "line": Color(0.7, 0.6, 0.44),
		"under": Color(0.28, 0.26, 0.34), "path": Color(1.0, 0.86, 0.6), "night": 0.4,
	},
]

const BOSS_SPOT := Vector2(15.5, -5.0)

const CAM_OFFSET := Vector3(0, 16.0, 19.5)   ## camera position relative to what it looks at

var camera: Camera3D

var _pads: Array[Vector3] = []                   ## level index -> pad centre
var _routes: Array[PackedVector3Array] = []      ## p -> path from the p-th level (in play order) to the next
var _cursor: Node3D
var _cursor_ring: MeshInstance3D
var _focus := Vector3.ZERO
var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _looks: Array[Dictionary] = []              ## per world: sky colours etc. to blend between
var _t := 0.0
var _star_mats: Array[StandardMaterial3D] = []   ## faded in only at night
var _cloud_mats: Array[StandardMaterial3D] = []  ## faded out at night

## A level that has just been unlocked (set before this node enters the tree,
## -1 = none). It's built LOCKED, path and all, so play_unlock() can open it
## in front of you. These keep the parts the animation changes:
var pending_unlock := -1
var _unlock_tiles: Array = []      ## [material, open colour, open glow], from the old pad to the new
var _unlock_stones: Array[Node3D] = []   ## the bridge's stones, below the clouds until play_bridge
var _unlock_lock: Node3D           ## the padlock on the new pad
var _unlock_top: StandardMaterial3D  ## the new pad's top disc
var _unlock_label: Label3D         ## its "1-3" painted on the ground


func _ready() -> void:
	_build_light()
	for i in GameState.LEVELS.size():
		_pads.append(_layout(i))
	# The last world (the Great Clock) is a secret until it opens: no island,
	# no bridge, no pad (see GameState.visible_worlds).
	var shown := GameState.visible_worlds()
	for w in shown:
		_build_island(w)
	for p in GameState.play_order.size() - 1:
		if GameState.world_of(GameState.play_order[p + 1]) < shown:
			_build_route(p)
	for i in GameState.LEVELS.size():
		if GameState.world_of(i) < shown:
			_build_pad(i)
	_build_cursor()

	camera = Camera3D.new()
	camera.fov = 40.0
	camera.far = 400.0
	add_child(camera)
	camera.make_current()


# ------------------------------------------------------------- public

func pad_position(i: int) -> Vector3:
	return _pads[i]


func world_center(w: int) -> Vector3:
	return Vector3(w * SPACING, 0, 0)


## The path Tick walks from pad `from` to the neighbouring pad `to` (the level
## just before or after it in play order).
func route(from: int, to: int) -> PackedVector3Array:
	var pf := GameState.position_of(from)
	var pt := GameState.position_of(to)
	if pt == pf + 1:
		return _routes[pf]
	var r := _routes[pt].duplicate()
	r.reverse()
	return r


## The unlock animation for `pending_unlock`, about 1.6 s (await it):
##   1. the path lights up, tile after tile, from the level you just beat
##      towards the new one, each tile flashing a little brighter first;
##   2. the padlock shakes, then jumps up spinning and shrinks away;
##   3. the pad's top turns from dark to pale with a flash, a ring of light
##      spreads out from it and its number on the ground lights up.
## Everything it changes was kept while building (see pending_unlock), so
## it's only tweens of colours, positions and scales.
## (After a boss, WorldMap calls play_bridge first.)
func play_unlock() -> void:
	if pending_unlock < 0:
		return
	var tw := create_tween().set_parallel(true)
	var step := clampf(0.7 / maxf(_unlock_tiles.size(), 1.0), 0.02, 0.06)
	for k in _unlock_tiles.size():
		var m: StandardMaterial3D = _unlock_tiles[k][0]
		var col: Color = _unlock_tiles[k][1]
		var glow: float = _unlock_tiles[k][2]
		tw.tween_property(m, "albedo_color", col, 0.2).set_delay(k * step)
		tw.tween_property(m, "emission_energy_multiplier", 1.2, 0.1).set_delay(k * step)
		tw.tween_property(m, "emission_energy_multiplier", glow, 0.3).set_delay(k * step + 0.1)
	Sfx.play("click", -8.0, 0.0)
	await get_tree().create_timer(_unlock_tiles.size() * step + 0.1).timeout
	if _unlock_lock:
		# Shake...
		var shake := create_tween()
		for a in [0.35, -0.35, 0.25, -0.2, 0.0]:
			shake.tween_property(_unlock_lock, "rotation:z", a, 0.05)
		Sfx.play("click", -4.0, 0.0)
		await shake.finished
		# ...and off it pops.
		var pop := create_tween().set_parallel(true)
		pop.tween_property(_unlock_lock, "position:y", 2.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pop.tween_property(_unlock_lock, "rotation:y", TAU * 1.5, 0.45)
		pop.tween_property(_unlock_lock, "scale", Vector3.ONE * 0.01, 0.2).set_delay(0.3)
		pop.chain().tween_callback(_unlock_lock.queue_free)
		Sfx.play("checkpoint", -4.0)
	var lit := create_tween().set_parallel(true)
	if _unlock_top:
		lit.tween_property(_unlock_top, "albedo_color", Color(0.86, 0.9, 1.0), 0.3)
		lit.tween_property(_unlock_top, "emission_energy_multiplier", 2.5, 0.15)
		lit.tween_property(_unlock_top, "emission_energy_multiplier", 0.25, 0.5).set_delay(0.15)
	if _unlock_label:
		lit.tween_property(_unlock_label, "modulate", UIStyle.TEXT, 0.4)
	_ripple(_pads[pending_unlock], GameState.WORLDS[GameState.world_of(pending_unlock)].accent)
	await get_tree().create_timer(0.6).timeout
	pending_unlock = -1


## True if the level being unlocked is on a new island: its bridge has to rise.
func has_new_bridge() -> bool:
	return not _unlock_stones.is_empty()


## A boss is beaten and its hour moves again, so the way to the next island
## grows back: the stones come up out of the clouds one after the other, and
## light up as they arrive. Takes `time` seconds.
func play_bridge(time: float) -> void:
	var step := time / _unlock_stones.size()
	for k in _unlock_stones.size():
		var stone := _unlock_stones[k]
		stone.visible = true
		var up := create_tween()
		up.tween_property(stone, "position:y", 0.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var m: StandardMaterial3D = _unlock_tiles[k][0]
		var lit := create_tween()
		lit.tween_property(m, "emission_energy_multiplier", 1.6, 0.3)
		lit.parallel().tween_property(m, "albedo_color", _unlock_tiles[k][1], 0.3)
		lit.tween_property(m, "emission_energy_multiplier", _unlock_tiles[k][2], 0.8)
		if k % 2 == 0:
			Sfx.play("tick", -8.0, 0.0)
		await get_tree().create_timer(step).timeout
	await get_tree().create_timer(0.6).timeout
	_unlock_stones.clear()
	_unlock_tiles.clear()                 # already lit: play_unlock only opens the padlock


## A flat ring of light spreading out from `at` and fading.
func _ripple(at: Vector3, color: Color) -> void:
	var m := MapProps.mat(color, 3.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := MapProps.ring(1.0, 0.06, m, at + Vector3(0, 0.08, 0))
	add_child(ring)                    # (a TorusMesh already lies flat)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 3.2, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.7)
	tw.chain().tween_callback(ring.queue_free)


## Put the glowing ring on pad i, in the colour of its world.
func select(i: int) -> void:
	_cursor.position = _pads[i] + Vector3(0, 0.2, 0)
	var accent: Color = GameState.WORLDS[GameState.world_of(i)].accent
	(_cursor_ring.material_override as StandardMaterial3D).albedo_color = accent
	(_cursor_ring.material_override as StandardMaterial3D).emission = accent
	(_cursor.get_child(1) as OmniLight3D).light_color = accent
	_cursor.scale = Vector3.ONE * 0.6


## Move the camera towards `target` (Tick's position). `rate` is how quickly it
## catches up: high while walking, lower for a long glide to another island.
## `snap` jumps straight there (when the map opens).
func follow(target: Vector3, delta: float, rate := 5.0, snap := false) -> void:
	# Look a little ahead of Tick on the z axis, so the whole island stays in view.
	# Aim a bit in front of Tick, so he sits above the middle of the screen,
	# clear of the info panel.
	var goal := Vector3(target.x, 0.0, target.z * 0.35 + 1.5)
	_focus = goal if snap else _focus.lerp(goal, 1.0 - exp(-rate * delta))
	camera.position = _focus + CAM_OFFSET
	camera.look_at(_focus)
	_blend_sky(_focus.x / SPACING)


func _process(delta: float) -> void:
	_t += delta
	# The selection ring grows back to full size, turns and breathes.
	_cursor.scale = _cursor.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
	_cursor.rotate_y(delta * 0.8)
	_cursor_ring.position.y = sin(_t * 3.0) * 0.05


# ------------------------------------------------------------- layout

func _layout(i: int) -> Vector3:
	var w := GameState.world_of(i)
	var n := GameState.number_in_world(i) - 1
	var spots: Array = PADS[w % PADS.size()]
	var p: Vector2
	if GameState.is_boss(i):
		p = BOSS_SPOT
	elif n < spots.size():
		p = spots[n]
	else:
		p = Vector2(-13.0 + n * 6.0, 2.5 if n % 2 == 0 else -2.5)
	return world_center(w) + Vector3(p.x, PAD_Y, p.y)


func _theme(w: int) -> Dictionary:
	return THEMES[w % THEMES.size()]


## A gentle curve from a to b: a quadratic Bézier whose middle point is pushed
## sideways by `bend` metres. Returns points about every half metre.
static func _curve(a: Vector3, b: Vector3, bend: float) -> PackedVector3Array:
	var d := b - a
	var side := Vector3(-d.z, 0, d.x).normalized()
	var c := (a + b) * 0.5 + side * bend
	var n := maxi(2, int(d.length() / 0.5))
	var out := PackedVector3Array()
	for k in n + 1:
		var t := float(k) / n
		out.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	return out


# ------------------------------------------------------------- light and sky

func _build_light() -> void:
	# Read the sky colours of every world from its real Environment, so the map
	# always matches the levels. Below the horizon we paint sky instead of the
	# levels' dark "ground", so the islands seem to float in open air.
	for w in GameState.WORLDS.size():
		var th := _theme(w)
		var env: Environment = load(th.env)
		var sky: ProceduralSkyMaterial = env.sky.sky_material
		_looks.append({
			"top": sky.sky_top_color, "horizon": sky.sky_horizon_color,
			"bottom": sky.sky_top_color.lerp(sky.sky_horizon_color, 0.45),
			"fog": env.fog_light_color, "ambient": env.ambient_light_energy,
			"sun": th.sun, "energy": th.energy, "pitch": th.pitch, "night": th.night,
		})
	_env = (load(_theme(0).env) as Environment).duplicate(true)
	_sky = _env.sky.sky_material
	_env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 80.0
	_sun.rotation_degrees = Vector3(-55, -35, 0)
	add_child(_sun)


## f is a position in "worlds" (0 = over island 1, 1.5 = halfway from island 2
## to island 3). Mix the two nearest worlds' looks, so walking across a bridge
## slowly turns dusk into noon, then noon into night.
func _blend_sky(f: float) -> void:
	f = clampf(f, 0.0, _looks.size() - 1.0)
	var a: Dictionary = _looks[int(f)]
	var b: Dictionary = _looks[mini(int(f) + 1, _looks.size() - 1)]
	var t := smoothstep(0.25, 0.75, f - int(f))   # stay put near islands, change over the bridge
	_sky.sky_top_color = (a.top as Color).lerp(b.top, t)
	_sky.sky_horizon_color = (a.horizon as Color).lerp(b.horizon, t)
	_sky.ground_horizon_color = _sky.sky_horizon_color
	_sky.ground_bottom_color = (a.bottom as Color).lerp(b.bottom, t)
	_env.fog_light_color = (a.fog as Color).lerp(b.fog, t)
	_env.ambient_light_energy = lerpf(a.ambient, b.ambient, t)
	_sun.light_color = (a.sun as Color).lerp(b.sun, t)
	_sun.light_energy = lerpf(a.energy, b.energy, t)
	_sun.rotation_degrees.x = lerpf(a.pitch, b.pitch, t)
	# Stars come out over the night islands, clouds only show in daylight.
	var night := lerpf(a.night, b.night, t)
	for m in _star_mats:
		m.albedo_color.a = night
	for m in _cloud_mats:
		m.albedo_color.a = 1.0 - night


# ------------------------------------------------------------- islands

func _build_island(w: int) -> void:
	var th := _theme(w)
	var c := world_center(w)
	var top := MapProps.grid_mat(th.ground, th.line)
	var under := MapProps.grid_mat(th.under, (th.under as Color).lightened(0.12))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + w   # same "random" shape every time the map opens

	var root := Node3D.new()
	root.name = "Island%d" % (w + 1)
	root.position = c
	add_child(root)

	# The flat top, then a few blocks poking out of its edges so the outline
	# isn't a plain rectangle.
	root.add_child(MapProps.box(Vector3(34, 1.6, 17), top, Vector3(0, -0.8, -1.5)))
	for k in 10:
		var size := Vector3(rng.randf_range(3, 7), rng.randf_range(1.2, 2.2), rng.randf_range(2.5, 4.5))
		var along := rng.randf_range(-15, 15)
		var pos := Vector3(along, -size.y / 2 - rng.randf_range(0.0, 0.35), -10.0 if k % 2 == 0 else 7.0)
		if k >= 8:   # the two short ends
			pos = Vector3(-17.0 if k == 8 else 17.0, -size.y / 2 - 0.2, rng.randf_range(-8, -5))   # behind the bridges
		root.add_child(MapProps.box(size, top, pos))
	# The rocky underside: blocks that shrink as they go down, like an upside-
	# down step pyramid.
	var layers := [Vector3(30, 2.6, 14), Vector3(22, 3.0, 10), Vector3(13, 3.2, 6.5), Vector3(5, 3.4, 3)]
	var y := -1.6
	for size: Vector3 in layers:
		var off := Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-1.5, 1.0))
		root.add_child(MapProps.box(size, under, off + Vector3(0, y - size.y / 2, -1.5)))
		y -= size.y
	# Small rocks floating around the island.
	for k in 5:
		var rock := MapProps.motion(Vector3.UP, rng.randf_range(-0.3, 0.3), rng.randf_range(0.2, 0.4), rng.randf_range(0.6, 1.0))
		var s := rng.randf_range(0.7, 1.6)
		rock.add_child(MapProps.box(Vector3(s, s * 0.8, s), under))
		rock.add_child(MapProps.box(Vector3(s * 0.9, 0.12, s * 0.9), top, Vector3(0, s * 0.4 + 0.06, 0)))
		var side := -1.0 if k % 2 == 0 else 1.0
		rock.position = Vector3(side * rng.randf_range(18.5, 21), rng.randf_range(-4, -1), rng.randf_range(-9, 8))
		root.add_child(rock)

	match w % THEMES.size():
		0: _decor_first_light(root, th)
		1: _decor_high_noon(root, th)
		2: _decor_midnight(root, th)
		3: _decor_clockwork(root, th)
		4: _decor_skyward(root, th)
		5: _decor_eclipse(root, th)
		6: _decor_great_clock(root, th)


## Clouds drifting below and beside an island (hidden on night islands).
func _clouds(root: Node3D, seed_value: int, count: int, color := Color.WHITE) -> void:
	var cloud_mat := MapProps.mat(color, 0.15, 0.0, 1.0)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloud_mats.append(cloud_mat)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for k in count:
		var cloud := MapProps.motion(Vector3.ZERO, 0.0, 0.25, rng.randf_range(0.3, 0.6))
		for b in 4:
			var r := rng.randf_range(1.2, 2.2)
			cloud.add_child(MapProps.ball(r, cloud_mat, Vector3(b * 1.6 - 2.4, rng.randf_range(-0.3, 0.3), rng.randf_range(-0.6, 0.6))))
		var side := -1.0 if k % 2 == 0 else 1.0
		cloud.position = Vector3(side * rng.randf_range(12, 24), rng.randf_range(-11, -5), rng.randf_range(-14, 8))
		cloud.scale = Vector3(1, 0.55, 1)
		root.add_child(cloud)


## Stars below and behind an island (shown on night islands).
func _stars(root: Node3D, color: Color, seed_value: int) -> void:
	var st := MapProps.stars(320, AABB(Vector3(-40, -40, -70), Vector3(80, 34, 80)), color, seed_value)
	var m: StandardMaterial3D = (st.multimesh.mesh as PrimitiveMesh).material
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_mats.append(m)
	root.add_child(st)


func _decor_first_light(root: Node3D, th: Dictionary) -> void:
	var stone := MapProps.grid_mat((th.under as Color).lightened(0.15), (th.under as Color).lightened(0.25))
	var metal := MapProps.mat(Color(0.55, 0.58, 0.64), 0.0, 0.7, 0.35)
	var dark := MapProps.mat(Color(0.12, 0.14, 0.2), 0.0, 0.4, 0.5)
	var face := MapProps.mat(Color(0.86, 0.9, 0.98), 0.25)
	var cyan: Color = GameState.WORLDS[0].accent
	# The clock tower in the middle, and the gears that drive it.
	var tower := MapProps.tower(2.6, 7.0, stone, dark, face, metal)
	tower.position = Vector3(-2, 0, -8.2)
	root.add_child(tower)
	var big := MapProps.gear(2.2, 12, 0.5, metal, 0.35)
	big.position = Vector3(7.5, 1.2, -8.5)
	root.add_child(big)
	var small := MapProps.gear(1.2, 8, 0.5, MapProps.mat(Color(0.8, 0.66, 0.36), 0.0, 0.6, 0.4), -0.65)
	small.position = Vector3(10.9, 0.9, -8.3)
	root.add_child(small)
	# Lamps along the edge, in the world's colour.
	for p in [Vector3(-15, 0, 4.5), Vector3(-4.5, 0, 5.2), Vector3(8.5, 0, 4.6)]:
		var l := MapProps.lamp(2.2, dark, cyan)
		l.position = p
		root.add_child(l)
	# A few crates of the levels' blocks.
	for p in [Vector3(-13.5, 0.5, -7), Vector3(-12.3, 0.5, -8.2), Vector3(-12.9, 1.5, -7.6), Vector3(14, 0.5, 4.8)]:
		root.add_child(MapProps.box(Vector3.ONE, stone, p))


func _decor_high_noon(root: Node3D, th: Dictionary) -> void:
	var stone := MapProps.grid_mat((th.ground as Color).lightened(0.12), (th.line as Color).lightened(0.12))
	var gold := MapProps.mat(Color(1, 0.72, 0.12), 0.5, 0.3, 0.35)
	var face := MapProps.mat(Color(1, 0.97, 0.9), 0.2)
	var roof := MapProps.mat(Color(0.76, 0.36, 0.22), 0.0, 0.0, 0.7)
	var glass := MapProps.mat(Color(0.8, 0.92, 1, 0.35))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var sand := MapProps.mat(Color(0.95, 0.78, 0.45))
	# The sundial: the centrepiece of this island.
	var dial := MapProps.sundial(3.2, stone, gold)
	dial.position = Vector3(-0.5, 0, -7.2)
	root.add_child(dial)
	var tower := MapProps.tower(2.4, 6.0, stone, roof, face, gold)
	tower.position = Vector3(9, 0, -8.2)
	root.add_child(tower)
	# Pillars with golden caps.
	for p in [Vector3(-10, 0, -7.5), Vector3(-7, 0, -8.6), Vector3(12.8, 0, -9.3), Vector3(-15, 0, -3)]:   # not on BOSS_SPOT
		var h := 2.0 + absf(p.x) * 0.12
		root.add_child(MapProps.box(Vector3(0.9, h, 0.9), stone, p + Vector3(0, h / 2, 0)))
		root.add_child(MapProps.box(Vector3(1.1, 0.3, 1.1), gold, p + Vector3(0, h + 0.15, 0)))
	for p in [Vector3(-14.5, 0, 4.8), Vector3(15, 0, 4.2)]:
		var hg := MapProps.hourglass(1.8, gold, glass, sand)
		hg.position = p
		root.add_child(hg)
	_clouds(root, 77, 7)


func _decor_midnight(root: Node3D, th: Dictionary) -> void:
	var stone := MapProps.grid_mat((th.under as Color).lightened(0.12), (th.under as Color).lightened(0.22))
	var metal := MapProps.mat(Color(0.5, 0.5, 0.62), 0.0, 0.7, 0.35)
	var face := MapProps.mat(Color(0.8, 0.78, 1), 0.6)
	var violet: Color = GameState.WORLDS[2].accent
	# A crooked clock tower that has seen better days.
	var tower := MapProps.tower(2.6, 7.5, stone, MapProps.mat(Color(0.1, 0.08, 0.16)), face, metal)
	tower.position = Vector3(-4, 0, -8.2)
	tower.rotation.z = 0.08
	root.add_child(tower)
	# The moon, far behind the island, and stars below and behind it.
	var m := MapProps.moon(6.0)
	m.position = Vector3(16, -10, -46)
	root.add_child(m)
	_stars(root, Color(0.85, 0.85, 1), 3)
	# Crystals (glowing, slightly see-through) and lanterns. None near
	# BOSS_SPOT (15.5, -5): the Night Warden's pad is there.
	var crystal := MapProps.mat(violet, 1.2, 0.0, 0.2)
	for p in [Vector3(8, 0, -8), Vector3(9.3, 0, -7.2), Vector3(10.6, 0, -8.6), Vector3(-12, 0, -7.5)]:
		var c := MapProps.cyl(0.35, 1.6 + fmod(p.x * 7.3, 1.2), crystal, Vector3.ZERO, 0.0, 5)
		c.position = p + Vector3(0, c.mesh.get("height") / 2.0, 0)
		c.rotation = Vector3(0.15 * signf(p.x), p.x, -0.12)
		root.add_child(c)
	for p in [Vector3(-14.5, 0, 4.6), Vector3(1.5, 0, 5.2), Vector3(15, 0, 4)]:
		var l := MapProps.lamp(2.0, MapProps.mat(Color(0.1, 0.09, 0.16)), violet)
		l.position = p
		root.add_child(l)
	var g := MapProps.gear(1.6, 10, 0.4, metal, 0.25)
	var bob := MapProps.motion(Vector3.ZERO, 0.0, 0.3, 0.7)
	bob.position = Vector3(3, 2.5, -9)
	bob.add_child(g)
	root.add_child(bob)


# ------------------------------------------------------------- paths and pads

## The path from the p-th level in play order to the next one.
func _build_route(p: int) -> void:
	var i := GameState.play_order[p]
	var j := GameState.play_order[p + 1]
	var a := _pads[i]
	var b := _pads[j]
	var bridge := GameState.world_of(i) != GameState.world_of(j)
	var pts := _curve(a, b, 3.0 if bridge else (1.8 if p % 2 == 0 else -1.8))
	_routes.append(pts)

	# Tiles along the path. Open paths are light, paths to locked levels dark.
	var open := GameState.is_unlocked(j) and j != pending_unlock
	var unlocking := j == pending_unlock
	var step := 1.7 if bridge else 0.95
	var dist := 0.0
	var next_tile := 1.6       # leave room around the pads
	for k in range(1, pts.size()):
		dist += pts[k].distance_to(pts[k - 1])
		var left := 0.0
		for m in range(k, pts.size() - 1):
			left += pts[m].distance_to(pts[m + 1])
		if dist < next_tile or left < 1.5:
			continue
		next_tile = dist + step
		var w := GameState.world_of(i) if (not bridge or dist < left) else GameState.world_of(j)
		var th := _theme(w)
		var col: Color = th.path if open else (th.under as Color).darkened(0.2)
		var dir := (pts[k] - pts[k - 1]).normalized()
		var tile: Node3D
		var top: StandardMaterial3D
		if bridge:
			# Floating stepping stones between islands.
			tile = MapProps.motion(Vector3.ZERO, 0.0, 0.04, 1.3)
			top = MapProps.mat(col)
			tile.add_child(MapProps.box(Vector3(1.2, 0.2, 1.2), top, Vector3(0, -0.1, 0)))
			tile.add_child(MapProps.box(Vector3(0.9, 0.5, 0.9), MapProps.mat((th.under as Color)), Vector3(0, -0.45, 0)))
		else:
			top = MapProps.mat(col, 0.12 if open else 0.0)
			tile = MapProps.box(Vector3(0.55, 0.1, 0.55), top)
		if unlocking:
			# Remember it, in order along the path, with the colour it gets.
			top.emission_enabled = true
			top.emission = th.path
			top.emission_energy_multiplier = 0.0
			_unlock_tiles.append([top, th.path, 0.0 if bridge else 0.12])
		tile.position = Vector3(pts[k].x, PAD_Y - 0.06, pts[k].z)
		if unlocking and bridge:
			# On a node of its own, sunk: play_bridge raises it. (The stone itself
			# keeps bobbing inside it, see MapMotion.)
			var holder := Node3D.new()
			holder.position.y = -BRIDGE_DROP
			holder.visible = false
			add_child(holder)
			holder.add_child(tile)
			tile.rotation.y = atan2(dir.x, dir.z)
			_unlock_stones.append(holder)
			continue
		tile.rotation.y = atan2(dir.x, dir.z)
		add_child(tile)


func _build_pad(i: int) -> void:
	var w := GameState.world_of(i)
	var accent: Color = GameState.WORLDS[w].accent
	var open := GameState.is_unlocked(i) and i != pending_unlock
	var done := GameState.best_times.has(i)
	var pad := Node3D.new()
	pad.name = "Pad%d" % i
	pad.position = _pads[i] - Vector3(0, PAD_Y, 0)
	add_child(pad)

	var boss := GameState.is_boss(i)
	if boss:
		_build_boss_marker(pad, done, GameState.world_of(i))
	pad.add_child(MapProps.cyl(1.25, 0.24, MapProps.mat(Color(0.14, 0.16, 0.23), 0.0, 0.5, 0.45), Vector3(0, 0.04, 0)))
	# The top disc says the state: the world's colour once beaten, pale while
	# open, dark while locked.
	var top_col := accent if done else (Color(0.86, 0.9, 1.0) if open else Color(0.1, 0.11, 0.16))
	var top_mat := MapProps.mat(top_col, 0.9 if done else (0.25 if open else 0.0))
	pad.add_child(MapProps.cyl(1.0, 0.06, top_mat, Vector3(0, 0.17, 0)))
	if not open:
		var lock := MapProps.padlock(MapProps.mat(Color(0.62, 0.66, 0.78), 0.0, 0.6, 0.4))
		lock.position = Vector3(0, 0.2, 0)
		pad.add_child(lock)
		if i == pending_unlock:
			_unlock_lock = lock
			_unlock_top = top_mat
			top_mat.emission_enabled = true
			top_mat.emission = Color(0.86, 0.9, 1.0)
			top_mat.emission_energy_multiplier = 0.0

	# "1-3" painted on the ground in front of the pad.
	var label := Label3D.new()
	label.text = "BOSS" if boss else GameState.short_label(i)
	label.font = UIStyle.font("heading")
	label.font_size = 72
	label.pixel_size = 0.009
	# Light text with a dark edge, so it reads on pale sand and dark stone alike.
	label.outline_size = 14
	label.outline_modulate = Color((_theme(w).under as Color).darkened(0.5), 0.8)
	label.modulate = UIStyle.TEXT if open else UIStyle.DIM
	label.rotation.x = -PI / 2
	label.position = Vector3(0, 0.03, 2.45 if boss else 1.85)   # clear of the wider boss pad
	pad.add_child(label)
	if i == pending_unlock:
		_unlock_label = label


## A boss pad: a wide dark platform with a red rim and a big gear turning
## above it (the gear turns gold and stops once the boss is beaten).
## The boss pad: a dark disc with a glowing rim (red until beaten, then gold)
## and an emblem of that world's boss floating over it.
func _build_boss_marker(pad: Node3D, beaten: bool, w := 0) -> void:
	var red := Color(0.95, 0.3, 0.28)
	var rim_col := Color(1, 0.75, 0.3) if beaten else red
	pad.add_child(MapProps.cyl(1.85, 0.3, MapProps.mat(Color(0.09, 0.1, 0.14), 0.0, 0.5, 0.5), Vector3(0, -0.02, 0)))
	pad.add_child(MapProps.ring(1.85, 0.12, MapProps.mat(rim_col, 1.4), Vector3(0, 0.14, 0)))
	var emblem_mat := MapProps.mat(rim_col, 0.8, 0.6, 0.35)
	var hover := MapProps.motion(Vector3.ZERO, 0.0, 0.15, 0.9)
	hover.position = Vector3(0, 2.6, -0.4)
	pad.add_child(hover)
	match w:
		1:   # The Sundial Sentinel: a little sun, a ball with a ring of rays
			var sun := MapProps.motion(Vector3.FORWARD, 0.0 if beaten else 0.6)
			sun.add_child(MapProps.ball(0.45, emblem_mat))
			for k in 8:
				var ray := MapProps.box(Vector3(0.12, 0.38, 0.12), emblem_mat)
				var a := k * TAU / 8.0
				ray.position = Vector3(sin(a), cos(a), 0) * 0.78
				ray.rotation.z = -a
				sun.add_child(ray)
			hover.add_child(sun)
		2:   # The Night Warden: its lantern, a glowing ball in a gold cage,
			# turning like its beam (it stops once the Warden is beaten)
			var lantern := MapProps.motion(Vector3.UP, 0.0 if beaten else 0.9)
			lantern.add_child(MapProps.ball(0.42, MapProps.mat(Color(0.72, 0.84, 1.0), 0.0 if beaten else 2.0)))
			for k in 3:
				var bar := MapProps.ring(0.5, 0.06, emblem_mat)
				bar.rotation = Vector3(PI / 2.0, k * PI / 3.0, 0)
				lantern.add_child(bar)
			hover.add_child(lantern)
		3:   # The Foreman: its hammer, tipped over, slowly turning
			var hammer := MapProps.motion(Vector3.UP, 0.0 if beaten else 0.7)
			var tilt := Node3D.new()
			tilt.rotation.z = 0.5
			tilt.add_child(MapProps.box(Vector3(0.95, 0.5, 0.5), emblem_mat, Vector3(0, 0.45, 0)))
			tilt.add_child(MapProps.cyl(0.09, 1.1, MapProps.mat(Color(0.25, 0.22, 0.2), 0.0, 0.6, 0.45),
					Vector3(0, -0.3, 0)))
			hammer.add_child(tilt)
			hover.add_child(hammer)
		4:   # The Stormcaller: a dark cloud with a bolt under it (a white cloud,
			# and no more lightning, once it's beaten)
			var storm := MapProps.motion(Vector3.UP, 0.0 if beaten else 0.5)
			var cloud_mat := MapProps.mat(Color(0.95, 0.97, 1.0) if beaten else Color(0.3, 0.34, 0.45), 0.15, 0.0, 1.0)
			for c in [[0.0, 0.2, 0.46], [-0.48, 0.08, 0.34], [0.48, 0.08, 0.34], [0.2, 0.42, 0.32]]:
				storm.add_child(MapProps.ball(c[2], cloud_mat, Vector3(c[0], c[1], 0)))
			if not beaten:
				for b in [[0.08, -0.4, 0.5], [-0.04, -0.72, -0.5]]:
					var bolt := MapProps.box(Vector3(0.12, 0.44, 0.1), emblem_mat, Vector3(b[0], b[1], 0))
					bolt.rotation.z = b[2]
					storm.add_child(bolt)
			hover.add_child(storm)
		5:   # The Echo: the eclipse, a black moon over a glowing ring (once it's
			# beaten, the moon has slid off and the sun shows)
			hover.add_child(MapProps.ball(0.55, MapProps.mat(Color(1.0, 0.9, 0.7), 1.2) if beaten
					else MapProps.mat(Color(0.03, 0.01, 0.03), 0.0, 0.2, 0.4)))
			var corona := MapProps.ring(0.74, 0.12, emblem_mat)
			corona.rotation.x = PI / 2.0
			hover.add_child(corona)
			if beaten:
				hover.add_child(MapProps.ball(0.3, MapProps.mat(Color(0.03, 0.01, 0.03)), Vector3(0.95, 0.5, 0)))
		6:   # The Keeper of Dawn: a sun half over the horizon, with a clock's
			# hands on it (once beaten, it's risen whole and the hands turn)
			var sun := MapProps.motion(Vector3.FORWARD, 0.0)
			sun.add_child(MapProps.ball(0.55, MapProps.mat(Color(1.0, 0.85, 0.5), 1.6 if beaten else 0.5)))
			var hands := MapProps.motion(Vector3.BACK, 0.8 if beaten else -0.4)
			hands.position.z = 0.5
			hands.add_child(MapProps.box(Vector3(0.08, 0.42, 0.06), MapProps.mat(Color(0.25, 0.2, 0.2)), Vector3(0, 0.2, 0)))
			hands.add_child(MapProps.box(Vector3(0.08, 0.28, 0.06), MapProps.mat(Color(0.25, 0.2, 0.2)), Vector3(0.13, 0, 0)))
			sun.add_child(hands)
			if not beaten:
				sun.position.y = -0.3
				hover.add_child(MapProps.box(Vector3(1.8, 0.08, 0.3), emblem_mat, Vector3(0, -0.3, 0.6)))   # the horizon
			hover.add_child(sun)
		_:   # The Regulator: a gear
			hover.add_child(MapProps.gear(0.9, 10, 0.25, emblem_mat, 0.0 if beaten else 0.8))


func _build_cursor() -> void:
	_cursor = Node3D.new()
	add_child(_cursor)
	_cursor_ring = MapProps.ring(1.5, 0.1, MapProps.mat(UIStyle.ACCENT, 2.5))
	_cursor.add_child(_cursor_ring)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 1.5, 0)
	light.omni_range = 4.0
	light.light_energy = 1.2
	_cursor.add_child(light)


func _decor_clockwork(root: Node3D, th: Dictionary) -> void:
	var copper := MapProps.mat(Color(0.78, 0.45, 0.3), 0.0, 0.75, 0.35)
	var brass := MapProps.mat(Color(0.85, 0.68, 0.36), 0.0, 0.7, 0.35)
	var iron := MapProps.mat(Color(0.22, 0.2, 0.2), 0.0, 0.5, 0.5)
	var coral: Color = GameState.WORLDS[3].accent
	# A wall of gears turning each other at the back (neighbours turn opposite ways).
	for g in [[-7.0, 2.2, 2.6, 14, 0.3, copper], [-2.9, 1.6, 1.6, 10, -0.49, brass],
			[-0.3, 1.0, 1.0, 8, 0.78, copper], [2.4, 2.0, 1.7, 10, -0.46, brass]]:
		var gear := MapProps.gear(g[2], g[3], 0.45, g[5], g[4])
		gear.position = Vector3(g[0], g[1], -8.8)
		root.add_child(gear)
	root.add_child(MapProps.box(Vector3(16, 0.5, 0.6), iron, Vector3(-2.5, 0.25, -9.4)))
	# Smokestacks with glowing rims and a slow puff of smoke.
	var smoke := MapProps.mat(Color(0.45, 0.4, 0.38), 0.0, 0.0, 1.0)
	for c in [[6.5, 6.0, -8.4], [9.2, 4.6, -7.6]]:
		root.add_child(MapProps.cyl(0.75, c[1], iron, Vector3(c[0], c[1] / 2, c[2]), 0.6))
		var rim := MapProps.ring(0.72, 0.14, MapProps.mat(coral, 2.0), Vector3(c[0], c[1], c[2]))
		root.add_child(rim)
		for k in 3:
			var puff := MapProps.motion(Vector3.ZERO, 0.0, 0.35, 0.5 + k * 0.2)
			puff.add_child(MapProps.ball(0.6 + k * 0.25, smoke))
			puff.position = Vector3(c[0] + k * 0.4, c[1] + 0.9 + k * 0.9, c[2] - k * 0.3)
			root.add_child(puff)
	# Pistons pumping up and down.
	for k in 3:
		var piston := MapProps.motion(Vector3.ZERO, 0.0, 0.5, 2.0)
		piston.phase = k * 1.2
		piston.add_child(MapProps.box(Vector3(0.7, 2.2, 0.7), copper))
		piston.position = Vector3(12.5 + k * 1.1, 1.1, -6.5 - k * 0.5)
		root.add_child(piston)
		root.add_child(MapProps.box(Vector3(1.0, 0.3, 1.0), iron, Vector3(12.5 + k * 1.1, 0.15, -6.5 - k * 0.5)))
	# A short conveyor belt along the front edge (static chevrons).
	var belt := ShaderMaterial.new()
	belt.shader = preload("res://shaders/conveyor.gdshader")
	var b := MapProps.box(Vector3(5, 0.4, 1.6), belt, Vector3(-11, 0.2, -8.2))
	b.rotation.y = -PI / 2
	root.add_child(b)
	for p in [Vector3(-15, 0, -4), Vector3(1.5, 0, 5.2), Vector3(15, 0, 4.4)]:
		var l := MapProps.lamp(2.2, iron, coral)
		l.position = p
		root.add_child(l)


func _decor_skyward(root: Node3D, th: Dictionary) -> void:
	var stone := MapProps.grid_mat((th.ground as Color).lightened(0.1), (th.line as Color).lightened(0.1))
	var wood := MapProps.mat(Color(0.6, 0.48, 0.36))
	var sail := MapProps.mat(Color(0.95, 0.97, 0.95), 0.1)
	var spring := MapProps.mat(Color(0.72, 0.95, 0.3), 0.6)
	var metal := MapProps.mat(Color(0.55, 0.58, 0.64), 0.0, 0.7, 0.35)
	# A windmill turning in the breeze.
	root.add_child(MapProps.cyl(1.4, 7.0, stone, Vector3(-3, 3.5, -8.4), 0.9))
	var blades := MapProps.motion(Vector3.BACK, 0.6)
	blades.phase = 0.0
	blades.position = Vector3(-3, 6.4, -7.1)
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.z = k * PI / 2
		arm.add_child(MapProps.box(Vector3(0.18, 3.2, 0.12), wood, Vector3(0, 1.7, 0)))
		arm.add_child(MapProps.box(Vector3(0.9, 2.6, 0.05), sail, Vector3(0.5, 1.9, 0)))
		blades.add_child(arm)
	blades.add_child(MapProps.ball(0.3, wood))
	root.add_child(blades)
	# Spring pads, like the ones in the levels.
	for p in [Vector3(-14.5, 0, 4.8), Vector3(14.5, 0, -5.5), Vector3(8.5, 0, 5.0)]:
		root.add_child(MapProps.cyl(0.9, 0.2, metal, p + Vector3(0, 0.1, 0)))
		root.add_child(MapProps.cyl(0.75, 0.1, spring, p + Vector3(0, 0.25, 0)))
	# Blinking blocks drifting above the back of the island.
	var phase := MapProps.mat(Color(0.25, 0.88, 0.78, 0.7), 0.6)
	phase.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for p in [Vector3(5, 3.0, -8.0), Vector3(8.5, 4.4, -8.8), Vector3(12, 2.6, -7.5), Vector3(-10, 3.5, -8.5)]:
		var blk := MapProps.motion(Vector3.UP, 0.2, 0.35, 0.8)
		blk.add_child(MapProps.box(Vector3(1.6, 0.4, 1.6), phase))
		blk.position = p
		root.add_child(blk)
	_clouds(root, 91, 10)


func _decor_eclipse(root: Node3D, th: Dictionary) -> void:
	var rock := MapProps.grid_mat((th.under as Color).lightened(0.1), (th.under as Color).lightened(0.2))
	var dark := MapProps.mat(Color(0.08, 0.05, 0.07), 0.0, 0.4, 0.5)
	var rose: Color = GameState.WORLDS[5].accent
	var face := MapProps.mat(Color(1, 0.75, 0.82), 0.8)
	var metal := MapProps.mat(Color(0.5, 0.42, 0.46), 0.0, 0.7, 0.35)
	# The black sun with its burning ring, far behind the island.
	var sun := Node3D.new()
	sun.position = Vector3(-10, -9, -46)
	var black := MapProps.mat(Color(0.01, 0.0, 0.01))
	black.disable_fog = true
	sun.add_child(MapProps.ball(6.0, black))
	var corona := MapProps.mat(Color(1, 0.45, 0.55), 4.0)
	corona.disable_fog = true
	var ring := MapProps.ring(7.0, 1.0, corona)
	ring.rotation.x = PI / 2
	sun.add_child(ring)
	root.add_child(sun)
	_stars(root, Color(1, 0.7, 0.75), 11)
	# Obelisks with clocks counting down.
	for o in [[5.5, 6.5, -8.4], [9.5, 5.0, -7.6], [-11.5, 4.2, -7.8]]:
		root.add_child(MapProps.box(Vector3(1.4, o[1], 1.4), rock, Vector3(o[0], o[1] / 2, o[2])))
		var c := MapProps.clock(0.55, face, metal, dark, 2.5)
		c.position = Vector3(o[0], o[1] - 1.0, o[2] + 0.72)
		root.add_child(c)
	# A sweeper turning on its own, like the ones in the levels.
	root.add_child(MapProps.cyl(0.3, 0.9, metal, Vector3(-4, 0.45, -8)))
	var arm := MapProps.motion(Vector3.UP, 1.4)
	arm.phase = 0.0
	arm.position = Vector3(-4, 0.55, -8)
	arm.add_child(MapProps.box(Vector3(4.4, 0.22, 0.22), MapProps.mat(Color(0.9, 0.22, 0.24), 0.4)))
	root.add_child(arm)
	for p in [Vector3(-14.5, 0, 4.6), Vector3(2.0, 0, 5.2), Vector3(15, 0, 4.2)]:
		var l := MapProps.lamp(2.0, dark, rose)
		l.position = p
		root.add_child(l)
	var g := MapProps.gear(1.4, 9, 0.4, metal, -0.3)
	var bob := MapProps.motion(Vector3.ZERO, 0.0, 0.3, 0.6)
	bob.position = Vector3(1.5, 3.0, -9.5)
	bob.add_child(g)
	root.add_child(bob)


## The Great Clock: the top of the clock tower, cream and brass, with the sun
## about to rise behind it. (A secret world: only built once it's open.)
func _decor_great_clock(root: Node3D, th: Dictionary) -> void:
	var stone := MapProps.grid_mat((th.under as Color).lightened(0.15), (th.under as Color).lightened(0.25))
	var brass := MapProps.mat(Color(0.75, 0.58, 0.32), 0.0, 0.75, 0.3)
	var face := MapProps.mat(Color(1.0, 0.94, 0.82), 0.5)
	var dark := MapProps.mat(Color(0.2, 0.17, 0.2))
	var gold: Color = GameState.WORLDS[6].accent
	# The tower, with its great clock face, rising from the back of the island.
	var tower := MapProps.tower(5.0, 14.0, stone, brass, face, dark)
	tower.position = Vector3(-4.0, 0, -8.0)
	root.add_child(tower)
	# The sun, just under the horizon behind it.
	var sun := Node3D.new()
	sun.position = Vector3(6, -3, -46)
	var disc := MapProps.mat(Color(1.0, 0.8, 0.5), 3.0)
	disc.disable_fog = true
	sun.add_child(MapProps.ball(6.0, disc))
	root.add_child(sun)
	# Gears lying about, and lamps along the bridge's end.
	for g in [[Vector3(5.0, 2.6, -8.5), 1.3], [Vector3(9.5, 1.8, -7.8), 0.9]]:
		var gear := MapProps.gear(g[1], 9, 0.35, brass, 0.3)
		gear.position = g[0]
		root.add_child(gear)
	for p in [Vector3(-14.5, 0, 4.6), Vector3(4.0, 0, 5.0), Vector3(12.5, 0, 3.0)]:
		var l := MapProps.lamp(2.0, dark, gold)
		l.position = p
		root.add_child(l)
