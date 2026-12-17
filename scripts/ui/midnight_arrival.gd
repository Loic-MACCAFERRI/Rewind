class_name MidnightArrival
extends WorldArrival
## Arriving at Midnight (3-1), after the Sundial Sentinel.
## Plays the first time the world's first level starts (see "story" in
## GameState.LEVELS). WorldArrival stages it; this says what happened, as
## told in LORE.md:
##   - Beaten with its own shadow, the Sentinel let go of the sun, and it
##     finally set. Its last light ran down the canyon, and night fell.
##   - The hour gate carried Tick on to Midnight, where the moon hasn't moved
##     since the break, and the whole land sleeps.
##   - Far ahead, the moon. Something here keeps the night, and sends out the
##     patrols: the Night Warden, World 3's boss.


func _init() -> void:
	prev_world = 1


func _lines() -> Dictionary:
	return {
		"sky": [["Beaten by its own shadow, the Sentinel let go of the sun.", 4.0],
			["At last, the sun went down, and its last light ran away down the canyon.", 4.8]],
		"gate": [["The hour gate carried Tick on, into the night that followed: Midnight.", 4.6]],
		"land": [["Here, the moon hadn't moved since the clock broke.", 3.6],
			["The whole land lay asleep, and nothing woke up.", 3.6]],
		"far": [["But something was awake. Out in the dark, it was keeping watch.", 4.4]],
	}
