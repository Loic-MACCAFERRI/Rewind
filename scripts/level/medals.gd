class_name Medals
## Medal times: finish a level fast enough and it gets bronze, silver or gold.
##
## Nothing about medals is saved: they're worked out from the best time, which
## is. So changing a number here changes everyone's medals at once, and times
## set before medals existed count too.
##
## Where the numbers come from: for each level, the time a run without a
## mistake should take (its length at Tick's 7 m/s, plus the waits for lifts,
## boxes and doors). Gold leaves about 40 % on top of that. Silver is one and a
## half times gold, and bronze two and a half times.
## They're worked out on paper, not from real runs: tune them once people play.

enum { NONE, BRONZE, SILVER, GOLD }

const COLORS := [Color("37466a"), Color("d08c5a"), Color("cdd7ea"), Color("f5b942")]

## Gold for each level, in seconds, in the order of GameState.LEVELS.
const GOLD_TIMES := [
	20, 25, 27, 36, 38,      # First Light
	32, 17, 24, 28, 27,      # High Noon
	18, 15, 44, 28, 33,      # Midnight
	18, 20, 27, 21, 22,      # Clockwork
	20, 20, 21, 19, 23,      # Skyward
	20, 18, 21, 28, 23,      # Eclipse
	90, 90, 90, 90, 90, 90,  # the bosses of worlds 1 to 6
	120,                     # the Keeper of Dawn
]


## The time to beat for a medal, in whole seconds.
static func time_for(level: int, medal: int) -> int:
	return ceili(GOLD_TIMES[level] * [0.0, 2.5, 1.5, 1.0][medal])


## The medal a time is worth. (No time at all, -1, is worth none.)
static func earned(level: int, time: float) -> int:
	if level < 0 or time < 0.0:
		return NONE
	for medal in [GOLD, SILVER, BRONZE]:
		if time <= time_for(level, medal):
			return medal
	return NONE
