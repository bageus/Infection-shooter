extends SceneTree
## Lamp fixtures cover their whole surface, cast no shadow themselves, share the
## renderer's light budget, and desk lamps / elevator indicators emit light.

const LAMP := preload("res://game/presentation/office_floor/public/props/planner_light.tscn")
const PROP := preload("res://game/presentation/office_floor/public/props/environment_prop.tscn")
const ELEVATOR := preload("res://game/presentation/office_floor/public/structural/elevator_door.tscn")
const LIGHTING := preload("res://game/bootstrap/app/planning_lighting.gd")
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_fixture_lights()
	_test_budget()
	_test_pools()
	_test_budget_fade()
	await _test_pool_walls()
	await _test_view_rule()
	await _test_wall_shadows()
	await _test_desk_lamp()
	await _test_model_lamps()
	await _test_elevator()
	print("Lamp lighting tests: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _lamp(shape: String, pos := Vector3.ZERO) -> Node3D:
	var lamp := LAMP.instantiate() as Node3D
	root.add_child(lamp)
	lamp.position = pos
	lamp.call("configure_fixture", shape, true)
	lamp.call("set_local_lighting_enabled", true)
	return lamp


func _lights_of(lamp: Node3D) -> Array[SpotLight3D]:
	var found: Array[SpotLight3D] = []
	for child in lamp.get_children():
		if child is SpotLight3D:
			found.append(child)
	return found


func _test_fixture_lights() -> void:
	var expected := {"point": 1, "linear": 2, "rectangle": 4}
	for shape: String in expected:
		var lamp := _lamp(shape)
		var lights := _lights_of(lamp)
		_check(lights.size() == expected[shape], "%s fixture has %d spot lights, got %d" % [shape, expected[shape], lights.size()])
		_check(int(lamp.call("get_light_cost")) == lights.size(), "%s light cost matches its lights" % shape)
		var span_x := 0.0
		var span_z := 0.0
		for light in lights:
			span_x = maxf(span_x, absf(light.position.x) * 2.0)
			span_z = maxf(span_z, absf(light.position.z) * 2.0)
			_check(light.light_energy > 0.0, "%s light is lit" % shape)
		if shape == "linear":
			_check(span_x >= 0.7 and span_z < 0.01, "linear lights spread along the long side")
		if shape == "rectangle":
			_check(span_x >= 0.4 and span_z >= 0.3, "rectangle lights cover both sides")
		lamp.call("set_planning_visual", true)
		for mesh_name in ["Housing", "Diffuser"]:
			var mesh := lamp.get_node("Fixture/" + mesh_name) as MeshInstance3D
			_check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s of the %s fixture casts no shadow" % [mesh_name, shape])
		# Cone changes of the main light reach the other lights.
		var main := lamp.get_node("Light") as SpotLight3D
		main.spot_angle = 61.0
		lamp.call("sync_sub_lights")
		for light in lights:
			_check(is_equal_approx(light.spot_angle, 61.0), "%s lights follow the cone angle" % shape)
		lamp.free()


func _test_budget() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	controller.local_lights_enabled = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 10, 0)
	camera.rotation_degrees = Vector3(-90, 0, 0)
	camera.current = true
	var lamps: Array[Node3D] = []
	for index in range(40):
		var shape: String = ["point", "linear", "rectangle"][index % 3]
		lamps.append(_lamp(shape, Vector3(index * 2.0 - 40.0, 3.0, 0.0)))
	controller.refresh_light_budget()
	var cost := 0
	var shadows := 0
	var lit_far := 0
	for lamp in lamps:
		if lamp.call("get_budget_lit"):
			cost += int(lamp.call("get_light_cost"))
			for light in _lights_of(lamp):
				_check(light.visible, "A lit lamp shows all of its lights")
				if light.shadow_enabled:
					shadows += 1
			if absf(lamp.position.x) > 30.0:
				lit_far += 1
	_check(cost > 0 and cost <= LIGHTING.MAX_LIGHTS, "Lit lights stay within the budget (%d)" % cost)
	_check(shadows > 0 and shadows <= LIGHTING.MAX_SHADOW_LIGHTS, "Shadowed lights stay within the budget (%d)" % shadows)
	_check(lit_far == 0, "Lamps far from the camera are the ones dropped")
	_check(bool(lamps[20].call("get_budget_lit")), "The lamp under the camera is lit")
	_check(_lights_of(lamps[20])[0].shadow_enabled, "The lamp under the camera casts shadows")
	controller.set_shadows_allowed(false)
	for lamp in lamps:
		for light in _lights_of(lamp):
			_check(not light.shadow_enabled, "Shadow setting off disables lamp shadows")
	for lamp in lamps:
		lamp.free()
	camera.free()
	controller.free()


