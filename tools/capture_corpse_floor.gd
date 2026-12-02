extends SceneTree
## Lying Hunger corpses (physics settled) on a tiled floor from a game-like camera.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --script res://tools/capture_corpse_floor.gd -- <out.png>
const HUNGER := preload("res://game/features/infected/public/decor/corpse_hunger.tscn")
const POSES := ["back", "stomach", "left_side", "right_side"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var floor_body := StaticBody3D.new()
	floor_body.position.y = -.1
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, .2, 60)
	floor_body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = BoxMesh.new()
	floor_mesh.mesh.size = Vector3(60, .2, 60)
	floor_mesh.material_override = StandardMaterial3D.new()
	floor_mesh.material_override.albedo_color = Color(0.75, 0.77, 0.78)
	floor_body.add_child(floor_mesh)
	stage.add_child(floor_body)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, 30, 0)
	stage.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	stage.add_child(env)
	var index := 0
	for pose in POSES:
		for seed in [1, 2, 3]:
			var corpse := HUNGER.instantiate() as Node3D
			corpse.call("configure_decor_pose", {"seed": seed, "pose": pose, "facing": 0.0})
			stage.add_child(corpse)
			corpse.position = Vector3((index % 4) * 2.4 - 3.6, 3, floorf(index / 4.0) * 2.4 - 2.4)
			corpse.call("set_runtime_physics", true)
			index += 1
	for frame in 480:
		await physics_frame
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0, 9, 7)
	camera.look_at(Vector3(0, 0, 0))
	camera.fov = 40
	root.size = Vector2i(1400, 900)
	for frame in 4:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
