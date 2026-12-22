extends MemoryScene
## World 5's memory (5-3): the sunrise he never got to see. The true ending
## keeps this promise: "Come. Let's watch it together."

const DOOR := Vector3(8.4, 0, -3.6)      ## the foot of the stairs up to the top of the clock

func _remember() -> bool:
	_build_stairs()
	_hall.rest(DOOR + Vector3(-3.4, 0, 0.6), PI / 2.0)
	_hall.stand(Vector3(1.6, 0, -2.0), Vector3(1, 0, -0.1))
	_pan(Vector3(-1.4, 1.8, 2.6), Vector3(6.4, 2.6, -3.4), Vector3(0.2, 1.7, 2.0), Vector3(7.0, 2.9, -3.4), 11.0)
	# The Keeper goes up towards the light.
	var climb := create_tween()
	climb.tween_property(_hall.keeper, "position", DOOR + Vector3(-0.9, 0, 0), 2.0).set_trans(Tween.TRANS_SINE)
	climb.tween_property(_hall.keeper, "position", DOOR + Vector3(1.3, 1.2, 0), 2.2).set_trans(Tween.TRANS_SINE)
	if not await _say("Every morning, the Keeper climbed the clock to watch the sun come up.", 4.6): return false
	# Tick trots after it; it turns round on the stairs.
	_hall.walk(DOOR + Vector3(-2.2, 0, 0.5), 2.2)
	var turn := create_tween()
	turn.tween_interval(1.0)
	turn.tween_property(_hall.keeper, "rotation:y", deg_to_rad(-75.0), 1.0).set_trans(Tween.TRANS_SINE)
	return await _say("Once, Tick asked to come too. \"Tomorrow,\" it told him.", 4.6)


## Five steps up to an open door, with the dawn behind it.
func _build_stairs() -> void:
	var stone := MapProps.mat(Color(0.34, 0.3, 0.3), 0.0, 0.0, 0.9)
	for k in 5:
		var h := 0.3 * (k + 1)
		_hall.add_child(MapProps.box(Vector3(0.55, h, 2.4), stone, DOOR + Vector3(0.275 + k * 0.55, h / 2.0, 0)))
	var top := DOOR + Vector3(2.75, 1.5, 0)
	_hall.add_child(MapProps.box(Vector3(0.2, 4.4, 2.2), MapProps.mat(Color(1.0, 0.86, 0.64), 2.2), top + Vector3(0.6, 2.2, 0)))
	for z in [-1.3, 1.3]:
		_hall.add_child(MapProps.box(Vector3(0.7, 4.8, 0.4), stone, top + Vector3(0.5, 2.4, z)))
	_hall.add_child(MapProps.box(Vector3(0.7, 0.5, 3.0), stone, top + Vector3(0.5, 4.7, 0)))
	var light := OmniLight3D.new()
	light.light_color = ClockHall.DAWN
	light.light_energy = 5.0
	light.omni_range = 9.0
	light.position = top + Vector3(-0.8, 2.4, 0)
	_hall.add_child(light)
