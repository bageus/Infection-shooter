extends SceneTree
## Raises the Hips of the death clips (default and Mixamo libraries) so no skin ends below the floor.
## The floor is the lowest skin vertex of the Idle clip (feet standing on it). Idempotent: a clip that
## already clears the floor is left alone.
##   godot --headless --path . --script res://tools/ground_death_clips.gd -- [--write]
const DIR := "res://models/objects/characters/enemy/game/"
const SAMPLES := 12
const STRIDE := 5
const TOLERANCE := 0.01


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var write := OS.get_cmdline_user_args().has("--write")
	for enemy: String in ["Hunger", "Revenant", "Brute", "Titan", "Colossus"]:
		var rig := (load(DIR + enemy + "_rig.tscn") as PackedScene).instantiate()
		get_root().add_child(rig)
		var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var mixamo := ResourceLoader.load(DIR + enemy + "_mixamo.res", "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
		player.add_animation_library("m", mixamo)
		var mesh_node: MeshInstance3D
		for child in skeleton.get_children():
			if child is MeshInstance3D:
				mesh_node = child
		var vertices := _sample(mesh_node, skeleton)
		var stand := ""
		for candidate: String in ["m/Idle", "Idle", "m/Walk", "Walk"]:
			if player.has_animation(candidate):
				stand = candidate
				break
		player.play(stand)
		player.seek(0.0, true)
		var floor_y := _lowest(vertices, skeleton)
		var changed := {}
		for library_name: String in ["", "m"]:
			var library := player.get_animation_library(library_name)
			for clip in library.get_animation_list():
				if not String(clip).begins_with("Death"):
					continue
				var path := String(clip) if library_name.is_empty() else library_name + "/" + clip
				var animation := library.get_animation(clip)
				var hips := -1
				for track in animation.get_track_count():
					if animation.track_get_type(track) == Animation.TYPE_POSITION_3D and String(animation.track_get_path(track)).ends_with(":Hips"):
						hips = track
				if hips < 0:
					continue
				# Only the resting pose counts: the body may dip while it topples, but must not lie in the floor.
				var worst := 0.0
				for sample in range(SAMPLES - 2, SAMPLES + 1):
					player.play(path)
					player.seek(animation.length * sample / float(SAMPLES), true)
					worst = maxf(worst, floor_y - TOLERANCE - _lowest(vertices, skeleton))
				if worst <= 0.002:
					continue
				for key in animation.track_get_key_count(hips):
					var position := animation.track_get_key_value(hips, key) as Vector3
					position += skeleton.global_basis.inverse() * Vector3.UP * worst * smoothstep(0.4, 1.0, animation.track_get_key_time(hips, key) / animation.length)
					animation.track_set_key_value(hips, key, position)
				changed[library_name] = true
				print("%s %s: raised by up to %.3f m" % [enemy, path, worst])
		if write:
			for library_name: String in changed:
				ResourceSaver.save(player.get_animation_library(library_name), DIR + enemy + ("_mixamo.res" if library_name == "m" else "_anims.res"))
		rig.queue_free()
	quit()


func _sample(node: MeshInstance3D, skeleton: Skeleton3D) -> Array:
	var arrays := (node.mesh as ArrayMesh).surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / positions.size()
	var binds := {}
	for index in node.skin.get_bind_count():
		var bone: int = node.skin.get_bind_bone(index)
		if bone < 0:
			bone = skeleton.find_bone(node.skin.get_bind_name(index))
		binds[bone] = node.skin.get_bind_pose(index)
	var result: Array = []
	for index in range(0, positions.size(), STRIDE):
		var entry := []
		for k in stride:
			if weights[index * stride + k] > 0.0:
				entry.append([bones[index * stride + k], weights[index * stride + k], binds.get(bones[index * stride + k], Transform3D.IDENTITY) * positions[index]])
		result.append(entry)
	return result


func _lowest(vertices: Array, skeleton: Skeleton3D) -> float:
	var poses := {}
	var low := INF
	for entry: Array in vertices:
		var point := Vector3.ZERO
		for part: Array in entry:
			var bone: int = part[0]
			if not poses.has(bone):
				poses[bone] = skeleton.get_bone_global_pose(bone)
			point += float(part[1]) * ((poses[bone] as Transform3D) * (part[2] as Vector3))
		low = minf(low, (skeleton.global_transform * point).y)
	return low
