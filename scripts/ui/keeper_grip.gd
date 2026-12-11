class_name KeeperGrip
extends SkeletonModifier3D
## Closes the Keeper's hands round the crank's bar. It runs *after* the arm IK
## (a TwoBoneIK3D), which only brings each wrist to its spot: on its own the
## hand would keep pointing wherever the forearm points (often straight into
## the bar). So this modifier:
##   1. rolls each forearm about its own length to line up with the hand
##      (see below);
##   2. turns each hand to the angle ClockHall asks for (`hands`): palm on
##      the bar, fingers running round it;
##   3. bends each finger joint so the finger follows a circle round the bar,
##      instead of going through it.
##
## Why roll the forearm? The IK only decides where each arm *points*, not how
## it is rolled about its own length. If we then turned the hand on its own,
## the hand could end up rolled half a turn from its forearm, and the skinned
## mesh round the wrist would wring like a twisted towel. Rolling a bone about
## its own length doesn't move anything at its end (the wrist stays on the
## IK's target), so we give that roll to the forearm instead; the twist then
## sits in the elbow, which is a ball joint, where it doesn't show.
## Like KeeperRig, its changes are redone every frame on top of the animation
## (see keeper_rig.gd for why skeleton modifiers are used).

## The two hand bones' world rotations, left then right. In the Keeper's
## bones, a hand's +Y runs from the wrist to the knuckles and its +Z is the
## palm side (that's where the fingers curl to).
var hands: Array[Basis] = [Basis(), Basis()]
## How far each finger joint bends, from a flat hand (radians). ClockHall
## works these out from the bar's size (see ClockHall._finger_curls).
var curl_proximal := 0.0
var curl_intermediate := 0.0

var _hands := PackedInt32Array()      ## LeftHand, RightHand
var _hand_rest: Array[Quaternion] = [] ## each hand's rest rotation relative to its forearm
var _proximal := PackedInt32Array()   ## the first joint of each finger (knuckle)
var _intermediate := PackedInt32Array() ## the second joint of each finger


func _ready() -> void:
	_find_bones()


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_find_bones()


func _find_bones() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	_hands = [skel.find_bone("LeftHand"), skel.find_bone("RightHand")]
	_hand_rest.clear()
	for h in _hands:
		_hand_rest.append(skel.get_bone_rest(h).basis.get_rotation_quaternion())
	_proximal.clear()
	_intermediate.clear()
	for b in skel.get_bone_count():
		var bone := skel.get_bone_name(b)
		if bone.ends_with("Proximal"):
			_proximal.append(b)
		elif bone.ends_with("Intermediate"):
			_intermediate.append(b)


func _process_modification_with_delta(_delta: float) -> void:
	var skel := get_skeleton()
	if skel == null or _hands.is_empty():
		return
	# A bone's pose rotation is relative to its parent bone, and
	# get_bone_global_pose() gives it in the skeleton's space.
	var skel_basis := skel.global_basis.orthonormalized()
	for i in _hands.size():
		var lower := skel.get_bone_parent(_hands[i])
		var want := (skel_basis.inverse() * hands[i]).get_rotation_quaternion()   # the hand, in skeleton space
		# 1. The forearm we'd like: the one that holds the wanted hand at its
		#    rest angle. From the turn between it and the forearm we have, we
		#    keep only the part about the forearm's own length (its Y axis):
		#    the "twist" of a swing-twist split. For a quaternion (x, y, z, w)
		#    in the bone's own space, that part is (0, y, 0, w), normalised.
		var forearm := skel.get_bone_global_pose(lower).basis.get_rotation_quaternion()
		var turn := forearm.inverse() * (want * _hand_rest[i].inverse())
		var twist := Quaternion(0.0, turn.y, 0.0, turn.w)
		if twist.length() > 0.0001:
			skel.set_bone_pose_rotation(lower, skel.get_bone_pose_rotation(lower) * twist.normalized())
		# 2. The hand: undo the parent's rotation (the forearm, as now rolled)
		#    and the skeleton's own (the Keeper's turn in the world):
		#        world = skeleton * forearm * hand  =>  hand = forearm^-1 * skeleton^-1 * world
		forearm = skel.get_bone_global_pose(lower).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(_hands[i], forearm.inverse() * want)
	# 3. The fingers bend about their own X axis, towards the palm. The model
	#    already bends them a little at rest, so we set the bend outright from
	#    the rest pose (rest * bend), and take away what the rest already has.
	for b in _proximal:
		_bend(skel, b, curl_proximal)
	for b in _intermediate:
		_bend(skel, b, curl_intermediate)


func _bend(skel: Skeleton3D, bone: int, angle: float) -> void:
	var rest := skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	var already := rest.get_euler().x
	skel.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, angle - already))
