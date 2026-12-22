class_name BossShot
extends Node
## A boss's defeat, filmed: a few camera shots with Tick held still, then the
## player's own camera again. The Regulator and the Sentinel use it. (The other
## bosses' defeats were written before it and have their own copy of the idea.)
##
##   var shot := await BossShot.begin(self, where_tick_waits)
##   shot.glide(from, look, to, to_look, seconds)     # as many as you like
##   await get_tree().create_timer(2.0, false).timeout
##   shot.end()
##
## Tick may be anywhere when the last hit lands (even falling through a broken
## floor), so he's put somewhere safe at the first camera cut. Rewinding is off
## meanwhile and starts afresh afterwards: nobody can rewind to before the end.

var cam: Camera3D
var _player: Player
var _move: Tween


## Wait for any rewind to end, hold the game, and return the shot. `at` is
## where Tick waits, in the boss's own space; he faces its -Z.
static func begin(boss: Node3D, at: Vector3) -> BossShot:
	while TimeManager.is_rewinding or TimeManager.is_frozen:
		await boss.get_tree().physics_frame
	var shot := BossShot.new()
	# Next to the boss, not inside it: some bosses shake their own node, and a
	# camera shaking along with it would see nothing move.
	boss.get_parent().add_child(shot)
	shot._hold(boss.to_global(at))
	return shot


func _hold(at: Vector3) -> void:
	TimeManager.end_level()
	GameState.timer_running = false        # your time doesn't pay for the film
	_player = get_tree().get_first_node_in_group("player") as Player
	if _player:
		_player.locked = true
		_player.auto_walk = Vector3.ZERO
		_player.velocity = Vector3.ZERO
		_player.teleport(Transform3D(Basis(), at))
	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	if _player:
		cam.global_transform = _player.camera.global_transform
	cam.current = true


## Cut to `from`, looking at `look`, then glide to the second view.
func glide(from: Vector3, look: Vector3, to: Vector3, to_look: Vector3, time: float) -> void:
	if _move:
		_move.kill()
	var step := func(k: float) -> void:
		cam.global_transform = Transform3D(Basis(), from.lerp(to, k)).looking_at(look.lerp(to_look, k))
	step.call(0.0)
	_move = create_tween()
	_move.tween_method(step, 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Shake the picture (Player.shake_camera only moves Tick's own camera). The
## fading is squared, so it dies out softly.
func shake(strength: float, time: float) -> void:
	var jolt := func(left: float) -> void:
		cam.h_offset = randf_range(-1, 1) * strength * left * left
		cam.v_offset = randf_range(-1, 1) * strength * left * left
	create_tween().tween_method(jolt, 1.0, 0.0, time)


## Back to Tick, with a full, fresh rewind.
func end() -> void:
	if _player and is_instance_valid(_player):
		_player.camera.current = true
		_player.locked = false
	TimeManager.begin_level()
	GameState.timer_running = true
	queue_free()
