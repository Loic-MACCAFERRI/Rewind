class_name SkywardArrival
extends WorldArrival
## Arriving at Skyward (5-1), after the Foreman.
## Plays the first time the world's first level starts (see "story" in
## GameState.LEVELS). WorldArrival stages it; this says what happened, as
## told in LORE.md:
##   - The Foreman's hammer broke and its furnace went cold: the machine
##     stopped making gold.
##   - The hour gate carried Tick up and out of the clock, above the clouds,
##     where the shards of the broken day drift.
##   - Far ahead, the islands in the sky. Something gathers the shards and
##     won't let one fall: the Stormcaller, World 5's boss.


func _init() -> void:
	prev_world = 3


func _lines() -> Dictionary:
	return {
		"sky": [["With its hammer broken and its furnace cold, the machine stopped making gold.", 4.6],
			["For the first time since the break, the clock was quiet.", 3.6]],
		"gate": [["The hour gate carried Tick up, out of the clock, and above the clouds.", 4.4]],
		"land": [["Up here drifted the shards of the broken day, held up by the wind.", 4.4],
			["Some blinked in and out, only half in the present.", 3.6]],
		"far": [["Something was gathering them, far out in the storm, and it wouldn't let a single one fall.", 5.2]],
	}
