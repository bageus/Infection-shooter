extends SceneTree
## Horde in clip poses from a fixed 3/4 and a side view.
##   xvfb-run -a godot --path . --audio-driver Dummy --rendering-method gl_compatibility --script tools/capture_horde.gd -- <out dir>
const CATALOG := preload("res://game/bootstrap/app/enemy_anim_viewer/enemy_anim_catalog.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var output := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(900, 600)
	var stage := Node3D.new()
	root.add_child(stage)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	stage.add_child(sun)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.13, 0.14, 0.16)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.7
	stage.add_child(environment)
	var camera := Camera3D.new()
	camera.fov = 40.0
	stage.add_child(camera)
	camera.make_current()
	var body := CATALOG.load_body("res://game/features/infected/public/infected_horde.tscn")
	stage.add_child(body)
	var player := CATALOG.find_player(body)
	for pose: Array in [["Idle", 0.4], ["Walk", 0.25], ["Walk", 0.75], ["Run", 0.5]]:
		if not player.has_animation(pose[0]):
			continue
		player.play(pose[0])
		player.seek(player.get_animation(pose[0]).length * float(pose[1]), true)
		player.pause()
		for view: Array in [["front", Vector3(2.5, 3.5, 9.5)], ["side", Vector3(9.5, 2.5, 1.5)]]:
			camera.look_at_from_position(view[1], Vector3(0, 0.9, 0))
			for frame in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/horde_%s_%s_%s.png" % [output, String(pose[0]).to_lower(), pose[1], view[0]])
	quit()
