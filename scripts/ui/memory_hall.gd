class_name MemoryHall
extends ClockHall
## The Great Clock's hall as Tick remembers it: the opening's hall (ClockHall)
## with most of its colour drained, plus little Tick and the workbench the
## Keeper winds him on. Tick's story (TickStory) and the six memories
## (MemoryScene) are all played here, so his past always looks the same.
##
## Put `faded` on the camera while it's on screen.

const TICK_SPOT := Vector3(-3.2, 0, -3.2)    ## where Tick works, at the foot of the gears
const BENCH := Vector3(-1.2, 1.15, -2.6)     ## the top of the workbench

var faded: Environment                ## the hall's look, faded: this is a memory
var tick: MapTick                     ## Tick (the world map's lighter one)
var pivot: Node3D                     ## his feet: tilting it knocks him over
var glow: StandardMaterial3D          ## his chest glass: dark, he has no time of his own yet
var bench: Node3D
var spot: OmniLight3D                 ## a soft warm light where Tick works
var winding := false                  ## the key on his back turns, click by click

var _click := 0.0


func _ready() -> void:
	super()
	faded = environment.duplicate()
	faded.adjustment_enabled = true
	faded.adjustment_saturation = 0.45
	faded.adjustment_contrast = 1.1
	faded.ambient_light_energy = 0.8
	# So he doesn't vanish in the dark.
	spot = OmniLight3D.new()
	spot.position = TICK_SPOT + Vector3(2.5, 3.0, 2.5)
	spot.omni_range = 8.0
	spot.light_energy = 1.6
	spot.light_color = DAWN
	add_child(spot)
	_build_bench()
	_build_tick()


func _process(delta: float) -> void:
	super(delta)
	if not winding or not is_visible_in_tree():
		return
	key().rotate_object_local(Vector3.BACK, 4.0 * delta)
	_click += delta
	if _click > 0.35:
		_click = 0.0
		Sfx.play("tick", -14.0, 0.1)


## The wind-up key on Tick's back.
func key() -> Node3D:
	return tick.find_child("WindKey", true, false) as Node3D


## Stand Tick somewhere (hall space), looking along `dir`, at once.
func stand(at: Vector3, dir: Vector3) -> void:
	pivot.position = at
	pivot.rotation = Vector3.ZERO
	tick.speed = 0.0
	tick.face(dir)
	tick._yaw = tick._target_yaw          # no slow turn: this is for a cut


## Tick walks to `to` (hall space) over `time` seconds.
func walk(to: Vector3, time: float) -> void:
	tick.face(to - pivot.position)
	tick.speed = pivot.position.distance_to(to) / time
	var t := create_tween()
	t.tween_property(pivot, "position", to, time)
	t.tween_callback(func() -> void: tick.speed = 0.0)


## Tick on the workbench, the Keeper bent over him, winding his key.
func wind_tick() -> void:
	stand(BENCH, Vector3(1, 0, 0.35))
	bench.visible = true
	tend(key(), BENCH + Vector3(-1.15, -BENCH.y, -0.55), deg_to_rad(68.0))
	winding = true


## The bench away and the key still. (The Keeper stays where it is: send it
## somewhere with tend() or rest().)
func stop_winding() -> void:
	winding = false
	bench.visible = false


# ================================================================= building

## Without the bench, Tick's key is below the Keeper's reach.
func _build_bench() -> void:
	bench = Node3D.new()
	bench.visible = false
	add_child(bench)
	var wood := MapProps.mat(Color(0.36, 0.25, 0.18), 0.0, 0.0, 0.8)
	bench.add_child(MapProps.box(Vector3(1.5, 0.14, 1.1), wood, BENCH - Vector3(0, 0.07, 0)))
	for x in [-0.62, 0.62]:
		for z in [-0.42, 0.42]:
			bench.add_child(MapProps.box(Vector3(0.12, BENCH.y - 0.14, 0.12), wood, BENCH + Vector3(x, -(BENCH.y + 0.14) / 2.0, z)))


func _build_tick() -> void:
	pivot = Node3D.new()
	pivot.position = TICK_SPOT
	add_child(pivot)
	tick = MapTick.new()
	pivot.add_child(tick)
	# His own copy of the glow material (the shared one is also the world
	# map's Tick's), switched off.
	for mi: MeshInstance3D in tick.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat and mat.resource_name == "TimeGlow":
				if glow == null:
					glow = mat.duplicate()
					glow.emission_enabled = true
					glow.emission_energy_multiplier = 0.0
					glow.albedo_color = Color(0.05, 0.07, 0.1)
				mi.set_surface_override_material(i, glow)
	if glow == null:                      # no glow surface found: keep the code safe
		glow = StandardMaterial3D.new()
		glow.emission = Color(0.4, 0.85, 1.0)
