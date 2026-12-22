extends MemoryScene
## World 6's memory (6-3): the evening before the clock broke. The Keeper has
## already decided. It says good night; its answer comes at the very end of the
## game: "Good morning, Tick."

func _remember() -> bool:
	_hall.wind_tick()
	_hall.lamp.light_energy = 0.7
	_pan(Vector3(3.0, 1.9, 2.6), Vector3(-1.5, 2.2, -2.9), Vector3(1.8, 1.8, 1.5), Vector3(-1.5, 2.2, -2.9), 6.0)
	if not await _say("On the last evening, the Keeper wound Tick's key for a long, long time.", 4.2): return false
	# The key stops. Close on the two of them, almost in the dark.
	_hall.winding = false
	create_tween().tween_property(_hall.spot, "light_energy", 0.8, 5.0)
	_pan(Vector3(0.6, 1.9, -0.9), Vector3(-1.7, 2.5, -2.9), Vector3(0.4, 1.9, -1.1), Vector3(-1.7, 2.45, -2.9), 6.0)
	return await _say("\"Good night, little one,\" it said. It had never said that before.", 4.6)
