extends Node
## Effects-root-local FIFO and bounded storage of reusable generic box fragments.
const MAX_POOLED := 40
# A fresh piece outlives the budget for this long, up to the quality level's burst of live pieces, so one blast
# never shrinks the debris of the object it just broke while it is still flying.
const MIN_VISIBLE_MSEC := 6000
const SETTLED := preload("res://game/presentation/office_floor/settled_debris.gd")
const BAKED := preload("res://game/presentation/office_floor/table_baked_pieces.gd")
const DAMAGE_PATH := "res://game/presentation/office_floor/environment_damage.gd" # loaded lazily: it preloads the fragment, which preloads this file
const QUALITY := preload("res://game/core/vfx/public/destruction_quality.gd")
# A piece left to rest folds into the settled batch after this long at rest,
# or after SETTLE_FAR_SECONDS once the player has walked away from it.
const SETTLE_CHECK_SECONDS := 0.5
const SETTLE_NEAR_SECONDS := 10.0
const SETTLE_FAR_SECONDS := 5.0
const SETTLE_FAR_DISTANCE := 8.0
# A piece awake this long that only creeps (rolling or jittering) is put to sleep: Jolt simulates it every step.
const MAX_AWAKE_SECONDS := 4.0
const CREEP_SPEED := 0.8
const CREEP_SPIN := 3.0
const FLOOR_TOP := 0.0135
const FRAGMENT_PATH := "res://game/presentation/office_floor/environment_fragment.gd"
var active: Dictionary = {}
var _fifo: Array[Dictionary] = []
var _head := 0
var _pool: Array[RigidBody3D] = []
var created_chunks := 0
var reused_chunks := 0
var _allocated: Array[WeakRef] = []
var _settled: Node3D
var _baked: Node3D
var _settle_clock := 0.0


func _ready() -> void:
	_settled = SETTLED.new()
	_settled.name = "SettledPieces"
	add_child(_settled)
	_baked = BAKED.new()
	_baked.name = "BakedPieces"
	add_child(_baked)


func _process(delta: float) -> void:
	_settle_clock += delta
	if _settle_clock < SETTLE_CHECK_SECONDS:
		return
	_settle_clock = 0.0
	_trim_budget()
	settle_resting(SETTLE_CHECK_SECONDS)
	_wake_baked()


# One pass for all pieces: the hero kicks any loose piece it walks into (sleeping ones included).
func _physics_process(_delta: float) -> void:
	if active.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var here := player.global_position
	for reference: WeakRef in active.values():
		var body := reference.get_ref() as RigidBody3D
		if body == null:
			continue
		var offset := body.global_position - here
		if absf(offset.y) <= 1.4 and offset.x * offset.x + offset.z * offset.z <= 0.7:
			body.call("kick_from", offset)


func register(body: RigidBody3D) -> void:
	var id := body.get_instance_id()
	var reference: WeakRef = weakref(body)
	active[id] = reference
	_fifo.append({"id": id, "reference": reference, "time": Time.get_ticks_msec()})
	_trim_budget()
	_compact()


func _trim_budget() -> void:
	while active.size() > QUALITY.piece_budget():
		var oldest := _pop_oldest(active.size() <= QUALITY.piece_burst())
		if oldest == null:
			break
		oldest.call("expire_fast")


# Medium quality: baked pieces next to the player become loose bodies again (they can be pushed and
# shot). Only while the piece budget has room, so waking never makes the budget bake them right back.
func _wake_baked() -> void:
	var radius := QUALITY.wake_near()
	@warning_ignore("integer_division")
	var budget_share := QUALITY.piece_budget() * 3 / 4
	if radius <= 0.0 or _baked.count() == 0 or active.size() >= budget_share:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var effects := get_parent() as Node3D
	if player == null or effects == null:
		return
	var damage: GDScript = load(DAMAGE_PATH)
	for record in _baked.call("release_near", player.global_position, radius, QUALITY.WAKE_PER_CHECK):
		damage.spawn_loose(effects, record.mesh, record.material, record.shadow, record.transform)


# Draws the piece's model in the baked batch and frees its body. A piece that is not lying on the
# floor (flying, lodged in a frame, propped up) is dropped straight down onto the floor first.
func bake(body: RigidBody3D) -> void:
	for child in body.get_children():
		if child is MeshInstance3D:
			var visual := child as MeshInstance3D
			var drop := 0.0
			if visual.mesh != null:
				var box: AABB = visual.global_transform * visual.get_aabb()
				drop = maxf(box.position.y - FLOOR_TOP, 0.0)
			_baked.call("bake", visual, drop)
			break
	body.call("retire_from_budget")
	body.queue_free()


func unregister(body: RigidBody3D) -> void:
	active.erase(body.get_instance_id())
	if active.is_empty():
		_fifo.clear()
		_head = 0


