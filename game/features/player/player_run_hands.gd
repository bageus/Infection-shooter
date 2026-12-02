extends SkeletonModifier3D
## While a Sprint_Pistol / Sprint_Uzi clip plays, the baked arm swing turns the gun across the body and rolls it sideways (Vadim),
## and the left hand is open and loose. The gun is held within GUN_LIMITS of its shooting stance (pitch, yaw, roll degrees) whatever
## the arm does, and the left fingers and thumb are curled into a fist (the wrist stays as baked); the weight eases in and out so a
## change of clip does not snap the pose.

const GUN_HOLD := preload("res://game/features/player/player_gun_hold.gd")
const GUN_LIMITS := Vector3(35.0, 20.0, 25.0)
const MAX_EXTRA_BEND := 8.0
## The wrist roll about the forearm that turned the gun sideways in the baked swing, which Vadim accepted as the base of the hand pose.
const WRIST_FIX_DEGREES := -35.0
const FINGER_CURL_DEGREES := [-80.0, -90.0]
const THUMB_CURL_DEGREES := [-40.0, -40.0]
const EASE_PER_SECOND := 12.0

var player: AnimationPlayer
var _weight := 0.0
var _gun: Node3D


func _process_modification() -> void:
	var clip := String(player.current_animation) if player != null else ""
	var wanted := 1.0 if clip.begins_with("Sprint_Pistol") or clip.begins_with("Sprint_Uzi") else 0.0
	_weight = move_toward(_weight, wanted, EASE_PER_SECOND * get_process_delta_time())
	if _weight <= 0.0:
		return
	var skeleton := get_skeleton()
	if wanted > 0.0:
		_gun = GUN_HOLD.gun_of(skeleton, clip)
	# A bone's own axis is local Y, so a roll about the forearm is a rotation about Y in the hand's parent space.
	var hand := skeleton.find_bone("RightHand")
	skeleton.set_bone_pose_rotation(hand, Quaternion(Vector3.UP, deg_to_rad(WRIST_FIX_DEGREES) * _weight) * skeleton.get_bone_pose_rotation(hand))
	GUN_HOLD.steer(skeleton, hand, _gun, GUN_LIMITS, 0.0, _weight, MAX_EXTRA_BEND)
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
