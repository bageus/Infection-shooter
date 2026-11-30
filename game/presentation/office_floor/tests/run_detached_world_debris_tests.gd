extends SceneTree
## Debris and fragments are not spawned (nor pushed) when their effects root is outside the scene tree:
## Jolt refuses apply_central_impulse on a body that has no physics space.

const DEBRIS := preload("res://game/presentation/office_floor/debris_lifecycle.gd")

var failures := 0


class Host extends Node3D:
	var effects_root: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var detached := Node3D.new()
	var host := Host.new()
	host.effects_root = detached
	DEBRIS.spawn_chunks(host, AABB(Vector3.ZERO, Vector3.ONE), Color.RED, 6, Vector3.UP, Vector3.ZERO, true)
	if detached.get_child_count() != 0:
		failures += 1
		printerr("FAIL: chunks were spawned into a world outside the tree")
	detached.free()
	host.free()
	print("Detached world debris tests: %d failures" % failures)
	quit(1 if failures else 0)