func _test_budget_fade() -> void:
	var lamp := _lamp("point")
	var light := _lights_of(lamp)[0]
	var full := light.light_energy
	_check(full > 0.0, "Lamp starts fully lit")
	lamp.call("set_budget_lit", false, false)
	_check(light.visible and light.light_energy == full and lamp.is_processing(), "A lamp leaving the budget keeps shining while it fades out")
	lamp._process(0.1)
	_check(light.light_energy > 0.0 and light.light_energy < full, "Fade-out is gradual")
	lamp._process(1.0)
	_check(not light.visible and is_zero_approx(light.light_energy) and not lamp.is_processing(), "Fade-out ends dark and stops processing")
	lamp.call("set_budget_lit", true, true)
	_check(not light.shadow_enabled, "A fading-in lamp casts no shadow yet")
	lamp._process(0.1)
	_check(light.visible and light.light_energy > 0.0 and light.light_energy < full, "Fade-in is gradual")
	lamp._process(1.0)
	_check(is_equal_approx(light.light_energy, full) and light.shadow_enabled, "Fade-in ends at full energy with shadows")
	lamp.free()


func _test_view_rule() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	controller.local_lights_enabled = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.look_at_from_position(Vector3(0, 10, 0.5), Vector3.ZERO)
	var seen := _lamp("point", Vector3(0, 3, 0))
	var light := _lights_of(seen)[0]
	controller.refresh_light_budget()
	seen._process(1.0)
	var energy := light.light_energy
	var shadow := light.shadow_enabled
	# The player (and so the camera focus) moves: an on-screen lamp keeps its brightness and shadow state.
	for step in 4:
		camera.look_at_from_position(Vector3(step * 1.5, 10, 0.5), Vector3(step * 1.5, 0, 0))
		controller.refresh_light_budget()
		seen._process(1.0)
		_check(light.light_energy == energy and light.shadow_enabled == shadow, "An on-screen lamp keeps constant brightness while the focus moves")
	# A lamp just outside the view is lit before the camera turns to it; a far one stays off.
	camera.look_at_from_position(Vector3(0, 10, 0.5), Vector3.ZERO)
	var edge := _lamp("point", Vector3(0, 3, 0))
	var far := _lamp("point", Vector3(0, 3, 0))
	var side := camera.global_basis.x
	for i in 200:
		edge.global_position = side * i
		if not LIGHTING.sphere_in_view(camera.get_frustum(), edge.global_position, edge.call("get_light_radius")):
			break
	var gap: float = edge.global_position.length()
	_check(gap > 0.0, "Setup: the edge lamp left the view")
	far.global_position = side * (gap + LIGHTING.LEAVE_MARGIN + 5.0)
	edge.global_position = side * gap + side * 1.0
	controller.refresh_light_budget()
	_check(edge.get_budget_lit(), "A lamp just outside the view is already lit")
	_check(not far.get_budget_lit(), "A lamp far outside the view stays off")
	for node: Node in [controller, camera, seen, edge, far]:
		node.free()


