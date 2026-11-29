extends SceneTree

const SURFACES := preload("res://game/presentation/office_floor/blood_surface_query.gd")
const EFFECTS := preload("res://game/presentation/office_floor/public/blood_effects_3d.tscn")
const LIBRARY := preload("res://game/presentation/office_floor/blood_texture_library.gd")
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 128
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 0.2, 60)
	shape.shape = box
	floor_body.add_child(shape)
	stage.add_child(floor_body)
	floor_body.position = Vector3(0, -0.1, 0)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0, 1.5, 0)
	camera.look_at(Vector3(0, 0, -1))
	camera.make_current()
	var query := SURFACES.new()
	stage.add_child(query)
	var effects := EFFECTS.instantiate() as Node3D
	effects.set("preload_textures", false)
	effects.set("floor_bake_enabled", false)
	var image := Image.create(16, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.5, 0.02, 0.01, 0.8))
	var texture := ImageTexture.create_from_image(image)
	var entries: Dictionary = {}
	for category in LIBRARY.CATEGORIES:
		entries[category] = [{"texture": texture, "aspect": 2.0, "variant": 1}]
	(effects.get("_library") as RefCounted).set("entries", entries)
	stage.add_child(effects)
	effects.call("configure_environment", [stage] as Array[Node])
	await physics_frame
	var budget := effects.get("_budget") as Node3D
	budget.set("max_marks", 6)
	budget.set("unload_distance", 1000.0)
	effects.set("hero_below_half", Callable(self, "_hero_hurt"))
	await physics_frame
	effects.call("hero_small_stain", Vector3(0, 0.0, -1.0), [] as Array[RID])
	await physics_frame
	await physics_frame
	var kept_before: int = budget.get("_kept").size
	_expect(kept_before == 1, "Hero stain below half health is kept, not a fading mark")
	for index in 12:
		effects.call("small_stain", Vector3(0.05 * index - 0.3, 0.0, -2.0), [] as Array[RID])
		await physics_frame
	await create_timer(1.6).timeout
	_expect(budget.get("_kept").size == 1, "Budget pressure from ordinary blood never evicts the kept hero stain")
	_expect(budget.call("statistics")["marks"] - budget.get("_fading") - budget.get("_kept").size <= 6, "Ordinary blood still respects the budget")
	_hurt = false
	effects.call("small_stain", Vector3(0.0, 0.0, -3.0), [] as Array[RID])
	await create_timer(0.3).timeout
	_expect(budget.get("_kept").size == 1, "Ordinary blood above half health does not join the kept stains")
	budget.call("clear_marks")
	print("Blood hero keep tests: %d failures" % failures)
	quit(0 if failures == 0 else 1)


var _hurt := true
func _hero_hurt() -> bool:
	return _hurt


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)
