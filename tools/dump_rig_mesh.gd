extends SceneTree
## Dumps both surfaces of <Name>_rig_mesh.res as JSON (positions, normals, uvs, indices, per-vertex [bone name, weight] rows)
## for tools/blender_horde_decimate.py.   godot --headless --path . --script res://tools/dump_rig_mesh.gd -- <Name> <out.json>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var rig := (load("res://models/objects/characters/enemy/game/%s_rig.tscn" % args[0]) as PackedScene).instantiate()
	var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh := (rig.find_child("Mesh", true, false) as MeshInstance3D).mesh as ArrayMesh
	var out := {}
	for surface in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var rows := []
		var positions := []
		var normals := []
		var uvs := []
		for i in v.size():
			positions.append([v[i].x, v[i].y, v[i].z])
			normals.append([n[i].x, n[i].y, n[i].z])
			uvs.append([uv[i].x, uv[i].y])
			var row := []
			for k in 4:
				if weights[i * 4 + k] > 0.0:
					row.append([skeleton.get_bone_name(bones[i * 4 + k]), weights[i * 4 + k]])
			rows.append(row)
		out["skin" if surface == 0 else "caps"] = {"positions": positions, "normals": normals, "uvs": uvs, "indices": Array(a[Mesh.ARRAY_INDEX]), "weights": rows}
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	rig.free()
	quit()
