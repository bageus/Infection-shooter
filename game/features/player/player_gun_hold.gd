extends RefCounted
## Steers the drawn gun, not the wrist: the baked clips parent the gun to the right hand with their own local transform, so a fixed
## wrist correction leaves the gun turned by whatever the clip adds. This reads the gun's orientation in the body frame (the
## character faces +Z, its left is +X), clamps its pitch / yaw / roll away from the shooting stance, adds a yaw, and writes the hand that gives it.

## The stance (Idle_<gun>): the gun's barrel (+X of its node) points straight along the body's front, measured, same for pistol and uzi.
const STANCE := Basis(Vector3.UP, -PI * 0.5)


## `limits` is (pitch, yaw, roll) in degrees the gun may differ from the stance, `extra_yaw` degrees on top (positive swings it to the
## character's left, negative to its right), `weight` 0..1 blends from the baked pose. The wrist may bend at most `extra_bend` degrees more
## than the clip bends it: the forearm stays as baked, so a gun held straight too far from where the clip points it breaks the wrist.
static func steer(skeleton: Skeleton3D, hand: int, gun: Node3D, limits: Vector3, extra_yaw: float, weight: float, extra_bend: float) -> void:
	# A gun the clip hides is scaled to nothing; there is no orientation to steer.
	if gun == null or weight <= 0.0 or gun.transform.basis.get_scale().x < 0.01:
		return
	var hand_basis := skeleton.get_bone_global_pose(hand).basis.orthonormalized()
	var local := gun.transform.basis.orthonormalized()
	var offset := (hand_basis * local * STANCE.inverse()).get_euler(EULER_ORDER_YXZ)
	var wanted := Vector3(
		clampf(offset.x, -deg_to_rad(limits.x), deg_to_rad(limits.x)),
		clampf(offset.y, -deg_to_rad(limits.y), deg_to_rad(limits.y)) + deg_to_rad(extra_yaw),
		clampf(offset.z, -deg_to_rad(limits.z), deg_to_rad(limits.z)))
	var target := Basis.from_euler(wanted, EULER_ORDER_YXZ) * STANCE * local.inverse()
	var baked := hand_basis.get_rotation_quaternion()
	var goal := target.get_rotation_quaternion()
	var parent_basis := skeleton.get_bone_global_pose(skeleton.get_bone_parent(hand)).basis.orthonormalized()
	var limit := _bend(parent_basis, baked) + extra_bend
	var share := weight
	for step in 8:
		if _bend(parent_basis, baked.slerp(goal, share)) <= limit:
			break
		share *= 0.7
	skeleton.set_bone_pose_rotation(hand, (parent_basis.inverse() * Basis(baked.slerp(goal, share))).get_rotation_quaternion())


## Degrees the hand leans away from the forearm's own axis (local Y), the roll about that axis left out.
static func _bend(parent_basis: Basis, hand: Quaternion) -> float:
	var local := (parent_basis.inverse() * Basis(hand)).get_rotation_quaternion()
	var twist := Quaternion(0.0, local.y, 0.0, local.w)
	if twist.length_squared() < 0.000001:
		return rad_to_deg(local.get_angle())
	return rad_to_deg((local * twist.normalized().inverse()).get_angle())


## The gun node the clip names ("Sprint_Pistol" -> Weapon_Pistol), or null.
static func gun_of(skeleton: Skeleton3D, clip: String) -> Node3D:
	return skeleton.get_node_or_null("RightHand/Weapon_" + clip.get_slice("_", 1)) as Node3D


## Swings the whole arm (upper arm, forearm, hand and gun as one) about the vertical through the shoulder: degrees, positive to the
## character's left, negative to its right. The wrist keeps its bend, so nothing twists.
static func swing_arm(skeleton: Skeleton3D, arm: int, degrees: float) -> void:
	if absf(degrees) < 0.01:
		return
	var global := skeleton.get_bone_global_pose(arm).basis.orthonormalized()
	var parent_basis := skeleton.get_bone_global_pose(skeleton.get_bone_parent(arm)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(arm, (parent_basis.inverse() * Basis(Vector3.UP, deg_to_rad(degrees)) * global).get_rotation_quaternion())
