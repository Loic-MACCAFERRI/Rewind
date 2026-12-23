class_name TimeShard
extends Area3D
## A shard of the lost day: the secret of a level (one in each, bosses aside).
##
## THE IDEA: it floats where you can leap to, but never come back from. So you
## jump into the void on purpose, catch it, and rewind. The shard is gold, and
## gold ignores the rewind: you go back, and it comes with you.
##   WAITING  floating at its place
##   CARRIED  circling Tick. Not yours yet: if you don't rewind in time, the
##            level reloads from the checkpoint and the shard is back here
##   HOME     Tick stood on solid ground with it: yours for good, saved at once
##            (you don't even have to finish the level)
## One you already have is still there, as a faint outline you can't take.

enum State { WAITING, CARRIED, HOME }

const LAND_TIME := 0.2         ## seconds on the ground before it counts
const CHIME_REACH := 11.0      ## it can be heard from this close...
const CHIME_EVERY := 2.4       ## ...this often: a clue for the ones out of sight
const GOLD := Color(1.0, 0.8, 0.36)

## Solid ground you can leap for it from. The game doesn't use it:
## tests/shard_test.gd does, to prove that every shard can be taken.
@export var leap_from := Vector3.ZERO

@onready var crystal: MeshInstance3D = $Crystal
@onready var light: OmniLight3D = $Light

var state := State.WAITING
var _ground_time := 0.0
var _t := 0.0
var _chime := 0.0


func _ready() -> void:
	add_to_group("shard")
	if GameState.shards.has(GameState.current_level):
		state = State.HOME
		crystal.transparency = 0.8
		light.visible = false


func _physics_process(delta: float) -> void:
	if state == State.HOME:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	# Dead, or on the way back in time: nothing can be caught or brought home.
	# A run you flew in doesn't count, as for best times.
	if player == null or player.dead or TimeManager.is_rewinding or GameState.flew_this_run:
		_ground_time = 0.0
		return
	if state == State.WAITING:
		if overlaps_body(player):
			_take()
		return
	_ground_time = _ground_time + delta if player.is_on_floor() else 0.0
	if _ground_time > LAND_TIME:
		_bring_home(player)


## The reward for finding them all: the key on Tick's back glows gold, like
## everything that time can't touch. (`tick` is the player, or the map's Tick.)
static func gild(tick: Node) -> void:
	var key := tick.find_child("WindKey", true, false) if tick else null
	if key == null:
		return
	var glow := ShaderMaterial.new()
	glow.shader = Rewindable.GLOW_SHADER
	for m in key.find_children("*", "MeshInstance3D", true, false) + [key]:
		if m is MeshInstance3D:
			m.material_overlay = glow


func _take() -> void:
	state = State.CARRIED
	Sfx.play("chime")
	ClockHall.burst(get_parent() as Node3D, global_position, GOLD, 24, 5.0, 0.07)
	if GameState.shards.is_empty():
		GameState.show_hint("A shard of the lost day! Rewind: it's gold, so it stays with you.\nIt's yours once you're back on solid ground.")


func _bring_home(player: Player) -> void:
	state = State.HOME
	GameState.keep_shard()
	Sfx.play("checkpoint", 0.0, 0.0)
	ClockHall.burst(get_parent() as Node3D, player.global_position + Vector3.UP, GOLD, 40, 6.0, 0.08)
	var t := create_tween()
	t.tween_property(self, "scale", Vector3.ONE * 0.01, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(hide)


## How it looks. This goes on during a rewind: gold doesn't stop for it.
func _process(delta: float) -> void:
	_t += delta
	crystal.rotation.y = _t * 1.8
	crystal.position.y = 0.12 * sin(_t * 2.0)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	if state == State.CARRIED:
		var beside := Vector3(cos(_t * 3.0) * 0.8, 1.3, sin(_t * 3.0) * 0.8)
		global_position = global_position.lerp(player.global_position + beside, 1.0 - exp(-12.0 * delta))
		scale = scale.lerp(Vector3.ONE * 0.6, 1.0 - exp(-6.0 * delta))
	elif state == State.WAITING:
		_chime -= delta
		if _chime <= 0.0 and global_position.distance_to(player.global_position) < CHIME_REACH:
			_chime = CHIME_EVERY
			Sfx.play_at("twinkle", global_position, -6.0)
