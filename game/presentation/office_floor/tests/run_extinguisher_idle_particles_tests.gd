extends SceneTree
## An extinguisher that was never shot keeps its particle systems hidden (visible idle systems cost frame time).

const FX := preload("res://game/presentation/office_floor/extinguisher_hit_fx.tscn")

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var body := RigidBody3D.new()
	root.add_child(body)
	var fx := FX.instantiate() as Node3D
	body.add_child(fx)
	fx.call("configure", body, [] as Array[MeshInstance3D])
	await process_frame
	var jet := fx.get_node("Nozzle/Jet") as GPUParticles3D
	var mist := fx.get_node("Nozzle/Mist") as GPUParticles3D
	_expect(not jet.visible and not mist.visible, "Idle extinguisher particles are hidden")
	fx.call("start", Vector3.ZERO, Vector3.FORWARD)
	_expect(jet.visible and mist.visible and mist.emitting, "A hit shows and starts the spray")
	print("Extinguisher idle particle tests: %d failure(s)." % failures)
	quit(1 if failures > 0 else 0)


func _expect(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + text)
