class_name ClockworkArrival
extends WorldArrival
## Arriving at Clockwork (4-1), after the Night Warden.
## Plays the first time the world's first level starts (see "story" in
## GameState.LEVELS). WorldArrival stages it; this says what happened, as
## told in LORE.md:
##   - With the sunset in its lantern, the Warden's light went out, and the
##     dark lifted a little. Behind it, Tick heard gears.
##   - The hour gate carried him INSIDE the Great Clock, where the hours are
##     made. The belts, the sweepers and the molten metal are still running.
##   - A clue: the crank itself, worn by ONE pair of hands. Whoever broke the
##     clock was no stranger to it.
##   - Far ahead, the giant gears. Someone still runs the machine, and
##     everything it touches comes out gold: the Foreman, World 4's boss.


func _init() -> void:
	prev_world = 2


func _lines() -> Dictionary:
	return {
		"sky": [["Full of the sunset's light, the Warden's lantern went out, and the dark lifted.", 4.8],
			["Behind it, Tick could hear something: gears, turning.", 3.6]],
		"gate": [["The hour gate carried him back into the Great Clock, deep in its works, where the hours were made.", 4.8]],
		"land": [["Belts, sweepers, molten metal: the machine was still running.", 4.0]],
		"clue": [["In the works lay a crank, worn smooth by one pair of hands. It was jammed backwards.", 5.2]],
		"far": [["And somewhere deep inside, someone was still at work, turning everything to gold.", 4.8]],
	}


## The crank, beside Tick's way, close up.
func _show_clue(here: Vector3) -> void:
	var crank := _crank()
	_clue.add_child(crank)
	crank.global_position = here + Vector3(1.5, 0.0, -0.8)
	crank.rotation.y = -0.5
	var at := crank.global_position + Vector3(0, 0.85, 0)
	# The sun is behind it here: a small lamp on our side, or it's only a shape.
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 2.5
	lamp.omni_range = 5.0
	_clue.add_child(lamp)
	lamp.global_position = at + Vector3(-0.8, 1.2, 2.0)
	_dolly(at + Vector3(-0.4, 0.7, 2.6), at, at + Vector3(0.1, 0.45, 1.8), at, 6.5)
