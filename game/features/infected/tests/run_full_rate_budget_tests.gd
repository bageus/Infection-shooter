extends SceneTree
## Only the MAX_FULL nearest enemies (and anyone within CLOSE metres) keep the every-step simulation.

const BUDGET := preload("res://game/features/infected/full_rate_budget.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	BUDGET.reset()
	var foes: Array[Node3D] = []
	for index in 15:
		var foe := Node3D.new()
		root.add_child(foe)
		foe.add_to_group("infected_alive")
		foe.position = Vector3(4.0 + index, 0.0, 0.0) # 4 m ... 18 m from the target at the origin
		foes.append(foe)
	var full := 0
	for foe in foes:
		full += int(BUDGET.is_full(foe, Vector3.ZERO, foe.position.length_squared()))
	_check(full == BUDGET.MAX_FULL, "The %d nearest of 15 keep full rate (got %d)" % [BUDGET.MAX_FULL, full])
	_check(BUDGET.is_full(foes[0], Vector3.ZERO, foes[0].position.length_squared()) and not BUDGET.is_full(foes[14], Vector3.ZERO, foes[14].position.length_squared()), "The nearest keeps it and the farthest loses it")
	_check(BUDGET.is_full(foes[14], Vector3.ZERO, 4.0), "Anyone within 3 m keeps full rate whatever the ranking says")
	for foe in foes:
		foe.free()
	BUDGET.reset()
	print("Full rate budget tests: %d failure(s)." % failures)
	quit(failures)


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
