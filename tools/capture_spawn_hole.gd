extends SceneTree
## Renders the spawn hole from the game camera angle over a tiled floor, from several camera positions.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/capture_spawn_hole.gd -- out_dir

const SPAWN_HOLE := preload("res://game/features/spawning/spawn_hole.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "."
	root.size = Vector2i(900, 520)
	var stage := Node3D.new()
	root.add_child(stage)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	var tiles := StandardMaterial3D.new()
	tiles.albedo_color = Color(0.5, 0.52, 0.5)
	plane.material = tiles
	stage.add_child(floor_mesh)
	floor_mesh.mesh = plane
	var hole := Node3D.new()
	stage.add_child(hole)
	SPAWN_HOLE.build(hole, 7)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	stage.add_child(sun)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	for view in [["front", Vector3(0, 3.6, 2.5)], ["left", Vector3(-2, 3.6, 2.5)], ["right", Vector3(2, 3.6, 2.5)]]:
		camera.look_at_from_position(view[1], Vector3.ZERO)
		for i in 4:
			await process_frame
		root.get_texture().get_image().save_png("%s/spawn_hole_%s.png" % [out, view[0]])
	quit()
