extends MemoryScene
## World 2's memory (2-3, Noon Spire): what noon used to be. One minute, and
## then it was over. (In High Noon it's been that minute ever since.)

func _remember() -> bool:
	# Both of them small, from behind, under the glowing face: its hands come
	# together at twelve as the bell rings.
	_hall._hand_angle = -0.08
	_hall.rest(Vector3(1.3, 0, 0.4), PI)
	_hall.stand(Vector3(-2.6, 0, 0.6), Vector3(1, 0, 0))
	_hall.walk(Vector3(-0.6, 0, 0.6), 1.8)
	_pan(Vector3(-1.2, 1.0, 10.4), Vector3(0, 5.0, -5.0), Vector3(-0.8, 1.0, 9.4), Vector3(0, 5.3, -5.0), 11.0)
	for k in 6:
		get_tree().create_timer(1.6 + k * 0.7).timeout.connect(_ring)
	if not await _say("At noon, the whole clock rang.", 2.8): return false
	_hall.tick.face(Vector3(0.1, 0, -1))        # he looks up at the clock too
	return await _say("The Keeper always stopped its work for one minute, to listen. So Tick stopped too.", 5.2)


func _ring() -> void:
	if not _done:
		Sfx.play("chime", -8.0, 0.0)
