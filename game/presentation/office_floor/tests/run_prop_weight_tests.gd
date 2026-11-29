extends SceneTree
## prop_weight_v1 (ADR-0032): item weights, walking pushes limited by weight
## and character strength, feet kicking light items aside instead of blocking,
## and every gunshot shoving loose items by their weight.

const WEIGHT := preload("res://game/presentation/office_floor/prop_weight.gd")
const BULLET_PUSH := preload("res://game/presentation/office_floor/bullet_push.gd")
const PROP_SCENE := preload("res://game/presentation/office_floor/public/props/environment_prop.tscn")
const MODELS := "res://models/objects/enviroments/"
const BOX := MODELS + "04/04_cardboard_box_closed.glb"
const CRATE := MODELS + "04/04_crate_large_broken.glb"
const VENDING := MODELS + "02/vending/02_vending_automat_1_dented.glb"
const MUG := MODELS + "09/glass_mug/09_mug.glb"
const SMALL_BOX := MODELS + "04/04_cardboard_boxes_1.glb"
const CHAIR := MODELS + "06/06_simple_chair.glb"
const TRASH_BIN := MODELS + "09/bin_bucket_mop/09_trash_bin.glb"
const LONG_TABLE := MODELS + "07/07_table_longest.glb"
const RACK := MODELS + "03/03_server_rack.glb"

# Mirrors the player/infected contact loop: pushes use the intended motion.
class Walker:
	extends CharacterBody3D
	var walk := Vector3.ZERO
	var push_strength := 1.0
	func _physics_process(delta: float) -> void:
		velocity = Vector3(walk.x, velocity.y - 24.0 * delta, walk.z)
		if is_on_floor():
			velocity.y = 0.0
		var intended := Vector3(velocity.x, 0.0, velocity.z)
		move_and_slide()
		for i in get_slide_collision_count():
			var collider := get_slide_collision(i).get_collider()
			if collider != null and collider.has_method("push_from_character"):
				collider.call("push_from_character", global_position, intended, push_strength)

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_rules()
	await _test_box_is_pushed()
	await _test_weight_slows_push()
	await _test_strength()
	await _test_heavy_blocks()
	await _test_kicks()
	await _test_shots_move_items()
	await _test_server_rack_stays_put()
	await _test_paint_can_flies_off()
	_test_barrel_knock_is_metal()
	print("Prop weight tests: %d failure(s)." % failures)
	quit(failures)


func _test_rules() -> void:
	_expect(WEIGHT.weight_kg("04_cardboard_box_closed.glb", 1.0) < WEIGHT.weight_kg("04_military_crate.glb", 0.1), "Cardboard weighs less than a military crate.")
	_expect(is_equal_approx(WEIGHT.weight_kg("09_tablet.glb", 1.0), 0.6) and is_equal_approx(WEIGHT.weight_kg("09_toilet_paper_roll_v.glb", 1.0), 0.12), "Specific small items are not mistaken for tables or toilets.")
	_expect(is_equal_approx(WEIGHT.weight_kg("unknown_thing.glb", 0.5), 30.0), "Unknown models fall back to a volume estimate.")
	_expect(WEIGHT.push_speed(3.0, 1.0, 6.0) > WEIGHT.push_speed(12.0, 1.0, 6.0) * 2.0, "A light item slides much faster than a heavy one.")
	for pallet in ["15_pallet_timber.glb", "15_pallet_drywall_flat.glb", "15_pallet_drywall_flat_full.glb", "15_pallet_drywall_on_edge.glb", "15_pallet_concrete_blocks.glb", "15_pallet_concrete_blocks_double.glb", "15_pallet_mix_sacks.glb", "04_crate_canvas_large.glb"]:
		var weight := WEIGHT.weight_kg(pallet, 0.1)
		_expect(weight >= 250.0 and not WEIGHT.is_kickable(weight, Vector3(1.2, 0.2, 1.0)) and BULLET_PUSH.speed("RIFLE", weight) < 0.01, "Heavy prop %s is too light to move." % pallet)
	for heavy in ["08_office_desk_2.glb", "02_vending_automat_2_dented.glb", "03_file_cabinet_largest.glb", "03_file_cabinet_large_shelf_fancy.glb"]:
		_expect(WEIGHT.known_weight(heavy) >= WEIGHT.HEAVY_KG, "Desk, vending machine or large cabinet %s is not heavy." % heavy)
	_expect(WEIGHT.push_speed(3.0, 1.0, 6.0) < 6.0 * 0.7, "Even a light box slows the walker down.")
	_expect(not WEIGHT.can_push(32.0, 1.0) and WEIGHT.can_push(32.0, 2.0), "A military crate needs a Brute's strength.")
	_expect(not WEIGHT.can_push(240.0, 3.2), "Nobody walks a vending machine across the floor.")
	_expect(WEIGHT.kick_speed(0.02, 1.0, 6.0) > WEIGHT.kick_speed(1.2, 1.0, 6.0), "Lighter items are kicked further.")
	_expect(WEIGHT.is_kickable(0.35, Vector3(0.14, 0.12, 0.14)), "A mug is kicked aside.")
	_expect(not WEIGHT.is_kickable(3.0, Vector3(0.43, 0.43, 0.4)), "A full cardboard box is pushed, not kicked.")


