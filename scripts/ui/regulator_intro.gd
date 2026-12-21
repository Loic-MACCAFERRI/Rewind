class_name RegulatorIntro
extends LevelCutscene
## The Regulator's introduction: plays the first time World 1's boss level
## starts (see "story" in GameState.LEVELS). It says what the boss is and why
## Tick has to stop it, and shows the player the three things the fight is
## about: the pendulum, the gold (it ignores your rewind), and the plates.
##
## The story it tells (see LORE.md, "The Regulator"):
##   1. Tick walks into the ruined tower: the foot of the Great Clock.
##   2. The clock face: the Great Clock's pendulum, the Regulator, still
##      swinging. Its beat used to tell each hour when to hand over to the next.
##   3. The whole pendulum: since the break it has lost the count, and beats
##      out dawn over and over. As long as it swings, morning can't come.
##   4. Low by the floor as the gold bob sweeps past: it's sealed in gold like
##      the Keepers' hours, so Tick's rewind can't touch it.
##   5. A plate, then up the gears to the clock: its gears run down to the
##      floor; jam them, and it has to stop.
##   6. Back behind Tick: it hears his spring ticking out of step with its
##      beat, and the pendulum drops to the floor. The fight begins.
##
## While it plays the Regulator is `calm`: it swings gently, a little higher,
## without breaking the floor or hurting anyone. In shot 6 it wakes (full
## swing, still harmless), and the fight starts the moment you get the
## controls back: the cutscene was its calm start.

var _boss: Regulator
var _start := Vector3.ZERO         ## where Tick starts, at the door
var _tick_wait := 0.0


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as Regulator
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Regulator here: nothing to tell
		_finish()
		return
	var centre := _boss.global_position
	var clock := _boss.clock_position()

	# 1. Tick walks in. Low behind him, looking up through the pendulum at
	#    the clock face.
	_dolly(_from_start(1.6, 0.7, 3.2), clock, _from_start(0.9, 1.1, 1.6), clock, 9.0)
	_fade(_screen.black, 0.0, 1.5)
	_walk_player(Vector3.FORWARD, 0.3, 1.6)
	if not await _wait(0.8): return
	if not await _say("At the end of the gorge, Tick reached the ruined tower: the foot of the Great Clock.", 4.6): return

	# 2. The clock face, close.
	_dolly(centre + Vector3(7.5, 11.5, -6.5), clock, centre + Vector3(4.5, 13.5, -10.0), clock, 9.0)
	if not await _say("Inside, the Great Clock's pendulum was still swinging. They called it the Regulator.", 4.6): return
	if not await _say("Its beat used to tell each hour when to hand over to the next.", 4.0): return

	# 3. The whole pendulum, from the front.
	_dolly(centre + Vector3(0, 7, 21), centre + Vector3(0, 13, 0), centre + Vector3(0, 5, 17), centre + Vector3(0, 10, 0), 10.0)
	if not await _say("When the clock broke, it lost the count. Ever since, it had beaten out one hour, over and over: dawn, and only dawn.", 6.0): return
	if not await _say("Dawn had no Keeper left to turn it. As long as it swung, the morning could never come.", 5.2): return

	# 4. Low by the floor, as the gold bob sweeps past.
	_dolly(centre + Vector3(-6, 1.3, 7), centre + Vector3(0, 3, 0), centre + Vector3(-4.5, 1.6, 6), centre + Vector3(0, 3.5, 0), 6.0)
	if not await _say("Like the Keepers' hours, it was sealed in gold. Tick's rewind couldn't touch it.", 5.0): return

	# 5. A plate, then up the gears to the clock.
	var plate := _nearest_plate()
	_dolly(plate + Vector3(2.5, 3.0, 4.5), plate, plate + Vector3(1.5, 7.0, 7.5), clock, 7.5)
	if not await _say("But its gears ran all the way down to the floor.", 3.2): return
	if not await _say("Jam them, and the Regulator would have to stop.", 3.4): return

	# 6. Behind Tick again: the Regulator hears him, and the fight begins.
	var here := _player.global_position
	# High enough to see Tick over the boxes in front of him.
	# Well back and a little up, looking just over his head towards the
	# pendulum, so both are in frame above the boxes.
	var aim := here + (centre - here) * Vector3(1, 0, 1) * 0.45
	_dolly(here + Vector3(1.8, 2.4, 6.5), aim + Vector3(0, 1.6, 0), here + Vector3(1.3, 2.2, 5.5), aim + Vector3(0, 1.4, 0), 6.0)
	if not await _wait(0.6): return
	if not await _say("But the Regulator had heard Tick's spring, ticking out of step with its beat...", 4.2): return
	_boss.wake(1.2)                    # full swing, the bob down by the floor
	Sfx.play("boom", -2.0, 0.0)
	_shake = 0.12
	create_tween().tween_property(self, "_shake", 0.0, 1.2)
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped).
func _cleanup() -> void:
	if _boss and _boss.calm:
		_boss.calm = false


func _process(delta: float) -> void:
	if _done:
		return
	# The clock's tick, twice a swing (each time the bob passes the middle).
	_tick_wait -= delta
	if _tick_wait <= 0.0:
		_tick_wait = Regulator.PHASES[0].period / 2.0
		Sfx.play("tick", -6.0, 0.0)
	super._process(delta)


## A point near where Tick started: `side` metres to the right, `up` metres
## up, `back` metres behind him (the level faces -Z).
func _from_start(side: float, up: float, back: float) -> Vector3:
	return _start + Vector3(side, up, back)


## The plate closest to Tick (the one he'll see first).
func _nearest_plate() -> Vector3:
	var best := _boss.global_position
	var best_d := INF
	for p in _boss.plate_positions():
		var d := p.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best
