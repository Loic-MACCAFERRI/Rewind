class_name ClockRestarts
extends Node3D
## The true ending's montage: the Great Clock starts again, and everything Tick
## had to stop on the way up starts with it. EndingScene plays it right after
## the last key is wound.
##
## Why it's here: Tick jammed the pendulum, broke the smith's hammer and put
## out the Warden's lantern. Without this, "the clock is running again" made no
## sense. So this is where we learn what beating them did: it didn't destroy
## them, it freed them from the gold. Each of them goes back to its work.
##
##   1. The big gear: the shards of the day fly together into the gear that
##      snapped in the opening, and the machine turns.
##   2. The Regulator swings again, in time.
##   3. The foundry's fire relights, and the Foreman stands up.
##   4. The Sentinel is back on its dial, and lets the sun go down...
##   5. ...to the Warden, back under its moon with its lantern lit.
##
## Each "visit" is a real boss level, loaded without its player, so each boss
## just stands there with its own sky. They're all in the same place; only one
## is visible (and running) at a time. Loading them takes a moment, so it's
## done before the ending fades in.

const REGULATOR := 30
const SENTINEL := 31
const WARDEN := 32
const FOREMAN := 33
const GOLD_MAT := preload("res://materials/gold.tres")
const SHARD := Color(1.0, 0.86, 0.6)

var _end: EndingScene
var _hall: ClockHall
var _visits := {}                 ## level index -> {root, env, boss}
var _shards: Array[Node3D] = []
var _brass := MapProps.mat(Color(0.62, 0.48, 0.3), 0.0, 0.7, 0.4)   ## what the gold turns back into
var _fall: Node3D                 ## the pivot the Foreman gets up round


func _init(ending: EndingScene) -> void:
	_end = ending


func _ready() -> void:
	_build_gear()
	for index in [REGULATOR, FOREMAN, SENTINEL, WARDEN]:
		_build_visit(index)
	_lay_foreman_down()


