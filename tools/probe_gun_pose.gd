extends SceneTree
## Numbers instead of eyes: the drawn gun's yaw (+ right), pitch (+ up) and roll (+ slide tilted right) in the body's frame, per clip
## and over time, with the hand modifiers off and on.
##
##   godot --headless --path . --fixed-fps 60 -s res://tools/probe_gun_pose.gd -- <gun: Pistol|Uzi>

const PLAYER := preload("res://game/features/player/public/player.tscn")
var _sk: Skeleton3D
var _gun: Node3D
var pose := Vector3.ZERO
var bend := 0.0
var twist_deg := 0.0


func _init() -> void:
	call_deferred("_run")


func _measure() -> void:
	# Skeleton space: the character faces +Z, its left is +X. The drawn barrel runs along the gun node's +X, the slide's top is +Y.
	var local := _sk.global_transform.basis.orthonormalized().inverse() * _gun.global_transform.basis.orthonormalized()
	var barrel := local.x
	var up := local.y
	var side_up := (up - barrel * up.dot(barrel)).normalized()
	var flat_up := (Vector3.UP - barrel * Vector3.UP.dot(barrel)).normalized()
	var roll := rad_to_deg(flat_up.signed_angle_to(side_up, barrel))
	# Barrel may point +X or -X in the model; make it point to the character's front.
	if barrel.z < 0.0:
		barrel = -barrel
		roll = -roll
	var forearm := _sk.get_bone_global_pose(_sk.find_bone("RightForeArm")).basis.orthonormalized()
	var q := (forearm.inverse() * _sk.get_bone_global_pose(_sk.find_bone("RightHand")).basis.orthonormalized()).get_rotation_quaternion()
	var twist := Quaternion(0.0, q.y, 0.0, q.w).normalized()
	bend = rad_to_deg((q * twist.inverse()).get_angle())
	twist_deg = rad_to_deg(2.0 * atan2(q.y, q.w))
	twist_deg = fposmod(twist_deg + 180.0, 360.0) - 180.0
	pose = Vector3(-rad_to_deg(atan2(barrel.x, barrel.z)), rad_to_deg(asin(clampf(barrel.y, -1.0, 1.0))), roll)


func _run() -> void:
	var gun_name := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "Pistol"
	var stage := Node3D.new()
	root.add_child(stage)
	var player := PLAYER.instantiate() as CharacterBody3D
	stage.add_child(player)
	await physics_frame
	await physics_frame
	_sk = (player.get("body_visual") as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_gun = _sk.get_node("RightHand/Weapon_" + gun_name) as Node3D
	_sk.skeleton_updated.connect(_measure)
	var ap := player.get_node("AnimationDriver").get("animation_player") as AnimationPlayer
	var cases := [["Idle_" + gun_name, "RunHands", false], ["Sprint_" + gun_name, "RunHands", false], ["Sprint_" + gun_name, "RunHands", true], ["Reload_" + gun_name, "ReloadHands", false], ["Reload_" + gun_name, "ReloadHands", true]]
	for c in cases:
		(_sk.get_node("RunHands") as SkeletonModifier3D).active = c[1] != "RunHands" or c[2]
		(_sk.get_node("ReloadHands") as SkeletonModifier3D).active = c[1] != "ReloadHands" or c[2]
		ap.stop()
		await physics_frame
		ap.play(c[0], 0.0)
		var line := []
		var frames := int(ap.get_animation(c[0]).length * 60.0) if not String(c[0]).begins_with("Idle") else 12
		for i in frames:
			await physics_frame
			if i % 6 == 0:
				line.append("%.1f:y%+.0f p%+.0f r%+.0f bend%.0f tw%+.0f" % [ap.current_animation_position, pose.x, pose.y, pose.z, bend, twist_deg])
		print("GUNPOSE %s mod=%s | %s" % [c[0], c[2] if c[1] != "" else "-", " | ".join(line)])
	quit()
