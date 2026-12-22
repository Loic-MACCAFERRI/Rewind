extends MemoryScene
## World 4's memory (4-3): the great spring's key, the one job Tick didn't have.
## The Keeper never told him why it came back to it sooner every time: the
## spring was failing. (He learns it on top of the clock, from the same keys.)

const KEY_AT := Vector3(2.2, 0, -2.6)

func _remember() -> bool:
	var handle := _build_key()
	_hall.tend(handle, KEY_AT + Vector3(-1.05, 0, -0.5), deg_to_rad(65.0))
	_hall.stand(Vector3(-1.5, 0, 0.3), Vector3(1, 0, -0.9))
	# Over Tick's shoulder: he watches from a way off, then comes closer.
	_pan(Vector3(-1.6, 1.7, 4.2), Vector3(1.1, 1.5, -2.6), Vector3(-1.0, 1.6, 3.4), Vector3(1.2, 1.6, -2.6), 11.0)
	var turn := create_tween().set_loops(9)
	turn.tween_property(handle, "rotation:z", TAU / 8.0, 0.8).as_relative().set_trans(Tween.TRANS_SINE)
	turn.tween_callback(Sfx.play.bind("grind", -16.0))
	turn.tween_interval(0.25)
	if not await _say("There was one key Tick was never allowed to touch.", 3.4): return false
	_hall.walk(Vector3(-0.7, 0, -0.5), 1.6)
	return await _say("The Keeper wound it alone. And every time, it came back to it a little sooner.", 5.0)


## The great spring's key: like the one on Tick's back, taller than he is. The
## returned node is the part that turns.
func _build_key() -> Node3D:
	var brass := MapProps.mat(Color(0.75, 0.56, 0.3), 0.0, 0.7, 0.3)
	var iron := MapProps.mat(Color(0.24, 0.21, 0.22), 0.0, 0.6, 0.45)
	_hall.add_child(MapProps.cyl(0.5, 0.2, iron, KEY_AT + Vector3(0, 0.1, 0)))
	_hall.add_child(MapProps.cyl(0.13, 1.7, iron, KEY_AT + Vector3(0, 0.95, 0)))
	var handle := Node3D.new()
	handle.position = KEY_AT + Vector3(0, 1.8, 0.15)
	_hall.add_child(handle)
	for side in [-1.0, 1.0]:
		var loop := MapProps.ring(0.4, 0.1, brass, Vector3(side * 0.42, 0, 0))
		loop.rotation.x = PI / 2.0
		handle.add_child(loop)
	return handle
