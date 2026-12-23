class_name MapTick
extends Node3D
## Tick on the world map. A lighter cousin of TickAnimator (scripts/player/
## tick_animator.gd): same idea (rotate the robot's parts from code and lerp
## towards a target pose), but driven by two numbers the map sets instead of
## a Player:
##   speed  how fast Tick is walking right now (0 = standing)
##   hop    0..1 progress of the little jump before entering a level

const TICK_SCENE := preload("res://assets/characters/Tick.glb")
const PARTS := ["Body", "Head", "ArmL", "ArmR", "LegL", "LegR"]

@export_range(0, 90, 1, "radians_as_degrees") var leg_swing := deg_to_rad(40.0)
@export_range(0, 90, 1, "radians_as_degrees") var arm_swing := deg_to_rad(36.0)
@export var stride_length := 1.5     ## metres per full leg cycle
@export var bob_height := 0.04
@export var turn_speed := 12.0
@export var hop_height := 0.9

var speed := 0.0
var hop := 0.0

var _model: Node3D
var _root: Node3D
var _nodes := {}
var _rest := {}
var _rot := {}
var _wind_key: Node3D
var _phase := 0.0
var _t := 0.0
var _run := 0.0
var _yaw := 0.0
var _target_yaw := 0.0
var _shake := 0.0      ## 1 right after shake_head(), fades to 0


func _ready() -> void:
	_model = TICK_SCENE.instantiate()
	add_child(_model)
	_root = _model.find_child("Tick", true, false)
	for part_name in PARTS:
		var n: Node3D = _model.find_child(part_name, true, false)
		_nodes[part_name] = n
		_rest[part_name] = n.transform
		_rot[part_name] = Vector3.ZERO
	_wind_key = _model.find_child("WindKey", true, false)
	if GameState.shards.size() >= GameState.shard_total():
		TimeShard.gild(self)


## Turn (smoothly) to walk along `dir`. Tick's model faces +Z.
func face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		_target_yaw = atan2(dir.x, dir.z)


func face_camera() -> void:
	_target_yaw = 0.0


## A quick "no" (the path ahead is locked).
func shake_head() -> void:
	_shake = 1.0


func _process(delta: float) -> void:
	_t += delta
	var k := 1.0 - exp(-12.0 * delta)
	_run = lerpf(_run, clampf(speed / 6.0, 0.0, 1.0), k)
	_phase = fmod(_phase + speed * delta * TAU / stride_length, TAU)
	_yaw = lerp_angle(_yaw, _target_yaw, 1.0 - exp(-turn_speed * delta))
	rotation.y = _yaw

	var s := sin(_phase)
	var idle := 1.0 - _run
	var breath := sin(_t * 2.2)
	var air := sin(hop * PI)            # 0 on the ground, 1 at the top of the hop
	var lean := 0.2 * _run
	_shake = maxf(_shake - delta * 2.5, 0.0)
	var no := sin(_shake * 28.0) * 0.5 * _shake

	var tg := {
		"Body": Vector3(lean, 0.0, 0.0),
		"Head": Vector3(-lean * 0.6, idle * (sin(_t * 0.5) + 0.35 * sin(_t * 1.15)) * 0.35 * (1.0 - _shake) + no, 0.0),
		"LegL": Vector3(s * leg_swing * _run, 0.0, 0.0),
		"LegR": Vector3(-s * leg_swing * _run, 0.0, 0.0),
		"ArmL": Vector3(-s * arm_swing * _run, 0.0, 0.08 + idle * breath * 0.03),
		"ArmR": Vector3(s * arm_swing * _run, 0.0, -0.08 - idle * breath * 0.03),
	}
	if hop > 0.0:
		# Arms up and one knee raised while hopping.
		tg.ArmL = tg.ArmL.lerp(Vector3(-2.5, 0.0, 0.35), air)
		tg.ArmR = tg.ArmR.lerp(Vector3(-2.5, 0.0, -0.35), air)
		tg.LegL = tg.LegL.lerp(Vector3(-0.6, 0.0, 0.05), air)
	for part_name in PARTS:
		# The head shake is fast, so it skips the smoothing.
		var kk := 1.0 if part_name == "Head" and _shake > 0.0 else k
		_rot[part_name] = (_rot[part_name] as Vector3).lerp(tg[part_name], kk)
		var xf: Transform3D = _rest[part_name]
		xf.basis = xf.basis * Basis.from_euler(_rot[part_name])
		if part_name == "Body":
			xf.origin.y += idle * breath * 0.012 + _run * (0.5 - 0.5 * cos(2.0 * _phase)) * bob_height
		(_nodes[part_name] as Node3D).transform = xf

	# The hop: up and down, stretched in the air.
	_model.position.y = air * hop_height
	var st := 1.0 + air * 0.12
	_root.scale = Vector3(1.0 / sqrt(st), st, 1.0 / sqrt(st))

	_wind_key.rotate_object_local(Vector3.BACK, lerpf(1.2, 14.0, _run) * delta)