## The five shots, 12 seconds or so. Returns false if skipped meanwhile.
func play() -> bool:
	# 1. The gear. The shards spiral in, and it's whole.
	_show(null)
	_hall.visible = true
	_end.look_with(_hall.environment)
	_end._cut(Vector3(-1.0, 4.6, 5.2), Vector3(0, 4.0, -5.0))
	_end._dolly(Vector3(-1.0, 4.6, 5.2), Vector3(0, 4.0, -5.0), Vector3(-0.5, 4.3, 3.6), Vector3(0, 4.1, -5.0), 3.2)
	var in_ := create_tween().set_parallel()
	for i in _shards.size():
		in_.tween_property(_shards[i], "position", _shard_home(i), 1.3) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		in_.tween_property(_shards[i], "rotation:z", -TAU * i / _shards.size(), 1.3)
	Sfx.play("rewind_start", -6.0)
	if not await _end._wait(1.35): return false
	for s in _shards:
		s.visible = false
	_hall.crown.visible = true
	_hall.gears.running = true
	ClockHall.burst(_hall, _hall.crown.global_position, SHARD, 60, 8.0, 0.12)
	Sfx.play("socket", 2.0, 0.0)
	if not await _end._wait(1.7): return false

	# 2. The Regulator, in time with the ticks.
	var regulator := _show(REGULATOR) as Regulator
	var at := regulator.global_position
	_end._dolly(at + Vector3(-5.0, 4.0, 19.0), at + Vector3(0, 10.0, -6.0), at + Vector3(-3.0, 4.5, 17.5), at + Vector3(0, 10.5, -6.0), 3.0)
	if not await _end._wait(2.6): return false

	# 3. The foundry: the fire first, then the Foreman gets up.
	var foreman := _show(FOREMAN) as Foreman
	at = foreman.global_position
	_end._dolly(at + Vector3(9.0, 3.2, 8.5), at + Vector3(-0.5, 3.6, -7.0), at + Vector3(8.0, 3.6, 7.0), at + Vector3(-0.5, 5.0, -8.5), 3.4)
	Sfx.play("flare", -6.0)
	var rise := create_tween().set_parallel()
	rise.tween_property(foreman._grate_mat, "emission_energy_multiplier", 3.0, 0.9)
	rise.tween_property(foreman._grate_mat, "albedo_color", Foreman.FIRE, 0.9)
	rise.tween_property(foreman._eye_mat, "emission_energy_multiplier", 5.0, 0.9)
	rise.tween_property(foreman._eye_mat, "albedo_color", Foreman.FIRE, 0.9)
	rise.tween_property(foreman._furnace_light, "light_energy", 4.0, 0.9)
	rise.tween_property(_fall, "rotation:x", 0.0, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.tween_property(_fall, "position:y", 0.0, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not await _end._wait(3.1): return false

	# 4. The Sentinel lets the sun go down at last...
	var sentinel := _show(SENTINEL) as SundialSentinel
	at = sentinel.global_position
	_end._dolly(at + Vector3(-11.0, 9.5, 24.0), at + Vector3(0, 7.0, 0), at + Vector3(-10.0, 9.0, 22.5), at + Vector3(0, 7.5, 0), 3.2)
	sentinel._sun_angle = deg_to_rad(-118.0)
	sentinel._sun_height = 34.0
	var set_ := create_tween().set_parallel()
	set_.tween_property(sentinel, "_sun_height", 5.0, 2.9)
	set_.tween_property(sentinel, "_sun_angle", deg_to_rad(-100.0), 2.9)
	set_.tween_property(sentinel._light, "light_color", Color(1.0, 0.62, 0.36), 2.9)
	if not await _end._wait(2.9): return false

	# 5. ...and the Warden takes over, under the moon.
	var warden := _show(WARDEN) as NightWarden
	at = warden.global_position
	_end._dolly(at + Vector3(7.5, 2.6, 17.0), at + Vector3(0, 6.5, 0), at + Vector3(6.0, 2.8, 15.5), at + Vector3(0, 7.0, 0), 3.0)
	if not await _end._wait(2.7): return false
	_show(null)
	_hall.visible = false
	_end.look_with(null)
	return true


# ================================================================= the sets

## Show one visit (by its level's index; null = none), hide the rest, and give
## the camera its sky. Returns its boss.
func _show(index: Variant) -> Node3D:
	_hall.visible = false
	for k: int in _visits:
		var v: Dictionary = _visits[k]
		var on: bool = index != null and k == index
		(v.root as Node3D).visible = on
		(v.root as Node3D).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if index == null:
		return null
	_end.look_with(_visits[index].env)
	return _visits[index].boss


## A boss level with nobody to fight: its script, its player and its exit are
## taken out before it enters the tree, so nothing of the game starts.
func _build_visit(index: int) -> void:
	var root: Node3D = load(GameState.LEVELS[index].path).instantiate()
	root.set_script(null)
	root.get_node("Player").free()
	root.get_node("Objects/Goal").free()
	var boss: Node3D
	for n in root.get_node("Objects").get_children():
		if n is Regulator or n is SundialSentinel or n is NightWarden or n is Foreman:
			boss = n
	boss.set("calm", true)
	add_child(root)
	# Its sky goes on the camera instead (EndingScene.look_with): a scene can
	# only have one WorldEnvironment. (Taken after the boss is ready: some make
	# their own copy of it first.)
	var we := root.get_node("WorldEnvironment") as WorldEnvironment
	var env := we.environment
	we.free()
	_ungild(root)
	root.visible = false
	root.process_mode = Node.PROCESS_MODE_DISABLED
	_visits[index] = {"root": root, "env": env, "boss": boss}


## Nothing is sealed out of time any more: everything gold turns back to brass.
func _ungild(root: Node) -> void:
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.material_override == GOLD_MAT:
			m.material_override = _brass


## The Foreman as its fight left it: on its face over the anvil, cold, its
## hammer gone, its body and arms on a pivot at its toes (Foreman._play_fall
## does the same the other way round).
func _lay_foreman_down() -> void:
	var f := _visits[FOREMAN].boss as Foreman
	f._hammer.free()                 # (its _pose then leaves the arms alone)
	_fall = Node3D.new()
	_fall.position = Vector3(0, 0, Foreman.FALL_PIVOT_Z)
	f.add_child(_fall)
	f._body.reparent(_fall)
	for k in f._arms.size():
		var shoulder := Node3D.new()
		_fall.add_child(shoulder)
		shoulder.position = f._shoulders[k] - _fall.position
		f._arms[k].reparent(shoulder, false)
		f._arms[k].transform = Transform3D(Basis.from_scale(Vector3(1, 1, 4.5)), Vector3(0, 0, 2.25))
		shoulder.rotation.x = 1.35          # hanging at its sides
	_fall.rotation.x = PI / 2.0
	_fall.position.y = Foreman.FALL_REST_Y
	f._grate_mat.emission_energy_multiplier = 0.0
	f._grate_mat.albedo_color = Color(0.15, 0.12, 0.11)
	f._eye_mat.emission_energy_multiplier = 0.0
	f._eye_mat.albedo_color = Color(0.1, 0.09, 0.09)
	f._furnace_light.light_energy = 0.0


## The opening's hall, as it was left: the big gear missing and the machine
## stopped, nobody at the crank. And the shards that will become that gear.
func _build_gear() -> void:
	_hall = ClockHall.new()
	add_child(_hall)
	_hall.visible = false
	_hall.keeper.visible = false
	_hall.crown.visible = false
	_hall.gears.running = false
	var glow := MapProps.mat(SHARD, 1.6)
	var count := 12
	for i in count:
		var s := MapProps.box(Vector3(1.0, 1.5, 0.3), glow)
		_hall.add_child(s)
		_shards.append(s)
		var a := TAU * i / count
		s.position = Vector3(sin(a + 1.2) * 11.0, 4.0 + cos(a + 1.2) * 7.0, 1.0 + (i % 3) * 2.0)
		s.rotation = Vector3(i * 0.7, i * 1.1, i * 0.5)


## Where shard `i` ends up: its slice of the gear's ring.
func _shard_home(i: int) -> Vector3:
	var a := TAU * i / _shards.size()
	return _hall.crown.position + Vector3(sin(a), cos(a), 0.0) * 1.7
