extends SceneTree
## A delayed blast split on a piece the pool already took back (out of the tree) does nothing instead of pushing it with an impulse.

const BREAKUP := preload("res://game/presentation/office_floor/environment_prop_breakup.gd")

var failures := 0


func _initialize() -> void:
	var body := RigidBody3D.new()
	var pooled := RigidBody3D.new() # never added to the tree, as a recycled fragment
	BREAKUP.hit_fragment(body, null, pooled, Vector3.ZERO, Vector3.FORWARD, true)
	if pooled.linear_velocity != Vector3.ZERO:
		failures += 1
		push_error("FAIL: a pooled fragment was pushed")
	body.free()
	pooled.free()
	print("Breakup pooled fragment tests: %d failure(s)." % failures)
	quit(failures)
