class_name WardenIntro
extends LevelCutscene
## The Night Warden's introduction: plays the first time World 3's boss level
## starts (see "story" in GameState.LEVELS). It says who the Warden is, and
## shows the three things the fight is about: its beam, the pillars' shadows
## and the sunset crystals.
##
## The story it tells (see LORE.md, "Midnight: the Night Warden"):
##   1. Tick comes into a walled courtyard at the end of the basalt valley.
##   2. In the middle stands the Night Warden, the Keeper of the Night and of
##      sleep. It keeps everyone asleep so nobody will see the last night.
##   3. Following its beam over the flagstones: it sent the patrols (into
##      every hour: that's why Tick met some long before), and whatever its
##      light touches, it catches.
##   4. A pillar and the long shadow behind it: somewhere to hide.
##   5. The glowing crystal: High Noon's sunset, still caught inside.
##   6. Back to Tick: the beam turns towards him. The fight begins.
##
## While it plays the Warden is `calm`: its beam turns slowly and sees nobody.
## The fight starts when you get the controls back.

var _boss: NightWarden
var _start := Vector3.ZERO         ## where Tick starts, behind a pillar


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as NightWarden
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Warden here: nothing to tell
		_finish()
		return
	var centre := _boss.global_position
	var lantern := _boss.lantern_position()

	# 1. Tick walks in, seen from low behind him, the Warden far ahead.
	_dolly(_start + Vector3(1.4, 0.8, 3.4), lantern, _start + Vector3(0.9, 1.2, 2.0), lantern, 9.0)
	_fade(_screen.black, 0.0, 1.5)
	_walk_player(Vector3.FORWARD, 0.25, 1.4)
	if not await _wait(0.8): return
	if not await _say("At the end of the basalt valley, the path ended in a walled courtyard under the moon.", 4.8): return

	# 2. The Warden, close, from below.
	_dolly(centre + Vector3(5.0, 2.0, 6.0), lantern, centre + Vector3(3.5, 3.0, 4.5), lantern + Vector3(0, 0.5, 0), 9.0)
	if not await _say("In its middle stood the Night Warden: the Keeper of the Night, of the moon and of sleep.", 4.8): return
	if not await _say("As long as everyone slept, no one would see the last night.", 4.2): return

	# 3. High over the courtyard, the beam sweeping the flagstones.
	_dolly(centre + Vector3(-9, 15, 14), centre, centre + Vector3(-13, 13, 8), centre, 9.0)
	if not await _say("It had sent its patrols into every hour, hunting for anything still ticking.", 4.6): return
	if not await _say("And whatever its lantern's light touched, it caught.", 3.6): return

	# 4. A pillar and the shadow behind it (the one Tick hides behind).
	var pillar := Vector3(_start.x, 0, _start.z) * (NightWarden.PILLAR_R / Vector2(_start.x, _start.z).length())
	pillar += Vector3(centre.x, centre.y, centre.z)
	_dolly(pillar + Vector3(3.5, 2.5, 5.0), pillar + Vector3(0, 1, 0), pillar + Vector3(-3.0, 2.0, 5.5), pillar + Vector3(0, 1, 2), 6.0)
	if not await _say("But the old pillars still threw long shadows.", 3.4): return

	# 5. A sunset crystal, glowing on its stand.
	var crystal := _boss.crystal_position(1)
	_dolly(crystal + Vector3(2.5, 1.6, 2.5), crystal + Vector3(0, 1.3, 0), crystal + Vector3(1.6, 1.8, 1.8), crystal + Vector3(0, 1.3, 0), 7.0)
	if not await _say("And round the edge, the Sentinel's sunset still glowed, caught inside three crystals.", 4.8): return

	# 6. Behind Tick again: the beam turns his way.
	var here := _player.global_position
	_dolly(here + Vector3(1.6, 2.2, 5.0), lantern * Vector3(1, 0.4, 1), here + Vector3(1.2, 2.0, 4.2), lantern * Vector3(1, 0.5, 1), 5.0)
	if not await _wait(0.4): return
	if not await _say("The lantern turned. The Warden was watching.", 3.4): return
	Sfx.play("spotted", -2.0, 0.0)
	_shake = 0.08
	create_tween().tween_property(self, "_shake", 0.0, 0.8)
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped).
func _cleanup() -> void:
	if _boss and _boss.calm:
		_boss.calm = false
