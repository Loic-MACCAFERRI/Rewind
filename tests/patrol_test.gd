extends Node
## Test for the patrols that chase you (scripts/objects/enemy.gd), in a small
## arena built here: a floor, a wall on it, and a separate platform across a gap.
##   - it doesn't see Tick behind it, or behind a wall
##   - it sees him in front: "!" then it chases, getting closer
##   - it stops at a ledge instead of falling off
##   - out of sight for a while, it gives up ("?") and walks back to its route
##   - a patrol with `chases` off never chases
##   - a chase rewinds
##   - sneaking: unseen unless he's close, slow, ended by a jump, and no help
##     once it's chasing
##   - touching it still kills
##   - 3-1's corridor can be sneaked through with the keys, without being seen
##   Godot --headless --path . res://tests/patrol_test.tscn

var _fails := 0
var _arena: Node3D
var _player: Player


func _ready() -> void:
	GameState.save_enabled = false   # never write to the real save file
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	_arena = Node3D.new()
	add_child(_arena)
	_box(Vector3(0, -0.5, 0), Vector3(30, 1, 16))          # the floor: x -15..15
	_box(Vector3(0, 1.5, -4), Vector3(6, 3, 0.6))          # a wall on it, at z = -4
	_box(Vector3(19.5, -0.5, 0), Vector3(5, 1, 6))         # a platform across a 2 m gap (x 17..22)
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	_arena.add_child(_player)
	_player.teleport(Transform3D(Basis(), Vector3(0, 0.1, 6)))
	var patrol := _patrol(Vector3(-2, 0, 0), Vector3(4, 0, 0))   # walks along x, from -2 to 2
	TimeManager.begin_level()
	await _frames(10)

	# --- Behind it: not seen ---
	patrol.progress = 0.25                   # going out, so it faces +X
	_hold(patrol)
	_player.teleport(Transform3D(Basis(), patrol.global_position + Vector3(-6, 0.1, 0)))
	await _frames(3)
	_check("it faces where it walks (+X)", (-patrol.global_basis.z).x > 0.9)
	_check("Tick behind it isn't seen", not patrol.can_see(_player))
	# --- Behind a wall: not seen ---
	patrol.rotation.y = 0.0                   # facing -Z, towards the wall
	_player.teleport(Transform3D(Basis(), Vector3(patrol.global_position.x, 0.1, -7)))
	await _frames(3)
	_check("Tick behind a wall isn't seen", not patrol.can_see(_player))
	# --- In front: seen ---
	patrol.rotation.y = -PI / 2.0              # facing +X again
	_player.teleport(Transform3D(Basis(), patrol.global_position + Vector3(6, 0.1, 0)))
	await _frames(3)
	_check("Tick in front is seen", patrol.can_see(_player))
	_check("but not from too far", not _far_check(patrol))

	# --- It spots him, then chases ---
	_release(patrol)
	_player.teleport(Transform3D(Basis(), patrol.global_position + Vector3(6, 0.1, 0)))
	await _frames(2)
	_check("it spots him: alert", patrol._state == PatrolEnemy.State.ALERT)
	_check("with a '!' over its head", patrol._mark.visible and patrol._mark.text == "!")
	var gap0 := _flat(patrol.global_position, _player.global_position)
	await _frames(70)
	_check("then it chases", patrol._state == PatrolEnemy.State.CHASE)
	var gap1 := _flat(patrol.global_position, _player.global_position)
	_check("getting closer", gap1 < gap0 - 1.5, "%.1f m -> %.1f m" % [gap0, gap1])
	_check("slower than Tick runs", patrol.chase_speed < _player.max_speed)

	# --- A ledge stops it ---
	# Tick out of reach on the far platform; the first patrol is sent far away
	# (nothing to see), and a fresh one by the edge chases him to it.
	_hold(patrol)
	patrol.global_position = Vector3(-12, 0, -7)
	var edge := _patrol(Vector3(12, 0, 0), Vector3.ZERO)
	edge.rotation.y = -PI / 2.0                     # facing +X, towards the gap
	_player.teleport(Transform3D(Basis(), Vector3(18.5, 0.1, 0)))
	await _wait(2.0)
	var x := edge.global_position.x
	_check("it chases to the ledge", edge._state == PatrolEnemy.State.CHASE and x > 13.5, "x = %.2f" % x)
	_check("and stops there", x < 15.0, "x = %.2f" % x)
	_check("still on the floor", absf(edge.global_position.y) < 0.01)

	# --- Out of sight: gives up and goes back ---
	_player.teleport(Transform3D(Basis(), Vector3(-6, 0.1, 6)))   # far away, out of its sight
	var waited := 0.0
	while edge._state == PatrolEnemy.State.CHASE and waited < 4.0:
		await _frames(1)
		waited += 1.0 / 60.0
	_check("out of sight, it gives up after about 2 s", edge._state == PatrolEnemy.State.RETURN
			and absf(waited - PatrolEnemy.LOSE_TIME) < 0.3, "%.2f s" % waited)
	_check("puzzled: '?'", edge._mark.visible and edge._mark.text == "?")
	await _wait(3.0)
	_check("then it walks back to where it left its route", edge._state == PatrolEnemy.State.PATROL
			and edge.global_position.distance_to(Vector3(12, 0, 0)) < 0.1, str(edge.global_position))
	edge.queue_free()
	_hold(patrol)
	patrol.global_position = Vector3(1.0, 0, 0)
	patrol.progress = 0.75
	_release(patrol)
	await _frames(5)
	var k := patrol.progress if patrol.progress <= 1.0 else 2.0 - patrol.progress
	_check("a patrol on its route walks it", patrol.global_position.distance_to(Vector3(-2 + 4 * k, 0, 0)) < 0.2,
			str(patrol.global_position))

	# --- `chases` off: never chases ---
	var calm := _patrol(Vector3(-10, 0, 3), Vector3(0, 0, 0))
	calm.chases = false
	calm.rotation.y = 0.0                         # facing -Z
	_player.teleport(Transform3D(Basis(), Vector3(-10, 0.1, -1)))
	await _frames(30)
	_check("with 'chases' off it sees him but doesn't chase",
			calm.can_see(_player) and calm._state == PatrolEnemy.State.PATROL)
	calm.queue_free()

	# --- A chase rewinds ---
	await _frames(TimeManager.MAX_FRAMES)       # fill the history
	_hold(patrol)
	var before := patrol.global_position
	var state_before := patrol._state
	_release(patrol)
	patrol.rotation.y = -PI / 2.0
	_player.teleport(Transform3D(Basis(), patrol.global_position + Vector3(5, 0.1, 0)))
	await _frames(80)
	var moved := patrol.global_position.distance_to(before)
	_check("(it chased again)", patrol._state == PatrolEnemy.State.CHASE and moved > 1.0, "%.1f m" % moved)
	Input.action_press("rewind")
	await _frames(90)
	Input.action_release("rewind")
	await _frames(1)
	_check("rewinding takes the chase back", patrol.global_position.distance_to(before) < 0.6,
			"%.2f m away" % patrol.global_position.distance_to(before))
	_check("and its state too", patrol._state == state_before)

	# --- Sneaking ---
	_hold(patrol)
	patrol._state = PatrolEnemy.State.PATROL
	patrol.global_position = Vector3(-8, 0, 4)
	patrol.rotation.y = -PI / 2.0                   # facing +X
	Input.action_press("sneak")
	await _place(patrol, Vector3(4, 0, 0))
	_check("holding the key sneaks", _player.sneaking)
	_check("sneaking 4 m in front: not seen", not patrol.can_see(_player))
	await _place(patrol, Vector3(1.8, 0, 0))
	_check("sneaking right in front: seen", patrol.can_see(_player))
	await _place(patrol, Vector3(-1.5, 0, 0))
	_check("sneaking 1.5 m behind: not seen", not patrol.can_see(_player))
	patrol._state = PatrolEnemy.State.CHASE
	await _place(patrol, Vector3(4, 0, 0))
	_check("once it's chasing, sneaking doesn't hide him", patrol.can_see(_player))
	patrol._state = PatrolEnemy.State.PATROL
	Input.action_press("move_right")
	await _frames(30)
	_check("sneaking is slow", absf(_player.velocity.x - Player.SNEAK_SPEED) < 0.1, "%.1f m/s" % _player.velocity.x)
	Input.action_release("move_right")
	await _frames(10)
	Input.action_press("jump")
	await _frames(3)
	_check("a jump gives him away", not _player.sneaking)
	Input.action_release("jump")
	Input.action_release("sneak")
	await _place(patrol, Vector3(-1.5, 0, 0))
	_check("not sneaking 1.5 m behind: noticed", patrol.can_see(_player))

	# --- Touching it still kills ---
	_release(patrol)
	await _frames(2)                 # (it goes back onto its route)
	_player.teleport(Transform3D(Basis(), patrol.global_position + Vector3(0, 0.1, 0)))
	await _frames(5)
	_check("touching it kills", _player.dead)
	TimeManager.end_level()
	_arena.queue_free()
	await _sneak_through()

	print("PATROL TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## Play 3-1's corridor (three patrols crossing it) with key presses only: sneak
## along the left wall, wait 2.6 m before each patrol, and slip past its back
## when it has just turned round and walks away.
func _sneak_through() -> void:
	var tree := get_tree()
	var dummy := Node.new()              # changing scene removes the current one: not this test, then
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	GameState.start_level(10)
	await _frames(30)
	var p := tree.get_first_node_in_group("player") as Player
	var row: Array[PatrolEnemy] = []
	for n in tree.current_scene.find_children("*", "", true, false):
		if n is PatrolEnemy and n.global_position.z > -22.0:
			row.append(n)
	row.sort_custom(func(a, b): return a.global_position.z > b.global_position.z)
	var hint := ""
	for ui in tree.root.find_children("*", "CanvasLayer", true, false):
		if ui.get("_hint_label") != null:
			hint = ui._hint_label.text
	_check("the hint names the key", UIStyle.key_for("sneak") in hint and not "{" in hint, hint)
	var next := 0
	var seen := 0
	var time := 0.0
	Input.action_press("sneak")
	while time < 60.0 and p.global_position.z > -25.0 and not p.dead:
		await _frames(1)
		time += 1.0 / 60.0
		for e in row:
			seen += 1 if e._state != PatrolEnemy.State.PATROL else 0
		var go := true
		if next < row.size():
			var gap := p.global_position.z - row[next].global_position.z
			if gap < -2.5:
				next += 1
			elif gap < 2.7 and gap > 2.3:
				go = row[next].progress < 0.1        # it has just turned to walk away
		_hold_key("move_forward", go)
		_hold_key("move_left", p.global_position.x > -1.55)
	for a in ["sneak", "move_forward", "move_left"]:
		Input.action_release(a)
	_check("3-1's corridor can be sneaked through", p.global_position.z <= -25.0 and not p.dead, "%.1f s" % time)
	_check("without any patrol noticing", seen == 0, "%d" % seen)


# ---------------------------------------------------------------- helpers

func _hold_key(action: String, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


## Put Tick at `offset` from a patrol, standing on the floor.
func _place(p: PatrolEnemy, offset: Vector3) -> void:
	_player.teleport(Transform3D(Basis(), p.global_position + offset + Vector3(0, 0.02, 0)))
	await _frames(4)


func _patrol(at: Vector3, offset: Vector3) -> PatrolEnemy:
	var p: PatrolEnemy = (load("res://scenes/objects/enemy.tscn") as PackedScene).instantiate()
	p.position = at
	p.patrol_offset = offset
	_arena.add_child(p)
	return p


## Stop a patrol's own thinking for a moment (to place things around it).
func _hold(p: PatrolEnemy) -> void:
	p.set_physics_process(false)


func _release(p: PatrolEnemy) -> void:
	p.set_physics_process(true)


## Is a Tick 9 m away (past its sight range) seen? Put him there and ask.
func _far_check(p: PatrolEnemy) -> bool:
	_player.teleport(Transform3D(Basis(), p.global_position + Vector3(p.sight_range + 1.0, 0.1, 0)))
	var seen := p.can_see(_player)
	_player.teleport(Transform3D(Basis(), p.global_position + Vector3(6, 0.1, 0)))
	return seen


func _box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	body.position = center
	_arena.add_child(body)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
