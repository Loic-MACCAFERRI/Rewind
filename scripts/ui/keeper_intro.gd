class_name KeeperIntro
extends LevelCutscene
## The Keeper of Dawn makes its case, before the last fight (World 7). The
## fake ending closed on "Come up here. I'll show you why": this is the why.
##
## It's the only boss introduction where the BOSS speaks instead of the
## narrator. The others tell you what a boss is; this one is somebody, asking
## Tick not to do what he came to do. It matters that it comes BEFORE the fight:
## you have to know what winding those keys will cost while you wind them.
##   - the great spring was running down: every winding held a little less;
##   - one night it would stop, for good;
##   - so it stopped the hours, to keep that night from ever coming;
##   - and it asks Tick to stay.
## What it doesn't say yet is what it did to the mornings. It only sees that
## at the end (EndingScene's true ending).
##
## KeeperOfDawn.calm holds its hands still meanwhile.

var _boss: KeeperOfDawn
var _start := Vector3.ZERO


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as KeeperOfDawn
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Keeper here: nothing to tell
		_finish()
		return
	var centre := _boss.global_position
	var face := centre + Vector3(0, 3.1, 0)            # its lit face, under the hood

	# 1. Out of the white the beam of gold ended in: behind Tick, small, with
	#    the Keeper standing over him.
	_screen.white.color.a = 1.0
	_screen.black.color.a = 0.0
	_dolly(_start + Vector3(1.6, 0.9, 3.4), face, _start + Vector3(1.0, 1.2, 1.6), face, 9.0)
	_fade(_screen.white, 0.0, 1.6)
	if not await _wait(1.2): return
	if not await _say("\"The great spring was running down, little one. Every winding held less than the last.\"", 5.0): return

	# 2. One of the great keys, standing still, with the sky it's holding back.
	var key := _boss.active_key().global_position
	_dolly(key + Vector3(3.6, 1.2, 3.4), key + Vector3(0, 1.4, 0), key + Vector3(2.8, 0.9, 3.8), key + Vector3(0, 1.9, 0), 6.0)
	if not await _say("\"One night it would stop, and no dawn would come after it.\"", 4.2): return

	# 3. Close on the Keeper, from below.
	_dolly(centre + Vector3(2.3, 1.7, 4.6), face, centre + Vector3(1.5, 1.9, 3.8), face + Vector3(0, 0.1, 0), 6.0)
	if not await _say("\"If the hours never move, the last one never comes.\"", 4.2): return

	# 4. From over the Keeper's shoulder: little Tick, at the edge of the face,
	#    and all that sky behind him.
	_dolly(centre + Vector3(-1.9, 4.3, -2.6), _start + Vector3(0, 0.6, 0), centre + Vector3(-1.6, 3.9, -1.9), _start + Vector3(0, 0.8, 0), 7.0)
	if not await _say("\"Leave the keys alone. Stay here, where it's always almost morning.\"", 5.0): return

	# 5. Tick looks at the first key instead. It answers him.
	Sfx.play("chime", -6.0)
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped).
func _cleanup() -> void:
	if _boss:
		_boss.calm = false
