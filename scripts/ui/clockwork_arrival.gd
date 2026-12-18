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
##   - Far ahead, the giant gears. Someone still runs the machine, and
##     everything it touches comes out gold: the Foreman, World 4's boss.


func _init() -> void:
	prev_world = 2


func _lines() -> Dictionary:
	return {
		"sky": [["Full of the sunset's light, the Warden's lantern went out, and the dark lifted.", 4.8],
			["Behind it, Tick could hear something: gears, turning.", 3.6]],
		"gate": [["The hour gate carried him back into the Great Clock, deep in its works, where the hours were made.", 4.8]],
		"land": [["Belts, sweepers, molten metal: the machine was still running.", 4.0],
			["Nobody had told it the clock was broken.", 3.2]],
		"far": [["And somewhere deep inside, someone was still at work, turning everything to gold.", 4.8]],
	}
