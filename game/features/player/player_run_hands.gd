extends SkeletonModifier3D
## While a Sprint_Pistol / Sprint_Uzi clip plays, the baked right wrist is rolled to the right about the forearm (it sits 80-99 degrees
## from the forearm's axis frame, the shooting stance 72), which turns the gun sideways, and the left hand is open and loose (Vadim).
## The right hand is rolled back about the forearm by WRIST_FIX_DEGREES, to about the stance's roll: more than that, which an earlier
## version did (-35 and a gun steering on top, 40-55 degrees), twists the forearm and elbow skin and looks screwed up (Vadim).
## The left fingers and thumb are curled into a fist (the wrist stays as baked); the weight eases in and out so a change of clip does
## not snap the pose.

const WRIST_FIX_DEGREES := -20.0
const FINGER_CURL_DEGREES := [-80.0, -90.0]
const THUMB_CURL_DEGREES := [-40.0, -40.0]
const EASE_PER_SECOND := 12.0

var player: AnimationPlayer
var _weight := 0.0


func _process_modification() -> void:
	var clip := String(player.current_animation) if player != null else ""
	var wanted := 1.0 if clip.begins_with("Sprint_Pistol") or clip.begins_with("Sprint_Uzi") else 0.0
	_weight = move_toward(_weight, wanted, EASE_PER_SECOND * get_process_delta_time())
	if _weight <= 0.0:
		return
	var skeleton := get_skeleton()
	var hand := skeleton.find_bone("RightHand")
	# A bone's own axis is local Y, so a roll about the forearm is a rotation about Y in the hand's parent space.
	skeleton.set_bone_pose_rotation(hand, Quaternion(Vector3.UP, deg_to_rad(WRIST_FIX_DEGREES) * _weight) * skeleton.get_bone_pose_rotation(hand))
	for i in 2:
		_turn("LeftFingers%d" % (i + 1), Vector3.RIGHT, FINGER_CURL_DEGREES[i])
		_turn("LeftThumb%d" % (i + 1), Vector3.RIGHT, THUMB_CURL_DEGREES[i])


func _turn(bone_name: String, axis: Vector3, degrees: float) -> void:
	var skeleton := get_skeleton()
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var turn := Quaternion(axis, deg_to_rad(degrees) * _weight)
	var pose := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, pose * turn)