func _stage() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 3 # As the mission floor.
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	floor_body.add_child(shape)
	stage.add_child(floor_body)
	floor_body.position = Vector3(0, -0.5, 0)
	return stage


func _prop(stage: Node3D, model: String, at: Vector3) -> RigidBody3D:
	var prop := PROP_SCENE.instantiate() as RigidBody3D
	prop.set("model_path", model)
	stage.add_child(prop)
	prop.global_position = at
	return prop


func _walker(stage: Node3D, at: Vector3, strength := 1.0) -> Walker:
	var walker := Walker.new()
	walker.collision_layer = 1
	walker.collision_mask = 3
	walker.push_strength = strength
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.8
	shape.shape = capsule
	walker.add_child(shape)
	stage.add_child(walker)
	walker.global_position = at
	return walker


# Lets the item settle, then walks toward +X for `seconds`; returns the item's travel.
func _walk_into(model: String, seconds: float, strength := 1.0, weight_override := -1.0) -> Dictionary:
	var stage := _stage()
	var prop := _prop(stage, model, Vector3(2.0, 0.05, 0))
	if weight_override > 0.0:
		prop.set("weight_kg", weight_override)
	for frame in 30:
		await physics_frame
	var walker := _walker(stage, Vector3(0, 0.92, 0), strength)
	var start := prop.global_position
	await physics_frame
	walker.walk = Vector3(5.0, 0, 0)
	await create_timer(seconds).timeout
	var result := {"moved": Vector2(prop.global_position.x - start.x, prop.global_position.z - start.z).length(), "walked": walker.global_position.x, "weight": float(prop.get("weight_kg"))}
	stage.queue_free()
	await process_frame
	return result


func _test_box_is_pushed() -> void:
	var result := await _walk_into(BOX, 1.5)
	_expect(float(result["moved"]) > 1.0, "Walking into a cardboard box pushes it (moved %.2f m)." % float(result["moved"]))
	_expect(float(result["walked"]) > 2.0, "The box does not stop the walker dead (walked %.2f m)." % float(result["walked"]))
	_expect(float(result["walked"]) < 5.0 * 1.5 * 0.85, "Pushing a box is slower than walking freely (walked %.2f m)." % float(result["walked"]))


func _test_weight_slows_push() -> void:
	var light := await _walk_into(BOX, 1.5)
	var heavy := await _walk_into(CRATE, 1.5)
	_expect(float(heavy["weight"]) > float(light["weight"]), "The wooden crate is heavier than the box.")
	_expect(float(heavy["moved"]) < float(light["moved"]) * 0.75, "A heavier crate moves less (box %.2f m, crate %.2f m)." % [float(light["moved"]), float(heavy["moved"])])
	_expect(float(heavy["moved"]) > 0.15, "The player can still shift a 12 kg crate (moved %.2f m)." % float(heavy["moved"]))


func _test_strength() -> void:
	var player := await _walk_into(CRATE, 1.2, 1.0, 32.0)
	var brute := await _walk_into(CRATE, 2.0, 2.0, 32.0)
	_expect(float(player["moved"]) < 0.08, "The player cannot push a 32 kg crate (moved %.2f m)." % float(player["moved"]))
	_expect(float(brute["moved"]) > 0.15, "A Brute shoves the 32 kg crate (moved %.2f m)." % float(brute["moved"]))


func _test_heavy_blocks() -> void:
	var result := await _walk_into(VENDING, 1.0, 3.2)
	_expect(float(result["moved"]) < 0.05, "Even a Colossus cannot walk a vending machine away (moved %.2f m)." % float(result["moved"]))


func _test_kicks() -> void:
	for model in [MUG, SMALL_BOX]:
		var stage := _stage()
		var prop := _prop(stage, model, Vector3(1.2, 0.05, 0))
		for frame in 30:
			await physics_frame
		_expect(prop.collision_layer == 4 and bool(prop.get_meta(&"kickable_prop", false)), "%s is kickable and does not block characters." % model.get_file())
		var walker := _walker(stage, Vector3(0, 0.92, 0))
		var start := prop.global_position
		await physics_frame
		walker.walk = Vector3(5.0, 0, 0)
		await create_timer(0.8).timeout
		_expect(walker.global_position.x > 3.0, "%s does not stop the walker (walked %.2f m)." % [model.get_file(), walker.global_position.x])
		_expect(prop.global_position.distance_to(start) > 0.3, "%s is kicked away (moved %.2f m)." % [model.get_file(), prop.global_position.distance_to(start)])
		stage.queue_free()
		await process_frame


