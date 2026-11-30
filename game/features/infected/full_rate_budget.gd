extends RefCounted
## Caps how many enemies get the every-step simulation. Inside the full-simulation range only the MAX_FULL enemies
## nearest to the target run at full rate; the rest of that crowd runs as the in-view tier beyond it (AI every 4th step,
## move_and_slide every 2nd). An enemy within CLOSE metres always keeps full rate, so attackers are never degraded.
## Measured on the target hardware: frame time grew ~4 ms per near enemy, while far and lazy enemies were nearly free.
const MAX_FULL := 10
const CLOSE_SQ := 9.0
const REFRESH_FRAMES := 6

static var _frame := -1000000
static var _full := {}


static func is_full(enemy: Node3D, target_position: Vector3, distance_sq: float) -> bool:
	if distance_sq < CLOSE_SQ:
		return true
	var frame := Engine.get_physics_frames()
	if frame - _frame >= REFRESH_FRAMES or frame < _frame:
		_frame = frame
		_rank(enemy.get_tree(), target_position)
	return _full.has(enemy.get_instance_id())


static func _rank(tree: SceneTree, target_position: Vector3) -> void:
	var ranked: Array[Array] = []
	for other in tree.get_nodes_in_group("infected_alive"):
		var offset: Vector3 = (other as Node3D).global_position - target_position
		offset.y = 0.0
		ranked.append([offset.length_squared(), other.get_instance_id()])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_full.clear()
	for index in mini(MAX_FULL, ranked.size()):
		_full[ranked[index][1]] = true


## For tests: forget the last ranking.
static func reset() -> void:
	_frame = -1000000
	_full.clear()
