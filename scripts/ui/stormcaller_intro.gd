class_name StormcallerIntro
extends LevelCutscene
## The Stormcaller's introduction: plays the first time World 5's boss level
## starts (see "story" in GameState.LEVELS). It says what the Stormcaller is,
## and shows the three things the fight is about: the shard of the day, the
## climb up to it, and the rewind that carries Tick back through the boss.
##
## The story it tells (see LORE.md, "Skyward: the Stormcaller"):
##   1. Tick walks onto the arena; high above, a shard of the day.
##   2. Following the Stormcaller round the sky: it caught every shard it
##      could and holds them up with its winds. It isn't cruel; it just
##      can't bear to let one fall.
##   3. The climb: touch the shard, and it snatches it back and throws you
##      off the sky. But a rewind carries you back the way you came, straight
##      through it.
##   4. Back behind Tick: thunder. The fight begins.
##
## While it plays the Stormcaller is `calm`: it circles, the shard shows up,
## but there's no lightning and the shard can't be taken.

var _boss: Stormcaller
var _start := Vector3.ZERO         ## where Tick starts
var _follow := false               ## shot 2: the camera follows the Stormcaller round


func _setup() -> void:
	_boss = get_tree().get_first_node_in_group("boss") as Stormcaller
	if _boss:
		_boss.calm = true
	_start = _player.global_position


func _run() -> void:
	if _boss == null:                  # no Stormcaller here: nothing to tell
		_finish()
		return
	var centre := _boss.global_position
	var shard := _boss.to_global(_boss.shard_spot())

	# 1. Tick walks in, seen from low behind him, looking up at the shard.
	_dolly(_start + Vector3(1.2, 0.8, 3.2), shard, _start + Vector3(0.8, 1.0, 2.2), shard + Vector3(0, 1, 0), 9.0)
	_fade(_screen.black, 0.0, 1.5)
	_walk_player(Vector3.FORWARD, 0.25, 1.4)
	if not await _wait(0.8): return
	if not await _say("Above the clouds, the shards of the broken day drifted on the wind.", 4.4): return

	# 2. The Stormcaller, followed round the sky (see _process).
	_follow = true
	if not await _say("The Stormcaller had caught every one it could, and held them up with its winds.", 4.8): return
	if not await _say("It wasn't cruel. It just couldn't bear to let a single piece fall.", 4.2): return
	_follow = false

	# 3. The climb up to the shard.
	_dolly(centre + Vector3(-10, 3, 10), shard, centre + Vector3(-7, 8, 8), shard, 11.0)
	if not await _say("Climb up to a shard, and it would snatch it back...", 3.4): return
	if not await _say("...and its wind would throw you off the sky.", 3.0): return
	if not await _say("But a rewind carries you back the way you came: straight through it.", 4.2): return

	# 4. Behind Tick again: thunder.
	var here := _player.global_position
	var it := _boss._body.global_position
	_dolly(here + Vector3(1.6, 2.2, 5.0), it, here + Vector3(1.2, 2.0, 4.2), it, 5.0)
	if not await _wait(0.4): return
	Sfx.play("boom", -2.0, 0.0)
	_shake = 0.08
	create_tween().tween_property(self, "_shake", 0.0, 0.8)
	if not await _say("Thunder rolled. The Stormcaller had seen him.", 3.4): return
	await _hand_over(2.4)


## The fight starts as you get the controls (also when skipped).
func _cleanup() -> void:
	if _boss:
		_boss.calm = false


## In shot 2 the camera stays a little way in from the Stormcaller, on the
## arena's side, and keeps it in the middle of the picture as it circles.
func _process(delta: float) -> void:
	if _follow and not _done and _boss:
		var it := _boss._body.global_position
		var inward := (_boss.global_position - it) * Vector3(1, 0, 1)
		var eye := it + inward.normalized() * 11.0 + Vector3(0, -1.5, 0)
		_cam_xf = _cam_xf.interpolate_with(_look(eye, it), 1.0 - exp(-3.0 * delta))
	super._process(delta)
