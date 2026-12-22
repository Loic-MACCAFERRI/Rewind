extends MemoryScene
## World 3's memory (3-3): what night used to be. You ran down, somebody
## carried you to bed, and there was a morning.

func _remember() -> bool:
	# Evening: the light goes, and so does Tick's spring.
	_hall.rest(ClockHall.CRANK_SPOT, PI)
	_hall.stand(MemoryHall.TICK_SPOT + Vector3(-1.0, 0, 0), Vector3(1, 0, 0))
	_pan(Vector3(1.6, 1.5, 0.8), Vector3(-2.6, 1.0, -3.4), Vector3(0.9, 1.2, 0.2), Vector3(-2.2, 0.9, -3.4), 6.0)
	create_tween().tween_property(_hall.spot, "light_energy", 0.7, 4.0)
	create_tween().tween_property(_hall.lamp, "light_energy", 0.5, 4.0)
	# Slower and slower, then he stops, bent forward, with a foot in the air.
	_hall.tick.face(Vector3(1, 0, 0))
	_hall.tick.speed = 1.2
	var run_down := create_tween().set_parallel()
	run_down.tween_property(_hall.pivot, "position:x", _hall.pivot.position.x + 1.9, 3.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	run_down.tween_property(_hall.tick, "speed", 0.25, 3.2)
	run_down.chain().tween_callback(func() -> void: _hall.tick.process_mode = Node.PROCESS_MODE_DISABLED)
	run_down.tween_property(_hall.pivot, "rotation:z", -0.16, 0.5).set_trans(Tween.TRANS_SINE)
	if not await _say("By evening, Tick's spring always ran down before his work did.", 4.0): return false
	await _fade(_screen.black, 1.0, 0.5)
	if _done: return false

	# Morning, on the bench.
	_hall.tick.process_mode = Node.PROCESS_MODE_INHERIT
	_hall.spot.light_energy = 2.0
	_hall.lamp.light_energy = 1.8
	_hall.wind_tick()
	_pan(Vector3(1.9, 1.7, 1.6), Vector3(-1.5, 2.2, -2.9), Vector3(1.5, 1.8, 1.2), Vector3(-1.5, 2.2, -2.9), 6.0)
	_fade(_screen.black, 0.0, 0.8)
	return await _say("And every morning, he woke up on the workbench, wound and ready.", 4.4)