func _pop_oldest(spare_fresh: bool = false) -> RigidBody3D:
	while _head < _fifo.size():
		var record := _fifo[_head]
		var id: int = record.id
		if spare_fresh and active.has(id) and Time.get_ticks_msec() - int(record.get("time", 0)) < MIN_VISIBLE_MSEC:
			return null
		_head += 1
		if not active.has(id) or active[id] != record.reference:
			continue
		var body := active[id].get_ref() as RigidBody3D
		active.erase(id)
		if body != null and not body.is_queued_for_deletion():
			return body
	return null


func _compact() -> void:
	if _head >= 128:
		_fifo = _fifo.slice(_head)
		_head = 0
	# Directly freed fragments leave tombstones without overflowing the budget; drop them once they
	# outnumber the live entries (rebuilding on every register was quadratic in a big blast).
	if _fifo.size() > maxi(256, active.size() * 2):
		_fifo = _fifo.filter(func(record: Dictionary) -> bool: return active.has(record.id) and active[record.id] == record.reference)
		_head = 0


func acquire(size: Vector3, tint: Color) -> RigidBody3D:
	var body: RigidBody3D
	if not _pool.is_empty():
		body = _pool.pop_back()
		reused_chunks += 1
		body.request_ready()
	else:
		_allocated = _allocated.filter(func(reference: WeakRef) -> bool: return reference.get_ref() != null)
		# Bound simultaneous active + fading allocations during a destruction burst.
		if _allocated.size() >= QUALITY.piece_budget() + MAX_POOLED:
			return null
		body = _make_chunk()
		_allocated.append(weakref(body))
		created_chunks += 1
	body.set("pool_owner", self)
	if body.has_meta("debris_fading"):
		body.remove_meta("debris_fading")
	body.freeze = false
	PhysicsCost.woke(body, &"fragment_reuse")
	body.sleeping = false
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.scale = Vector3.ONE
	body.set("rest_time", 0.0)
	body.visible = true
	body.process_mode = Node.PROCESS_MODE_INHERIT
	var shape := body.get_node("Shape") as CollisionShape3D
	(shape.shape as BoxShape3D).size = size
	var visual := body.get_node("Visual") as MeshInstance3D
	visual.scale = Vector3.ONE
	(visual.mesh as BoxMesh).size = size
	(visual.material_override as StandardMaterial3D).albedo_color = tint
	return body


func _make_chunk() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.set_script(load(FRAGMENT_PATH))
	body.mass = 0.15
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.roughness = 0.9
	visual.material_override = material
	body.add_child(visual)
	return body


func recycle(body: RigidBody3D) -> void:
	unregister(body)
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_physics_process(false)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.visible = false
	body.source = null
	body.get_parent().remove_child(body)
	if _pool.size() < MAX_POOLED and not is_queued_for_deletion():
		_pool.append(body)
	else:
		body.queue_free()


# Adds `step` seconds to every resting piece and folds the ones that have rested
# long enough into the settled batch. Pieces are recycled as if they expired.
func settle_resting(step: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	for id in active.keys():
		var body := active[id].get_ref() as RigidBody3D
		if body == null or body.is_queued_for_deletion() or body.has_meta("debris_fading"):
			continue
		_calm_creeping(body, step)
		if not _is_box_chunk(body):
			if body.sleeping and body.has_method("unstick"):
				body.call("unstick")
			continue
		if not body.sleeping:
			body.set("rest_time", 0.0)
			continue
		body.set("rest_time", float(body.get("rest_time")) + step)
		if not _rested_enough(body, player):
			continue
		if not _fold_into_batch(body):
			return


func _calm_creeping(body: RigidBody3D, step: float) -> void:
	if body.sleeping:
		body.set("awake_time", 0.0)
		return
	var awake: float = float(body.get("awake_time")) + step
	body.set("awake_time", awake)
	if awake >= MAX_AWAKE_SECONDS and body.linear_velocity.length() < CREEP_SPEED and body.angular_velocity.length() < CREEP_SPIN:
		body.sleeping = true


# Only pooled box chunks fold; pieces cut from a real model keep their own mesh.
func _is_box_chunk(body: RigidBody3D) -> bool:
	var visual := body.get_node_or_null("Visual") as MeshInstance3D
	return visual != null and visual.mesh is BoxMesh and visual.material_override is StandardMaterial3D


func _rested_enough(body: RigidBody3D, player: Node3D) -> bool:
	var rest: float = body.get("rest_time")
	if rest >= SETTLE_NEAR_SECONDS:
		return true
	var far := player == null or body.global_position.distance_to(player.global_position) > SETTLE_FAR_DISTANCE
	return far and rest >= SETTLE_FAR_SECONDS


func _fold_into_batch(body: RigidBody3D) -> bool:
	var visual := body.get_node("Visual") as MeshInstance3D
	var size := (visual.mesh as BoxMesh).size
	var piece_basis := visual.global_basis * Basis.from_scale(size)
	var tint := (visual.material_override as StandardMaterial3D).albedo_color
	if not _settled.call("add", Transform3D(piece_basis, visual.global_position), size, tint):
		return false
	body.call("retire_from_budget")
	recycle(body)
	return true


func _exit_tree() -> void:
	for body in _pool:
		body.free()
	_pool.clear()
	active.clear()
	_fifo.clear()
	_allocated.clear()
	_head = 0
