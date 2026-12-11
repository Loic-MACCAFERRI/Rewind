extends Node3D
## Prints the Keeper's arm joints on every frame while it turns the crank,
## to find jumps (a joint turning a lot between two frames) and stretches
## (the wrist not reaching its target). Run with a fixed frame rate:
##   Godot --headless --path . res://tests/keeper_arm_log.tscn --fixed-fps 30 --quit-after 240

var _hall: ClockHall
var _skel: Skeleton3D
var _frame := 0
var _last := {}


func _ready() -> void:
	_hall = ClockHall.new()
	add_child(_hall)
	if OS.get_cmdline_user_args().has("fast"):
		_hall.frenzy = 0.8
	_skel = _hall.keeper.find_child("Skeleton3D", true, false) as Skeleton3D
	_skel.skeleton_updated.connect(_log)


func _log() -> void:
	_frame += 1
	var line := "%3d crank=%4.0f" % [_frame, rad_to_deg(fposmod((_hall._handle.get_parent() as Node3D).rotation.z, TAU))]
	for i in 2:
		var side := "Left" if i == 0 else "Right"
		var up := _pose(side + "UpperArm")
		var low := _pose(side + "LowerArm")
		var hand := _pose(side + "Hand")
		var elbow := rad_to_deg(up.basis.y.angle_to(low.basis.y))
		var wrist := hand.origin.distance_to(_hall._wrists[i].global_position)
		# How much each bone turned since the last frame (degrees).
		var turns := []
		for b in [side + "UpperArm", side + "LowerArm", side + "Hand"]:
			var q := _pose(b).basis.get_rotation_quaternion()
			turns.append(rad_to_deg(q.angle_to(_last.get(b, q))))
			_last[b] = q
		# The wrist, in two parts: how far the hand bends away from the
		# forearm's line (that shows), and how far it rolls round it (the
		# forearm is a round tube, so that hardly shows).
		var bend := rad_to_deg(low.basis.y.angle_to(hand.basis.y))
		var roll := rad_to_deg(low.basis.z.slide(low.basis.y.normalized()).signed_angle_to(hand.basis.z.slide(low.basis.y.normalized()), low.basis.y.normalized()))
		line += " | %s elbow=%5.1f bend=%5.1f roll=%6.1f miss=%.2f turn up/low/hand=%5.1f %5.1f %5.1f" % [side[0], elbow, bend, roll, wrist, turns[0], turns[1], turns[2]]
	print(line)


func _pose(bone: String) -> Transform3D:
	return _skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone(bone))
