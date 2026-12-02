extends SceneTree
## Real-time reload of the pistol / uzi: wrist heights measured after every modifier ran, and a frame from each side every time
## the clip passes one of TIMES. Run with ReloadHands off, then on (second argument 0 / 1).
##
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --script res://tools/capture_reload_hands.gd -- <out_dir> <weapon_index> <0|1>

const PLAYER := preload("res://game/features/player/public/player.tscn")
const TIMES := [0.9, 1.6, 2.3, 2.6, 2.9]
const CELL := Vector2i(400, 400)


class Last extends SkeletonModifier3D:
	var report := {}

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		for bone in ["LeftHand", "RightHand"]:
			report[bone] = skeleton.get_bone_global_pose(skeleton.find_bone(bone))


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var index := int(args[1])
	var on := args[2] == "1"
	DirAccess.make_dir_recursive_absolute(out)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(light)
	var cam := Camera3D.new()
	cam.fov = float(args[3]) if args.size() > 3 else 14.0
	root.add_child(cam)
	cam.current = true
	await process_frame
	var actor := PLAYER.instantiate() as CharacterBody3D
	root.add_child(actor)
	actor.set_physics_process(false)
	var effects := Node3D.new()
	root.add_child(effects)
	actor.call("configure_world", effects, null)
	actor.call("configure_weapon_drop", func(_index: int, _point: Vector3) -> bool: return true)
	await process_frame
	actor.set("_aim_point", Vector3(3, .4, 3))
	actor.call("pickup_weapon", index)
	actor.call("select_weapon_slot", index)
	var gun: Node3D = actor.call("get_current_weapon")
	var skeleton := actor.get("body_visual").find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var last := Last.new()
	skeleton.add_child(last)
	(skeleton.get_node("ReloadHands") as SkeletonModifier3D).active = on
	var ap := actor.get_node("AnimationDriver").get("animation_player") as AnimationPlayer
	var views := {"left": Vector3(-1, 0.1, -0.15).normalized(), "right": Vector3(1, 0.1, -0.15).normalized()}
	var sheets := {}
	for v in views:
		sheets[v] = Image.create(CELL.x * TIMES.size(), CELL.y, false, Image.FORMAT_RGBA8)
	gun.set("_magazine_ammo", 0)
	gun.set("reload_time", 3.6) # the clip plays at 1x so every time is sampled
	gun.call("start_reload")
	var next := 0
	var c: Vector3 = actor.global_position + Vector3(0, 0.35, 0)
	var frames := 0
	while next < TIMES.size() and frames < 700:
		frames += 1
		for v in views:
			pass
		if last.report.has("RightHand"):
			c = (skeleton.global_transform * last.report["RightHand"]).origin
		cam.look_at_from_position(c + views["left"] * 3.0, c)
		cam.current = true
		await process_frame
		if not ap.current_animation.begins_with("Reload"):
			continue
		var t := ap.current_animation_position
		var l: Transform3D = skeleton.global_transform * last.report["LeftHand"]
		var r: Transform3D = skeleton.global_transform * last.report["RightHand"]
		if frames == 8:
			print("CLIP ", ap.current_animation, " len=", ap.current_animation_length)
		if frames % 4 == 0:
			print("MEASURE on=%s t=%.2f L.y=%.3f R.y=%.3f L-R=%.3f L.z-R.z=%.3f" % [on, t, l.origin.y, r.origin.y, l.origin.y - r.origin.y, l.origin.z - r.origin.z])
		if t >= TIMES[next]:
			for v in views:
				cam.look_at_from_position(c + views[v] * 3.0, c)
				cam.current = true
				await process_frame
				var image := root.get_texture().get_image()
				image.convert(Image.FORMAT_RGBA8)
				(sheets[v] as Image).blit_rect(image, Rect2i(Vector2i((image.get_width() - CELL.x) / 2, (image.get_height() - CELL.y) / 2), CELL), Vector2i(next * CELL.x, 0))
			next += 1
	for v in views:
		(sheets[v] as Image).save_png(out.path_join("reload_%d_%s_%s.png" % [index, v, "on" if on else "off"]))
	quit(0)