func _test_wall_shadows() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.look_at_from_position(Vector3(0, 10, 0.5), Vector3.ZERO)
	var wall := Node3D.new()
	wall.add_to_group("camera_occluder")
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	wall.add_child(mesh)
	var glass := Node3D.new()
	glass.add_to_group("camera_occluder")
	var pane := MeshInstance3D.new()
	var pane_body := Node3D.new()
	pane_body.add_to_group("infected_breakable_glass")
	glass.add_child(pane_body)
	glass.add_child(pane)
	root.add_child(wall)
	root.add_child(glass)
	var lamps: Array[Node3D] = []
	for index in 12:
		lamps.append(_lamp("point", Vector3(index * 0.5, 3.0, 0.0)))
	var angle := _lights_of(lamps[0])[0].spot_angle
	controller.local_lights_enabled = true
	await process_frame
	controller.refresh_light_budget()
	for lamp in lamps:
		lamp._process(1.0)
		var light := _lights_of(lamp)[0]
		_check(lamp.get_budget_lit() and light.shadow_enabled, "Every lit lamp casts a shadow")
		_check(light.shadow_caster_mask == lamp.WALL_CASTER_LAYER and light.spot_angle == angle, "Lamp shadows come from walls only and keep the editor angle")
	_check(mesh.layers & LIGHTING.WALL_CASTER_LAYER != 0, "A solid wall mesh casts lamp shadows")
	_check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED, "A wall casts its shadow from both sides")
	_check(pane.layers & LIGHTING.WALL_CASTER_LAYER == 0 and pane.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Glass is left alone")
	for node: Node in [controller, camera, wall, glass] + lamps:
		node.free()


func _test_pools() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	controller.local_lights_enabled = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 10, 0)
	camera.rotation_degrees = Vector3(-90, 0, 0)
	camera.current = true
	var lamps: Array[Node3D] = []
	for index in range(30):
		lamps.append(_lamp("point", Vector3(index * 0.05, 3.0, 0.0)))
	controller.refresh_light_budget()
	# Lamps that just turned on are still fading in and keep their pool; let the fades finish first.
	for lamp in lamps:
		lamp.call("_process", 1.0)
	controller.refresh_light_budget()
	var pools := controller.get("_pool") as MultiMeshInstance3D
	var dark := 0
	for lamp in lamps:
		if not lamp.call("get_budget_lit"):
			dark += 1
	_check(dark > 0, "Lamps past the budget are dark (%d)" % dark)
	_check(pools.multimesh.instance_count == dark, "Each dark lamp in view gets a pool (%d)" % pools.multimesh.instance_count)
	_check(pools.visible, "Pools show with local lighting")
	controller.set_local_lights_enabled(false)
	_check(not pools.visible, "Pools hide with local lighting off")
	for lamp in lamps:
		lamp.free()
	camera.free()
	controller.free()


func _test_pool_walls() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	var lamp := _lamp("point", Vector3(8.0, 3.0, 0.0))
	await process_frame
	_check(not controller.call("_wall_between", lamp, Vector3.ZERO), "A pool with a clear line to the focus stays")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 6.0, 6.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.position = Vector3(4.0, 3.0, 0.0)
	await physics_frame
	await physics_frame
	_check(controller.call("_wall_between", lamp, Vector3.ZERO), "A wall between the lamp and the focus drops its pool")
	wall.free()
	lamp.free()
	controller.free()


func _test_desk_lamp() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	var environment := WorldEnvironment.new()
	controller.add_child(environment)
	controller.setup(environment)
	controller.local_lights_enabled = true
	var prop := PROP.instantiate() as RigidBody3D
	prop.set("model_path", "res://models/objects/enviroments/05/lamp/05_lamp.glb")
	root.add_child(prop)
	await process_frame
	var glow := prop.find_child("BudgetLight", true, false) as OmniLight3D
	_check(glow != null, "Desk lamp carries its own light")
	if glow != null:
		controller.refresh_light_budget()
		_check(glow.visible and glow.light_energy > 0.0, "Desk lamp light is on with local lighting")
		_check(not glow.shadow_enabled, "Desk lamp light casts no shadow")
		controller.set_local_lights_enabled(false)
		_check(not glow.visible, "Desk lamp light follows the lighting setting")
	prop.free()
	controller.free()


