extends SceneTree
## Thrown debris-sized boxes must be asleep quickly (project sleep thresholds: 0.12 m/s, 0.25 s).

const LIMIT := 1.65 # with Jolt's defaults (0.03 m/s, 0.5 s) the same throw needs ~1.8 s

var _boxes: Array[RigidBody3D] = []
var _time := 0.0
var _failed := false


func _initialize() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(100, 1, 100)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in 60:
		var body := RigidBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 0.1, 0.15)
		shape.shape = box
		body.add_child(shape)
		body.linear_damp = 1.2
		body.angular_damp = 2.5
		body.position = Vector3(rng.randf() * 2.0, 0.5 + rng.randf(), rng.randf() * 2.0)
		body.linear_velocity = Vector3(rng.randf_range(-4, 4), rng.randf() * 3.0, rng.randf_range(-4, 4))
		root.add_child(body)
		_boxes.append(body)


func _physics_process(delta: float) -> bool:
	_time += delta
	var awake := 0
	for body in _boxes:
		awake += int(not body.sleeping)
	if awake == 0 or _time > LIMIT:
		if awake > 0:
			push_warning("FAIL: %d of %d boxes still awake after %.2f s" % [awake, _boxes.size(), _time])
			print("FAIL: %d boxes still awake after %.2f s" % [awake, _time])
			_failed = true
		else:
			print("debris settle tests passed (all asleep after %.2f s)" % _time)
		quit(1 if _failed else 0)
		return true
	return false
