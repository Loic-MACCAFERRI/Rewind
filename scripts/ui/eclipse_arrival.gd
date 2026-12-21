class_name EclipseArrival
extends WorldArrival
## Arriving at Eclipse (6-1), after the Stormcaller.
## Plays the first time the world's first level starts (see "story" in
## GameState.LEVELS). WorldArrival stages it; this says what happened, as
## told in LORE.md:
##   - The Stormcaller opened its hands, and the shards of the day flew home.
##     As they fell into place, they uncovered the one moment still missing:
##     the break itself (the black sun of the opening).
##   - The hour gate set Tick down in the Eclipse: noon and midnight at once,
##     the very moment the clock broke.
##   - A clue: the one who broke the clock is still there, a shadow at the
##     crank. This time it has its crest, and Tick's story showed who wears it.
##   - Far ahead, the black sun. Something walks in Tick's steps here: the
##     Echo, World 6's boss.


func _init() -> void:
	prev_world = 4


func _lines() -> Dictionary:
	return {
		"sky": [["The Stormcaller opened its hands, and the shards of the day flew home.", 4.4],
			["As they fell into place, they uncovered the one moment still missing.", 4.4]],
		"gate": [["The hour gate set Tick down in the Eclipse: noon and midnight at once.", 4.4]],
		"land": [["It was the very moment the clock broke, held still ever since.", 4.0]],
		"clue": [["And someone was still standing at the crank.", 3.8]],
		"far": [["And behind him, three seconds late, something took a step.", 4.4]],
	}


## The moment of the break, frozen: the Keeper at its crank, as a black shape
## against the red sky. (Its own model this time, crest and all.)
func _show_clue(here: Vector3) -> void:
	var at := here + Vector3(-1.6, 0.0, -3.2)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.albedo_color = Color(0.02, 0.0, 0.015)
	var keeper := ClockHall.KEEPER_MODEL.instantiate() as Node3D
	_clue.add_child(keeper)
	keeper.global_position = at
	keeper.rotation.y = deg_to_rad(90.0)           # side on: facing its crank
	var crank := _crank()
	_clue.add_child(crank)
	crank.global_position = at + Vector3(1.75, 0.0, 0.0)
	crank.scale = Vector3.ONE * 1.7
	crank.rotation.y = deg_to_rad(-35.0)
	for m: MeshInstance3D in _clue.find_children("*", "MeshInstance3D", true, false):
		m.material_override = shade
	Sfx.play("tick", 0.0, 0.0)
	_dolly(here + Vector3(-1.3, 0.9, 3.4), at + Vector3(0.9, 2.1, 0), here + Vector3(-1.0, 0.8, 2.5), at + Vector3(0.9, 2.2, 0), 5.5)


func _hide_clue() -> void:
	if is_instance_valid(_clue) and not _done:
		Sfx.play("tick", 2.0, 0.0)
	super._hide_clue()
