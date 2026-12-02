extends SceneTree
## Final pose of death clips next to a floor plane, seen from the side.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --script res://tools/capture_death_poses.gd -- <out.png>
const DIR := "res://models/objects/characters/enemy/game/"
const CASES := [["Hunger", "DeathBack", 0.951], ["Hunger", "DeathForward", 0.951], ["Hunger", "m/DeathBack", 0.951], ["Hunger", "m/DeathForward3", 0.951]]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var plane := MeshInstance3D.new()
	plane.mesh = BoxMesh.new()
	plane.mesh.size = Vector3(40, 0.02, 12)
	plane.position.y = -0.01
	stage.add_child(plane)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -25, 0)
	stage.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	stage.add_child(env)
	var x := -6.0
	for entry: Array in CASES:
		var rig := (load(DIR + entry[0] + "_rig.tscn") as PackedScene).instantiate() as Node3D
		stage.add_child(rig)
		var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
		player.add_animation_library("m", ResourceLoader.load(DIR + entry[0] + "_mixamo.res") as AnimationLibrary)
		var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		rig.position = Vector3(x, 0.951 if entry[0] == "Hunger" else 0.0, 0)
		player.play(entry[1])
		player.seek(player.get_animation(entry[1]).length, true)
		x += 2.4
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.2
	camera.position = Vector3(-3.0, 0.5, 10)
	root.size = Vector2i(1600, 400)
	for frame in 4:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
