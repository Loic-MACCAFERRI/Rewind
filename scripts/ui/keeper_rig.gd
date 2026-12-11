class_name KeeperRig
extends SkeletonModifier3D
## Moves the Keeper's own clockwork through its skeleton
## (assets/characters/Keeper_rigged.glb): the gear behind its chest window
## spins, the pendulum on its back swings, and its chest leans into the crank.
## ClockHall sets the three numbers below every frame; this applies them.
##
## Why a SkeletonModifier3D and not plain set_bone_pose_rotation() calls from
## _process? The model also plays its "Idle" animation (breathing, a head turn,
## the skirt), and the AnimationPlayer writes bone poses every frame too. Which
## of the two writes last would depend on node order, so the result could
## flicker. Godot runs modifiers *after* the animation, every frame, and throws
## their changes away afterwards, so:
##   - what we set here always wins over the animation;
##   - we never "pile up" rotations frame after frame: each frame starts again
##     from the animated pose.
## The arm IK (a TwoBoneIK3D, set up in ClockHall) and KeeperGrip (the hands)
## are modifiers too. They sit after this one in the skeleton, so the arms
## reach from the already-leaned chest.

var gear_angle := 0.0   ## how far the chest gear has turned (radians)
var swing := 0.0        ## the pendulum's angle (radians, 0 = hanging straight)
var lean := 0.0         ## how far the chest bends forward (radians)

var _gear := -1
var _pendulum := -1
var _chest := -1


func _ready() -> void:
	_find_bones()


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_find_bones()


func _find_bones() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	_gear = skel.find_bone("ChestGear")
	_pendulum = skel.find_bone("Pendulum")
	_chest = skel.find_bone("Chest")


## Called by the skeleton every frame, after the animation. Each bone's pose
## rotation is relative to its parent bone; "rest * spin" means "the rest pose,
## then turned about the bone's *own* axis", which is what a gear on an axle
## or a pendulum on a pin does.
func _process_modification_with_delta(_delta: float) -> void:
	var skel := get_skeleton()
	if skel == null or _gear < 0:
		return
	# The chest gear's axle is the bone's own Y axis (it points out through
	# the chest window). We replace the animation's slow turn with ours.
	var gear_rest := skel.get_bone_rest(_gear).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(_gear, gear_rest * Quaternion(Vector3.UP, gear_angle))
	# The pendulum hangs along its -Y and swings about its own Z axis
	# (side to side, seen from behind).
	var pend_rest := skel.get_bone_rest(_pendulum).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(_pendulum, pend_rest * Quaternion(Vector3.BACK, swing))
	# The chest keeps its idle breathing and bends forward on top of it:
	# turning about +X tips the bone's Y (up) towards +Z, the model's front.
	var chest_now := skel.get_bone_pose_rotation(_chest)
	skel.set_bone_pose_rotation(_chest, chest_now * Quaternion(Vector3.RIGHT, lean))
