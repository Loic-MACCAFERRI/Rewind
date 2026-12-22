extends MemoryScene
## World 1's memory (1-4): Tick's first minute. He falls over, and he's wound up
## again: his maker was the first one to give him a second chance.

func _remember() -> bool:
	_hall.wind_tick()
	_pan(Vector3(2.0, 2.0, 2.0), Vector3(-1.6, 2.3, -2.9), Vector3(1.5, 1.9, 1.4), Vector3(-1.5, 2.25, -2.9), 5.0)
	if not await _say("The first thing Tick ever saw was the Keeper, winding him up.", 4.0): return false

	# On the floor, on his own feet. Three steps, and down he goes.
	_hall.stop_winding()
	_hall.rest(Vector3(-3.6, 0, -2.6), PI / 2.0)
	_hall.stand(Vector3(-1.6, 0, -1.9), Vector3(1, 0, 0))
	_pan(Vector3(1.6, 1.3, 3.4), Vector3(-1.4, 1.3, -2.2), Vector3(1.8, 1.1, 2.8), Vector3(-1.0, 1.2, -2.2), 7.5)
	_hall.walk(Vector3(-0.2, 0, -1.9), 1.5)
	var fall := create_tween()
	fall.tween_interval(1.5)
	fall.tween_property(_hall.pivot, "rotation:z", -1.45, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(Sfx.play.bind("land", -6.0))
	if not await _say("He took three steps, and fell over.", 2.8): return false

	# The Keeper comes over; the key clicks, and he's up again.
	var come := create_tween()
	come.tween_property(_hall.keeper, "position:x", -1.9, 1.2).set_trans(Tween.TRANS_SINE)
	come.tween_callback(func() -> void: _hall.winding = true)
	come.tween_property(_hall.pivot, "rotation:z", 0.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return await _say("So the Keeper wound him up again.", 3.2)
