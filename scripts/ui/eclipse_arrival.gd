class_name EclipseArrival
extends WorldArrival
## Arriving at Eclipse (6-1), after the Stormcaller.
## Plays the first time the world's first level starts (see "story" in
## GameState.LEVELS). WorldArrival stages it; this says what happened, as
## told in LORE.md:
##   - The Stormcaller opened its hands, and the shards of the day flew home.
##     As they fell into place, the sun and the moon met in the sky.
##   - The hour gate set Tick down in the Eclipse: noon and midnight at once,
##     the very moment the clock broke.
##   - Far ahead, the black sun. Something walks in Tick's steps here: the
##     Echo, World 6's boss.


func _init() -> void:
	prev_world = 4


func _lines() -> Dictionary:
	return {
		"sky": [["The Stormcaller opened its hands, and the shards of the day flew home.", 4.4],
			["As they fell into place, the sun and the moon met in the sky.", 4.0]],
		"gate": [["The hour gate set Tick down in the Eclipse: noon and midnight at once.", 4.4]],
		"land": [["It was the very moment the clock broke, held still ever since.", 4.0],
			["Every hour Tick had mended led here.", 3.2]],
		"far": [["And behind him, very quietly, something took a step when he did.", 4.4]],
	}
