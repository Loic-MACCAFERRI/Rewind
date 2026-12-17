class_name EchoIntro
extends LevelCutscene
## The Echo's introduction: plays the first time World 6's boss level starts
## (see "story" in GameState.LEVELS). It says what the Echo is, and shows the
## two things the fight is about: the light (the switch and the ring) and the
## Echo following Tick three seconds behind.
##
## The story it tells (see LORE.md, "Eclipse: the Echo"):
##   1. Tick walks into the arena under the eclipse: noon and midnight at
##      once, the moment the clock broke.
##   2. In the middle, a dark copy of Tick rises out of the floor: every
##      second he ever rewound was left behind somewhere, and here they've
##      piled up into the Echo.
##   3. The ring and the gold switch: daylight burns it, and the switch lets
##      the light fall on the ring.
##   4. Back on the Echo: it walks where Tick walked, three seconds behind,
##      and every rewind only feeds it. It sinks into his shadow.
##   5. Back behind Tick. The fight begins.
##
## The Echo of the fight only appears once Tick moves (it follows his steps),
## so the one in the cutscene is a stand-in (an EchoGhost, the same model)
## that sinks away before the hand-over. Meanwhile the boss is `calm`: Tick's
## steps in the cutscene aren't counted.

var _boss: Echo
var _start := Vector3.ZERO         ## where Tick starts
var _ghost: EchoGhost              ## the stand-in


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as Echo
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Echo here: nothing to tell
		_finish()
		return
	var centre := _boss.global_position
	var ph: Dictionary = Echo.PHASES[0]
	var ring := _boss.to_global(ph.rings[0])
	var button := _boss.to_global(ph.button)
	var sun := _start + Vector3(0.3, 0.36, -1.0).normalized() * 60.0   # where Scenery hangs the eclipse

	# 1. Tick walks in under the eclipse.
	# (Tick low in the frame, the eclipse above him.)
	_dolly(_start + Vector3(1.0, 1.6, 4.4), sun + Vector3(0, -14, 0), _start + Vector3(0.7, 1.7, 3.4), sun + Vector3(0, -16, 0), 9.0)
	_fade(_screen.black, 0.0, 1.5)
	_walk_player(Vector3.FORWARD, 0.25, 1.4)
	if not await _wait(0.8): return
	if not await _say("At the heart of the eclipse, noon and midnight met: the moment the clock broke, held still.", 5.2): return

	# 2. A dark copy of Tick rises in the middle of the arena, facing him.
	_dolly(centre + Vector3(2.4, 1.3, 4.2), centre + Vector3(0, 0.7, 0), centre + Vector3(1.6, 1.0, 3.2), centre + Vector3(0, 0.7, 0), 9.0)
	_ghost = EchoGhost.make()
	_level.add_child(_ghost)
	_ghost.show_moment(EchoGhost.moment_of(_player))
	_ghost.global_position = centre + Vector3(0, -1.2, 0)
	_ghost.rotation.y = PI                       # facing Tick (+Z)
	create_tween().tween_property(_ghost, "global_position", centre, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	Sfx.play("rewind_start", -6.0, 0.0)
	if not await _say("Every second Tick had ever undone had been left behind somewhere.", 4.2): return
	if not await _say("Here, they had piled up into a dark copy of him: the Echo.", 4.0): return

	# 3. The ring and the gold switch.
	_dolly(centre + Vector3(0, 6.5, 10.0), ring, centre + Vector3(0, 7.5, 9.0), button, 8.5)
	if not await _say("It was made of darkness, and daylight burns it.", 3.4): return
	if not await _say("Step on the gold switch, and a beam of light falls on the ring.", 4.2): return

	# 4. Back on the Echo: it sinks into the floor.
	_dolly(centre + Vector3(-2.2, 1.4, 4.0), centre + Vector3(0, 0.6, 0), centre + Vector3(-1.6, 1.8, 3.4), centre + Vector3(0, 0.3, 0), 8.0)
	if not await _say("It walks where Tick walked, three seconds behind him.", 3.6): return
	create_tween().tween_property(_ghost, "global_position", centre + Vector3(0, -1.4, 0), 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if not await _say("And every rewind would only feed it.", 3.0): return

	# 5. Behind Tick again.
	var here := _player.global_position
	_dolly(here + Vector3(1.6, 2.2, 5.0), centre + Vector3(0, 1, 0), here + Vector3(1.2, 2.0, 4.2), centre + Vector3(0, 1, 0), 5.0)
	if not await _wait(0.4): return
	if not await _say("It was waiting for his first step.", 2.8): return
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped): the
## stand-in goes, and the real Echo waits for Tick's first steps.
func _cleanup() -> void:
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	if _boss:
		_boss.calm = false
