class_name ForemanIntro
extends LevelCutscene
## The Foreman's introduction: plays the first time World 4's boss level
## starts (see "story" in GameState.LEVELS). It says who the Foreman is, and
## shows the three things the fight is about: the gold hammer, the crates and
## their belt, and the rewind that beats gold.
##
## The story it tells (see LORE.md, "Clockwork: the Foreman"):
##   1. Tick walks into the foundry, deep inside the Great Clock.
##   2. The Foreman at its anvil: an iron smith with a furnace for a chest.
##   3. Its gold hammer turns whatever it flattens into gold: that's where
##      the Keepers' gold came from.
##   4. The chute and the belt: crates come down, and the belt carries them
##      away from the anvil. Gold can't go back in time; a crate can.
##   5. Back behind Tick: the Foreman raises its hammer. The fight begins.
##
## While it plays the Foreman is `calm`: the hammer rests and no crate comes
## down. The fight starts when you get the controls back.

var _boss: Foreman
var _start := Vector3.ZERO         ## where Tick starts, by the edge of the floor


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as Foreman
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Foreman here: nothing to tell
		_finish()
		return
	var anvil := _boss.to_global(Foreman.ANVIL)
	var chute := _boss.to_global(Foreman.CHUTE)
	# Its chest (the furnace), behind the anvil. (_body is everything but the
	# hammer, with its origin at the boss's own, so it can't say where.)
	var body := _boss.to_global(Vector3(0, 7.0, Foreman.BODY_Z))
	var hammer := _boss._hammer.global_position if _boss._hammer else anvil + Vector3(0, Foreman.REST_Y, 0)

	# 1. Tick walks in, seen from low behind him, the Foreman far ahead.
	# (High enough to see over the front edge of the floor.)
	_dolly(_start + Vector3(1.6, 2.4, 3.2), body, _start + Vector3(1.0, 2.2, 2.2), body + Vector3(0, 0.5, 0), 9.0)
	_fade(_screen.black, 0.0, 1.5)
	_walk_player(Vector3.FORWARD, 0.25, 1.4)
	if not await _wait(0.8): return
	if not await _say("Deep inside the Great Clock, in the foundry where the hours were made, the fires were still burning.", 5.4): return

	# 2. The Foreman, from low on its right: from there the hammer, hanging
	#    over the anvil in front of it, isn't in the way.
	_dolly(anvil + Vector3(8.5, 3.0, 3.2), body, anvil + Vector3(7.0, 2.5, 1.5), body + Vector3(0, 1, 0), 9.0)
	if not await _say("At the anvil stood the Foreman: a smith of iron, with a furnace for a chest.", 4.6): return

	# 3. The gold hammer.
	_dolly(hammer + Vector3(7.0, 2.0, 6.5), hammer + Vector3(0, 1, 0), hammer + Vector3(5.5, 3.5, 5.0), hammer, 8.0)
	if not await _say("Its gold hammer turned whatever it flattened into gold.", 3.8): return
	if not await _say("This was where the Keepers' gold had come from.", 3.4): return

	# 4. The chute and the belt, down to the anvil.
	_dolly(chute + Vector3(-7.0, 1.0, 5.0), chute, chute + Vector3(-6.0, 3.0, 2.0), anvil, 9.0)
	if not await _say("Crates came down the chute, and the belt carried them away from the anvil.", 4.4): return
	if not await _say("But gold can't go back in time. A crate can.", 3.6): return

	# 5. Behind Tick again: the hammer goes up.
	var here := _player.global_position
	_dolly(here + Vector3(1.6, 2.6, 4.0), body, here + Vector3(1.2, 2.4, 3.4), body + Vector3(0, 0.5, 0), 5.0)
	if not await _wait(0.4): return
	if not await _say("The Foreman raised its hammer.", 2.8): return
	Sfx.play("charge", -4.0, 0.0)
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped).
func _cleanup() -> void:
	if _boss:
		_boss.calm = false