# Weight controls the initial push; collider shape/contact affects final travel.
func _test_shots_move_items() -> void:
	_expect(BULLET_PUSH.speed("PISTOL", 2.5) > BULLET_PUSH.speed("PISTOL", 4.5) and BULLET_PUSH.speed("PISTOL", 4.5) > BULLET_PUSH.speed("PISTOL", 150.0) * 10.0, "Weight still scales the gentle bullet nudge.")
	_expect(BULLET_PUSH.speed("PISTOL", 0.01) <= .35, "Ordinary shots have a gentle speed ceiling.")
	_expect(BULLET_PUSH.speed("RIFLE", 4.5) > BULLET_PUSH.speed("UZI", 4.5), "A rifle nudges harder than an Uzi below the cap.")
	var stage := _stage()
	var props := [_prop(stage, CHAIR, Vector3(0, 5, 0)), _prop(stage, TRASH_BIN, Vector3(4, 5, 0)), _prop(stage, LONG_TABLE, Vector3(10, 5, 0))]
	# Isolate shot momentum from floor friction without replacing the actual public props.
	for item: RigidBody3D in props:
		item.gravity_scale = 0
		item.collision_mask = 0
		item.freeze = false
	await physics_frame
	await physics_frame
	for shot in 3:
		for item: RigidBody3D in props:
			item.call("take_projectile_hit", 6.0, item.global_position + Vector3(0, .4, 0), Vector3.UP, Vector3.RIGHT, "PISTOL")
		await physics_frame
		await physics_frame
	for item: RigidBody3D in props:
		_expect(item.linear_velocity.x > 0 and item.linear_velocity.x <= .36, "A real loose prop is nudged without being launched (%.3f m/s)." % item.linear_velocity.x)
		_expect(absf(item.linear_velocity.y) < .001, "Shots add no hop to a real prop.")
	stage.queue_free()
	await process_frame


## Server racks (issue 303) are too heavy to move: they stay frozen, so shots
## and walking pushes leave them where they stand, before and after damage.
func _test_server_rack_stays_put() -> void:
	var stage := _stage()
	var rack := _prop(stage, RACK, Vector3(0, 0.05, 0))
	for frame in 40:
		await physics_frame
	var start := rack.global_position
	for shot in 3:
		rack.call("take_projectile_hit", 6.0, rack.global_position + Vector3(0, 0.4, 0), Vector3.UP, Vector3(1, 0, 0), "RIFLE")
		await create_timer(0.15).timeout
	await create_timer(0.8).timeout
	_expect(rack.freeze, "A server rack is frozen in place.")
	_expect(rack.global_position.distance_to(start) < 0.01, "Rifle shots do not move a server rack (%.3f m)." % rack.global_position.distance_to(start))
	stage.queue_free()
	await process_frame


## A paint can (2.8 kg) is too light for a nudge to show: a rifle hit throws it off the floor, like a bottle.
func _test_paint_can_flies_off() -> void:
	var stage := _stage()
	var can := _prop(stage, MODELS + "15/15_paint_bucket.glb", Vector3(0, 0.6, 0))
	for frame in 30:
		await physics_frame
	var start := can.global_position
	can.call("take_projectile_hit", 6.0, can.global_position + Vector3(0, 0.2, 0), Vector3.UP, Vector3(1, 0, 0), "AK")
	for frame in 60:
		await physics_frame
	_expect(can.global_position.distance_to(start) > 0.3, "An AK hit throws a paint can off the floor (%.2f m)." % can.global_position.distance_to(start))
	_expect(not BULLET_PUSH.flies_off(MODELS + "15/15_paint_bucket.glb", "PISTOL") and not BULLET_PUSH.flies_off(MODELS + "15/15_paint_bucket.glb", "UZI") and BULLET_PUSH.flies_off(MODELS + "15/15_paint_bucket.glb", "SHOTGUN"), "Pistol and Uzi rounds do not throw a paint can, a shotgun does.")
	_expect(BULLET_PUSH.flies_off(MODELS + "15/15_barrel_blue.glb", "AK") and not BULLET_PUSH.flies_off(MODELS + "15/15_barrel_blue.glb", "PISTOL"), "A barrel flies from a rifle hit, not from a pistol.")
	_expect(BULLET_PUSH.flies_off(MODELS + "05/monitor/05_monitor_destructible.glb", "AK") and BULLET_PUSH.flies_off(MODELS + "05/05_desk_phone.glb", "SHOTGUN") and not BULLET_PUSH.flies_off(MODELS + "05/monitor/05_monitor_destructible.glb", "PISTOL") and not BULLET_PUSH.flies_off(MODELS + "05/lamp/05_lamp.glb", "UZI"), "Monitors and desk phones fly from rifle and shotgun hits, not pistol or Uzi.")
	stage.queue_free()
	await process_frame


## A barrel lands and rings like metal; its material is metal.
func _test_barrel_knock_is_metal() -> void:
	var stage := _stage()
	var barrel := _prop(stage, MODELS + "15/15_barrel_blue.glb", Vector3(0, 3, 0))
	var watcher := barrel.get_node_or_null("ImpactSound")
	_expect(watcher != null and watcher.get("event") == &"fall_metal", "A barrel's landing sound is metal, not wood.")
	_expect(str(barrel.call("get_projectile_material", -1)) == "metal", "A barrel costs bullets as metal (spec 26.11.2026).")
	stage.queue_free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
	else:
		print("ok: ", message)
