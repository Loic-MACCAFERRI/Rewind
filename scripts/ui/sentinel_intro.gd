class_name SentinelIntro
extends LevelCutscene
## The Sundial Sentinel's introduction: plays the first time World 2's boss
## level starts (see "story" in GameState.LEVELS). It says what the boss is,
## and shows the three things the fight is about: the sun's flares, the
## column's shadow and the hour plates.
##
## The story it tells (see LORE.md, "High Noon: the Sundial Sentinel"):
##   1. Tick walks onto the face of a giant sundial at the end of the canyon.
##   2. Up the column to its eye: it's the dial's gnomon, and it holds the
##      sun at noon so its hour never ends.
##   3. High over the dial: its shadow sweeps round like a clock hand, and
##      when the sun flares, the shadow is the only safe place.
##   4. An hour plate on the rim: stand on the glowing one in the shadow,
##      then rewind to drag the sun back the wrong way, and it cracks.
##   5. Back behind Tick: its eye turns to the sun. The fight begins.
##
## While it plays the Sentinel is `calm`: the sun stays at noon and never
## flares. The fight starts when you get the controls back.

var _boss: SundialSentinel
var _start := Vector3.ZERO         ## where Tick starts, on the dial


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as SundialSentinel
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Sentinel here: nothing to tell
		_finish()
		return
	var centre := _boss.global_position
	var eye := _boss._eye.global_position if _boss._eye else centre + Vector3(0, 15, 0)

	# 1. Tick walks onto the dial, seen from low behind him, the column ahead.
	_dolly(_start + Vector3(1.4, 0.8, 3.4), centre + Vector3(0, 9, 0), _start + Vector3(0.9, 1.2, 2.2), centre + Vector3(0, 11, 0), 9.0)
	_fade(_screen.black, 0.0, 1.5)
	_walk_player(Vector3.FORWARD, 0.25, 1.4)
	if not await _wait(0.8): return
	if not await _say("At the end of the canyon, on the face of a giant sundial, stood the Sundial Sentinel.", 4.8): return

	# 2. Up the column to its eye, and the sun overhead.
	_dolly(centre + Vector3(6.0, 2.5, 7.0), eye, centre + Vector3(4.0, 5.0, 5.5), eye + Vector3(0, 6, 0), 9.0)
	if not await _say("It was the Keeper of Noon, the sundial's gnomon. It held the sun high, so its hour would never end.", 5.2): return

	# 3. High over the dial: the shadow, like a clock hand.
	_dolly(centre + Vector3(-10, 20, 12), centre, centre + Vector3(-14, 17, 6), centre, 9.0)
	if not await _say("Its shadow swept the dial like the hand of a clock.", 3.6): return
	if not await _say("And when the sun flared, that shadow was the only safe place.", 4.0): return

	# 4. An hour plate on the rim, on Tick's left.
	var plate := _plate_near(_start + Vector3(-8, 0, 2))
	_dolly(plate + Vector3(3.0, 2.5, 3.5), plate, plate + Vector3(1.5, 3.5, 4.5), plate + Vector3(-1, 0, -2), 9.0)
	if not await _say("Round the rim lay its hour plates.", 3.0): return
	if not await _say("Stand on the glowing one in the Sentinel's shadow, then rewind to drag the sun back the wrong way...", 5.4): return
	if not await _say("...and the Sentinel would crack.", 2.8): return

	# 5. Behind Tick again: its eye turns to the sun.
	var here := _player.global_position
	_dolly(here + Vector3(1.6, 2.2, 5.0), centre + Vector3(0, 8, 0), here + Vector3(1.2, 2.0, 4.2), centre + Vector3(0, 9, 0), 5.0)
	if not await _wait(0.4): return
	if not await _say("The Sentinel's eye turned to the sun.", 3.0): return
	Sfx.play("charge", -4.0, 0.0)
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped).
func _cleanup() -> void:
	if _boss:
		_boss.calm = false


## The hour plate closest to `at` (or the dial's edge, if it has none).
func _plate_near(at: Vector3) -> Vector3:
	var best := _boss.global_position + Vector3(-SundialSentinel.PLATE_R, SundialSentinel.RIM_TOP, 0)
	var best_d := INF
	for p: Node3D in _boss._plates:
		var d := p.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = p.global_position
	return best
