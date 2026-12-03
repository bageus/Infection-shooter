extends SceneTree
## The reload and sprint hand modifiers steer the drawn gun itself (Vadim: the pistol stayed turned sideways and the left hand came up
## through the slide). Measured after every modifier ran, in the body frame (it faces +Z, its left is +X).

const PLAYER := preload("res://game/features/player/public/player.tscn")
var _skeleton: Skeleton3D
var _gun: Node3D
var _left_height := 0.0
var _right_height := 0.0
var _pose := Vector3.ZERO # yaw (+ right), pitch (+ up), roll degrees of the gun against its stance
var _bend := 0.0 # degrees the right hand leans away from its forearm
var _twist := 0.0 # degrees the right hand is rolled about its forearm (the stance holds it at 72)
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _measure() -> void:
	var local := _skeleton.global_transform.basis.orthonormalized().inverse() * _gun.global_transform.basis.orthonormalized()
	var barrel := local.x
	var side_up := (local.y - barrel * local.y.dot(barrel)).normalized()
	var flat_up := (Vector3.UP - barrel * Vector3.UP.dot(barrel)).normalized()
	_pose = Vector3(-rad_to_deg(atan2(barrel.x, barrel.z)), rad_to_deg(asin(clampf(barrel.y, -1.0, 1.0))), rad_to_deg(flat_up.signed_angle_to(side_up, barrel)))
	var forearm := _skeleton.get_bone_global_pose(_skeleton.find_bone("RightForeArm")).basis.orthonormalized()
	var q := (forearm.inverse() * _skeleton.get_bone_global_pose(_skeleton.find_bone("RightHand")).basis.orthonormalized()).get_rotation_quaternion()
	_bend = rad_to_deg((q * Quaternion(0.0, q.y, 0.0, q.w).normalized().inverse()).get_angle())
	_twist = fposmod(rad_to_deg(2.0 * atan2(q.y, q.w)) + 180.0, 360.0) - 180.0
	_left_height = _skeleton.get_bone_global_pose(_skeleton.find_bone("LeftHand")).origin.y
	_right_height = _skeleton.get_bone_global_pose(_skeleton.find_bone("RightHand")).origin.y


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var player := PLAYER.instantiate() as CharacterBody3D
	stage.add_child(player)
	await physics_frame
	await physics_frame
	_skeleton = (player.get("body_visual") as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var animations := player.get_node("AnimationDriver").get("animation_player") as AnimationPlayer
	for gun in ["Pistol", "Uzi"]:
		_gun = _skeleton.get_node("RightHand/Weapon_" + gun) as Node3D
		_skeleton.skeleton_updated.connect(_measure)
		animations.play("Reload_" + gun, 0.0)
		animations.speed_scale = 6.0
		var turned := -INF
		var worst_stance := 0.0
		var worst_bend := 0.0
		var before_turn := 0.0
		var highest_left := -INF
		while animations.current_animation == "Reload_" + gun and animations.current_animation_position < 3.0:
			await physics_frame
			if not animations.is_playing():
				break
			var time := animations.current_animation_position
			if time > 0.8 and time < 1.4:
				before_turn = _pose.x
				worst_stance = maxf(worst_stance, maxf(absf(_pose.x), maxf(absf(_pose.y), absf(_pose.z))))
			worst_bend = maxf(worst_bend, _bend)
			if time > 1.0:
				highest_left = maxf(highest_left, _left_height - _right_height)
			if time > 2.3 and time < 2.9:
				turned = maxf(turned, _pose.x)
		_check(worst_stance < 14.0, "%s reload holds the gun near its stance (off by %.1f degrees)" % [gun, worst_stance])
		_check(turned - before_turn > 7.0 and turned - before_turn < 14.0, "%s reload swings the gun to the character's right at the grab (%.1f degrees)" % [gun, turned - before_turn])
		_check(highest_left < -0.04, "%s reload keeps the left wrist under the right (%.3f m)" % [gun, highest_left])
		_check(worst_bend < (31.0 if gun == "Pistol" else 24.0) + 12.0, "%s reload does not break the right wrist (bends it %.0f degrees, the clip %d)" % [gun, worst_bend, 31 if gun == "Pistol" else 24])
		animations.speed_scale = 1.0
		animations.play("Sprint_" + gun, 0.0)
		var worst_run_bend := 0.0
		var twist_off := 0.0
		for i in 90:
			await physics_frame
			if i > 20 and animations.is_playing():
				worst_run_bend = maxf(worst_run_bend, _bend)
				twist_off = maxf(twist_off, absf(_twist - 72.0))
		_check(twist_off < 25.0, "%s sprint keeps the right wrist rolled like the stance, no twisted forearm (off by up to %.0f degrees, the clip 27)" % [gun, twist_off])
		_check(worst_run_bend < 35.0, "%s sprint does not break the right wrist (bends it %.0f degrees)" % [gun, worst_run_bend])
		_skeleton.skeleton_updated.disconnect(_measure)
	print("Hand gun hold tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1