# Operating lamp and construction floodlight glow too, and the planner's power setting switches them.
func _test_model_lamps() -> void:
	for file in ["05_operating_lamp.glb", "05_construction_floodlight.glb"]:
		var controller := LIGHTING.new()
		root.add_child(controller)
		var environment := WorldEnvironment.new()
		controller.add_child(environment)
		controller.setup(environment)
		controller.local_lights_enabled = true
		var prop := PROP.instantiate() as RigidBody3D
		prop.set("model_path", "res://models/objects/enviroments/05/lamp/" + file)
		root.add_child(prop)
		await process_frame
		var glow := prop.find_child("BudgetLight", true, false) as Light3D
		_check(glow != null and prop.call("is_lamp") and prop.call("has_display"), "%s is a lamp with a light and a power setting" % file)
		if glow != null:
			controller.refresh_light_budget()
			_check(glow.visible, "%s glows by default" % file)
			prop.call("configure_display", {"power": "off"})
			_check(not glow.visible, "%s goes dark when switched off" % file)
			_check(_lit_lenses(prop) == 0, "%s lens goes dark when switched off" % file)
			prop.call("configure_display", {"power": "on"})
			glow.call("_process", 1.0) # the light fades in over 0.25 s
			_check(glow.visible, "%s glows again when switched on" % file)
			_check(_lit_lenses(prop) > 0, "%s lens glows when switched on" % file)
			prop.call("_put_out_lamp")
			_check(_lit_lenses(prop) == 0 and not glow.visible, "%s lens and light go out when broken" % file)
			prop.call("configure_display", {"power": "on"})
			_check(not glow.visible, "%s stays out after damage when switched on again" % file)
			_check(glow is SpotLight3D and prop.call("get_display_config").has("range"), "%s is a spot with a range setting" % file)
			prop.call("configure_display", {"power": "on", "range": 8.0, "angle": 30.0})
			_check(is_equal_approx((glow as SpotLight3D).spot_range, 8.0) and is_equal_approx((glow as SpotLight3D).spot_angle, 30.0), "%s takes its range and angle from the planner" % file)
			_check(is_equal_approx(float(prop.call("get_display_config")["range"]), 8.0), "%s saves its range in the map record" % file)
		prop.free()
		controller.free()


func _lit_lenses(prop: Node) -> int:
	var count := 0
	for node in prop.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		for surface in (instance.mesh.get_surface_count() if instance.mesh != null else 0):
			var material := instance.get_surface_override_material(surface) as BaseMaterial3D
			if material != null and material.emission_enabled:
				count += 1
	return count


func _test_elevator() -> void:
	var controller := LIGHTING.new()
	root.add_child(controller)
	var environment := WorldEnvironment.new()
	controller.add_child(environment)
	controller.setup(environment)
	controller.local_lights_enabled = true
	var door := ELEVATOR.instantiate() as Node3D
	root.add_child(door)
	var actor := Node3D.new()
	actor.position = Vector3(0, 0, -9.0)
	root.add_child(actor)
	var control := door.get_node("DoorController")
	control.call("configure_player", actor)
	for i in range(5):
		await physics_frame
	var glow := door.find_child("BudgetLight", true, false) as OmniLight3D
	_check(glow != null, "Elevator indicator has a light")
	if glow == null:
		return
	var housing := door.find_child("Indicator_Housing", true, false) as MeshInstance3D
	_check(glow.visible and glow.light_energy < 1.0, "Indicator halo is a small dim glow while the doors are shut")
	_check(_lens_glows(housing), "Indicator lens always glows, even when the doors are shut")
	var dim := _lens_energy(housing)
	_check(dim > 0.0 and dim < 1.0, "Indicator lens is dim while the doors are shut")
	actor.position = Vector3(0, 0, -0.8)
	for i in range(100):
		await physics_frame
	_check(glow.light_energy > 1.0, "Indicator halo brightens when the doors are open")
	_check(_lens_glows(housing), "Indicator lens glows when the doors are open")
	var bright := _lens_energy(housing)
	_check(bright > dim and bright < 4.0, "Indicator lens is brighter when open, but less than the old 4.0")
	_check(not _frame_glows(housing), "Only the lens glows, not the frame")
	actor.position = Vector3(0, 0, -9.0)
	for i in range(220):
		await physics_frame
	_check(glow.light_energy < 1.0, "Indicator halo dims again after the doors close")
	door.free()
	actor.free()
	controller.free()


func _lens_glows(housing: MeshInstance3D) -> bool:
	var material := housing.get_surface_override_material(1) as BaseMaterial3D
	return material != null and material.emission_enabled


func _lens_energy(housing: MeshInstance3D) -> float:
	var material := housing.get_surface_override_material(1) as BaseMaterial3D
	return material.emission_energy_multiplier if material != null else 0.0


func _frame_glows(housing: MeshInstance3D) -> bool:
	var material := housing.get_surface_override_material(0) as BaseMaterial3D
	return material != null and material.emission_enabled


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
		print("FAIL: ", message)
