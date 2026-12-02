extends SceneTree
## Writes the skin weights of <Name>_rig.tscn's mesh as <out_dir>/<Name>_old_weights.json (same format as <Name>_weights.json:
## bones, positions, bones_of, weights; four bones per vertex, surface 0 only), the source of tools/blender_horde_lowpoly.py.
##   godot --headless --path . --script res://tools/dump_rig_weights.gd -- <Name> <out_dir>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var rig := (load("res://models/objects/characters/enemy/game/%s_rig.tscn" % args[0]) as PackedScene).instantiate()
	var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh := (rig.find_child("Mesh", true, false) as MeshInstance3D).mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var names := []
	for index in skeleton.get_bone_count():
		names.append(skeleton.get_bone_name(index))
	var positions := []
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		positions.append_array([point.x, point.y, point.z])
	var file := FileAccess.open("%s/%s_old_weights.json" % [args[1], args[0]], FileAccess.WRITE)
	file.store_string(JSON.stringify({"bones": names, "positions": positions, "bones_of": Array(arrays[Mesh.ARRAY_BONES]), "weights": Array(arrays[Mesh.ARRAY_WEIGHTS])}))
	file.close()
	rig.free()
	quit()
