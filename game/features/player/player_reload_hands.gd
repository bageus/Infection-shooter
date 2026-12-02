extends SkeletonModifier3D
## The baked reload clips hold the gun off the shooting stance (the pistol clip pitches it up about 11 degrees, yaws and rolls it about 15)
## while the left hand fetches the spare magazine (Vadim: the pistol stays turned sideways and points up). While Reload_Pistol / Reload_Uzi
## plays, the gun is held exactly in its stance (see player_gun_hold.gd), and between the grab (spare magazine appears, GRAB_START) and
## the insert (INSERT_TIME) the whole arm swings TURN_DEGREES to the character's right, then eases back to straight as the left hand is at the grip.
## The baked clip also brings the left hand up through the slide on its way to the grip (Vadim): the left wrist is kept at or below its
## stance height (LEFT_CEILING relative to the right wrist), lowering only (a hand that is lower stays exactly as baked), with
## no move forward; the arm is solved as a two-bone chain.

const GUN_HOLD := preload("res://game/features/player/player_gun_hold.gd")
const HOLD_IN := Vector2(0.1, 0.5)
const HOLD_OUT := Vector2(2.9, 3.3)
## Yaw of the gun at the grab, to the character's right (a negative yaw in the body frame, where +X is its left).
const TURN_DEGREES := 10.0
## The wrist may bend this many degrees more than the baked clip bends it (the pistol clip bends it 31, the stance 16): the forearm stays as baked, a wrist bent further looks broken (Vadim).
const MAX_EXTRA_BEND := 7.0
const GRAB_START := 1.5
const GRAB_END := 2.3
const INSERT_TIME := 2.8
const RETURN_END := 3.3
## Left wrist height relative to the right wrist in Idle_Pistol (skeleton space): the stance height, measured; the wrist never rises above it.
const LEFT_CEILING := -0.05
const EASE_PER_SECOND := 12.0

var player: AnimationPlayer
var _weight := 0.0
var _gun: Node3D
var _time := 0.0


func _process_modification() -> void:
	var clip := String(player.current_animation) if player != null else ""
	var wanted := clip == "Reload_Pistol" or clip == "Reload_Uzi"
	_weight = move_toward(_weight, 1.0 if wanted else 0.0, EASE_PER_SECOND * get_process_delta_time())
	if _weight <= 0.0:
		return
	if wanted:
		_time = player.current_animation_position
	var time := _time
	var turn := smoothstep(GRAB_START, GRAB_END, time) - smoothstep(INSERT_TIME, RETURN_END, time)
	var hold := smoothstep(HOLD_IN.x, HOLD_IN.y, time) - smoothstep(HOLD_OUT.x, HOLD_OUT.y, time)
	var skeleton := get_skeleton()
	var hand := skeleton.find_bone("RightHand")
	if hand < 0:
		return
	if wanted:
		_gun = GUN_HOLD.gun_of(skeleton, clip)
	_lower_left_wrist(skeleton, hand)
	GUN_HOLD.steer(skeleton, hand, _gun, Vector3.ZERO, 0.0, hold * _weight, MAX_EXTRA_BEND)
	GUN_HOLD.swing_arm(skeleton, skeleton.find_bone("RightArm"), -TURN_DEGREES * turn * _weight)


func _lower_left_wrist(skeleton: Skeleton3D, right_hand: int) -> void:
	var arm := skeleton.find_bone("LeftArm")
	var forearm := skeleton.find_bone("LeftForeArm")
	var hand := skeleton.find_bone("LeftHand")
	if arm < 0 or forearm < 0 or hand < 0:
		return
	var shoulder := skeleton.get_bone_global_pose(arm)
	var elbow := skeleton.get_bone_global_pose(forearm)
	var wrist := skeleton.get_bone_global_pose(hand)
	var ceiling := skeleton.get_bone_global_pose(right_hand).origin.y + LEFT_CEILING
	var drop := (wrist.origin.y - ceiling) * _weight
	if drop <= 0.0:
		return
	var upper := elbow.origin - shoulder.origin
	var lower := wrist.origin - elbow.origin
	var to_target := wrist.origin - Vector3(0.0, drop, 0.0) - shoulder.origin
	var reach := clampf(to_target.length(), absf(upper.length() - lower.length()) + 0.001, upper.length() + lower.length() - 0.001)
	var axis := to_target.normalized()
	# The elbow keeps the side it bends to in the clip.
	var side := upper - axis * upper.dot(axis)
	side = side.normalized() if side.length() > 0.0001 else Vector3.UP.cross(axis).normalized()
	var along := (upper.length_squared() - lower.length_squared() + reach * reach) / (2.0 * reach)
	var new_elbow := shoulder.origin + axis * along + side * sqrt(maxf(upper.length_squared() - along * along, 0.0))
	var new_wrist := shoulder.origin + axis * reach
	_set_global_basis(skeleton, arm, Basis(Quaternion(upper.normalized(), (new_elbow - shoulder.origin).normalized())) * shoulder.basis)
	_set_global_basis(skeleton, forearm, Basis(Quaternion(lower.normalized(), (new_wrist - new_elbow).normalized())) * elbow.basis)
	_set_global_basis(skeleton, hand, wrist.basis)


## Sets a bone's global orientation by writing the local rotation under its already updated parent.
func _set_global_basis(skeleton: Skeleton3D, bone: int, global_basis: Basis) -> void:
	var parent_basis := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * global_basis.orthonormalized()).get_rotation_quaternion())
