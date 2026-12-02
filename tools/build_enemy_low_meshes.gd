extends SceneTree
## Builds <Name>_rig_mesh.res from the 9k-triangle body prepared by tools/blender_enemy_lowpoly.py.
##
##   godot --headless --path . --script res://tools/build_enemy_low_meshes.gd -- <json_dir> [Hunger Revenant ...]
##
## The skeleton and the clips stay those of <Name>_rig.tscn (only the mesh behind them changes).
## Surface 0 is the skin, surface 1 the wound caps of the cuts. COLOR.g holds the home bone (index / 64),
## which body_part_topology.gd uses to cut a limb off. Textures are the baked ones (<Name>_albedo.jpg).

const DIR := "res://models/objects/characters/enemy/game/"
const HOME_SCALE := 64.0
const NAMES := ["Hunger", "Revenant", "Brute", "Titan", "Colossus", "Horde"]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Usage: -- <json_dir> [enemy ...]")
		quit(1)
		return
	var failures := 0
	for enemy: String in NAMES:
		if args.size() > 1 and not args.has(enemy):
			continue
		if not _build(enemy, args[0]):
			failures += 1
	print("Low enemy meshes built, failures: %d" % failures)
	quit(failures)


func _build(enemy: String, json_dir: String) -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s_low.json" % [json_dir, enemy]))
	var rig := load(DIR + enemy + "_rig.tscn") as PackedScene
	if data.is_empty() or rig == null:
		push_error("Missing data or rig for " + enemy)
		return false
	for texture in (["albedo", "normal"] if FileAccess.file_exists("%s/%s_albedo.png" % [json_dir, enemy]) else []):
		var image := Image.load_from_file("%s/%s_%s.png" % [json_dir, enemy, texture])
		if image == null or image.save_jpg(DIR + "%s_%s.jpg" % [enemy, texture], 0.9) != OK:
			push_error("Cannot store the %s texture of %s" % [texture, enemy])
			return false
	var root := rig.instantiate()
	var skeleton := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var homes: Array = (data.homes as Array).map(func(name: String) -> int: return skeleton.find_bone(name))
	var mesh := ArrayMesh.new()
	for key in ["skin", "caps"]:
		var part: Dictionary = data[key]
		if (part.indices as Array).is_empty():
			if key == "skin":
				push_error("%s has no skin" % enemy)
				return false
			# keep surface 1 so the wound material slot exists even with nothing to cap
			continue
		var arrays := _arrays(part, skeleton, homes, key == "caps")
		var lods := {}
		if key == "skin":
			lods = _own_lods(arrays, json_dir, enemy, skeleton, homes)
			if lods.is_empty():
				lods = _lods(arrays, [0.13, 0.2] if enemy == "Horde" else [0.012, 0.024])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	mesh.resource_name = enemy + "_rig"
	var path := DIR + enemy + "_rig_mesh.res"
	var error := ResourceSaver.save(mesh, path)
	root.free()
	if error != OK:
		push_error("Cannot save " + path)
		return false
	print("%s: %d surfaces, %d skin triangles -> %s" % [enemy, mesh.get_surface_count(), (data.skin.indices as Array).size() / 3, path])
	return true


func _arrays(part: Dictionary, skeleton: Skeleton3D, homes: Array, is_cap: bool) -> Array:
	var count: int = (part.positions as Array).size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for v in count:
		var p: Array = part.positions[v]
		var n: Array = part.normals[v]
		var uv: Array = part.uvs[v]
		vertices.append(Vector3(p[0], p[1], p[2]))
		normals.append(Vector3(n[0], n[1], n[2]).normalized())
		uvs.append(Vector2(uv[0], uv[1]))
		# Horde has no home bones: dismemberment cuts it by bone weights
		colors.append(Color(0.0, float(homes[int(part.homes[v])]) / HOME_SCALE if not homes.is_empty() else 0.0, 0.0, 1.0))
		var row: Array = part.weights[v]
		for k in 4:
			var bone := 1
			var weight := 0.0
			if k < row.size():
				bone = maxi(skeleton.find_bone(row[k][0]), 0)
				weight = float(row[k][1])
			bones.append(bone)
			weights.append(weight)
	var indices := PackedInt32Array()
	for i in (part.indices as Array).size():
		indices.append(int(part.indices[i]))
	if is_cap:
		# faces look along the cap normal; Godot front faces are clockwise
		for t in range(0, indices.size(), 3):
			var cross := (vertices[indices[t + 1]] - vertices[indices[t]]).cross(vertices[indices[t + 2]] - vertices[indices[t]])
			if cross.dot(normals[indices[t]]) > 0.0:
				var swap := indices[t + 1]
				indices[t + 1] = indices[t + 2]
				indices[t + 2] = swap
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in indices:
		tool.set_normal(normals[index])
		tool.set_uv(uvs[index])
		tool.set_color(colors[index])
		tool.set_bones(bones.slice(index * 4, index * 4 + 4))
		tool.set_weights(weights.slice(index * 4, index * 4 + 4))
		tool.add_vertex(vertices[index])
	tool.index()
	tool.generate_tangents()
	return tool.commit_to_arrays()


# Horde: Godot's generator cannot thin a mesh that was already decimated, so <Name>_lod1/2.json (coarser Blender
# decimations with the same UV atlas and weights) are appended to the vertex arrays and referenced by LOD indices only.
func _own_lods(arrays: Array, json_dir: String, enemy: String, skeleton: Skeleton3D, homes: Array) -> Dictionary:
	var result := {}
	for level in 2:
		var path := "%s/%s_lod%d.json" % [json_dir, enemy, level + 1]
		if not FileAccess.file_exists(path):
			break
		var extra := _arrays((JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary).skin, skeleton, homes, false)
		var offset: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			arrays[slot] = arrays[slot] + extra[slot]
		var indices := PackedInt32Array()
		for index in extra[Mesh.ARRAY_INDEX] as PackedInt32Array:
			indices.append(index + offset)
		result[[0.13, 0.2][level]] = indices
	return result


# Godot's own LOD generator (as the scene importer); keys are world-space errors, see build_enemy_game_models.gd
# (the Horde, a big dome, switches later than the humanoids). Normal-aware LODs stall on meshes with many hard
# edges, so a second pass merges all normals.
func _lods(arrays: Array, keys: Array) -> Dictionary:
	for angles: Array in [[25.0, 60.0], [180.0, 180.0]]:
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(angles[0], angles[1], [])
		var result := {}
		var previous: int = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		for lod in mini(importer.get_surface_lod_count(0), 2):
			var indices := importer.get_surface_lod_indices(0, lod)
			if indices.size() >= previous:
				break
			result[keys[lod]] = indices
			previous = indices.size()
		if not result.is_empty():
			return result
	return {}
