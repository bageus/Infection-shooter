extends SceneTree
## The reload and sprint hand modifiers steer the drawn gun itself (Vadim: the pistol stayed turned sideways and the left hand came up
## through the slide). Measured after every modifier ran, in the body frame (it faces +Z, its left is +X).

const PLAYER := preload("res://game/features/player/public/player.tscn")
var _skeleton: Skeleton3D
var _gun: Node3D
var _left_height := 0.0
var _right_height := 0.0
var _pose := Vector3.ZERO # yaw (+ right), pitch (+ up), roll degrees of the gun against its stance
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _measure() -> void:
	var local := _skeleton.global_transform.basis.orthonormalized().inverse() * _gun.global_transform.basis.orthonormalized()
	var barrel := local.x
	var side_up := (local.y - barrel * local.y.dot(barrel)).normalized()
	var flat_up := (Vector3.UP - barrel * Vector3.UP.dot(barrel)).normalized()
	_pose = Vector3(-rad_to_deg(atan2(barrel.x, barrel.z)), rad_to_deg(asin(clampf(barrel.y, -1.0, 1.0))), rad_to_deg(flat_up.signed_angle_to(side_up, barrel)))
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
		var highest_left := -INF
		while animations.current_animation == "Reload_" + gun and animations.current_animation_position < 3.0:
			await physics_frame
			if not animations.is_playing():
				break
			var time := animations.current_animation_position
			if time > 0.8 and time < 1.4:
				worst_stance = maxf(worst_stance, maxf(absf(_pose.x), maxf(absf(_pose.y), absf(_pose.z))))
			if time > 1.0:
				highest_left = maxf(highest_left, _left_height - _right_height)
			if time > 2.3 and time < 2.9:
				turned = maxf(turned, _pose.x)
		_check(worst_stance < 3.0, "%s reload holds the gun in its stance (off by %.1f degrees)" % [gun, worst_stance])
		_check(turned > 6.0 and turned < 20.0, "%s reload turns the gun to the character's right at the grab (%.1f degrees)" % [gun, turned])
		_check(highest_left < -0.04, "%s reload keeps the left wrist under the right (%.3f m)" % [gun, highest_left])
		animations.speed_scale = 1.0
		animations.play("Sprint_" + gun, 0.0)
		var widest := Vector3.ZERO
		for i in 90:
			await physics_frame
			if i > 20 and animations.is_playing():
				widest = Vector3(maxf(widest.x, absf(_pose.x)), maxf(widest.y, absf(_pose.y)), maxf(widest.z, absf(_pose.z)))
		_check(widest.x <= 21.0 and widest.y <= 36.0 and widest.z <= 26.0, "%s sprint keeps the gun near its stance (yaw %.0f pitch %.0f roll %.0f)" % [gun, widest.x, widest.y, widest.z])
		_skeleton.skeleton_updated.disconnect(_measure)
	print("Hand gun hold tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1
