extends Node3D

const MEMORY_GUARD := preload("res://game/core/vfx/public/memory_guard.gd")
const MARK := preload("res://game/presentation/office_floor/blood_mark_3d.gd")
const SURFACES := preload("res://game/presentation/office_floor/blood_surface_query.gd")
const FIFO := preload("res://game/presentation/office_floor/blood_mark_fifo.gd")
const BAKE := preload("res://game/presentation/office_floor/blood_floor_bake.gd")

var max_marks := 128
var per_surface_limit := 0
## 0 keeps a mark until the budget needs its slot.
var lifetime := 0.0
## Marks farther than unload_distance from the camera leave the scene tree and
## wait as data in _dormant, unless they are inside the camera frustum; they come
## back once the camera is within load_distance or the mark is on screen again.
var unload_distance := 30.0
var load_distance := 22.0
var dormant_limit := 400
const RELOADS_PER_TICK := 4
var fade_seconds := 1.2
var settings: Dictionary = {}
var container: Node3D
var _clock := 0.0
var _next_id := 0
var _records: Dictionary = {}
var _pending: Array[Dictionary] = []
var _deaths: Array[Dictionary] = []
var _death_ids: Dictionary = {}
var _surfaces: Dictionary = {}
var _active := FIFO.new()
# Hero blood marks kept while the hero is below half health: never picked by budget eviction.
var _kept := FIFO.new()
const KEPT_LIMIT := 60
var _fading := 0
var _dormant: Array[Dictionary] = []
var _camera_point := Vector3.ZERO
var _camera: Camera3D
var _has_camera := false
var _timer: Timer
var _floor_bake: Node3D
var _last_reason := ""


func _ready() -> void:
	container = Node3D.new()
	container.name = "BloodMarks"
	add_child(container)
	_timer = Timer.new()
	_timer.wait_time = 0.1
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.timeout.connect(_maintenance)
	add_child(_timer)
	if settings.get("floor_bake", false):
		_floor_bake = BAKE.new() as Node3D
		_floor_bake.set("settings", settings)
		add_child(_floor_bake)


func submit(definition: Dictionary, surface: Dictionary) -> void:
	if MEMORY_GUARD.low() or definition.is_empty() or SURFACES.resolve(surface).is_empty():
		return
	if not _admit(definition, surface):
		if _pending.size() >= 16:
			_pending.pop_front()
		_pending.append({"definition": definition, "surface": surface, "until": _clock + 3.0})
	_wake()


func schedule_pool(death_id: int, definition: Dictionary, surface: Dictionary, delay: float) -> void:
	if _death_ids.has(death_id):
		_log("pool skipped: death %d already has one" % death_id)
		return
	_death_ids[death_id] = true
	_log("pool scheduled: death %d delay %.2f paused %s timer %s" % [death_id, delay, get_tree().paused, _timer != null and not _timer.is_stopped()])
	if not definition.is_empty() and not surface.is_empty():
		if get_tree().paused:
			# Game-over freezes simulation; still show the already reported death.
			definition = definition.duplicate()
			definition["pool"] = false
			_admit(definition, surface)
			return
		_deaths.append({"definition": definition, "surface": surface, "due": _clock + delay})
		_wake()


func _admit(definition: Dictionary, surface: Dictionary, evict: bool = true) -> bool:
	var hit := SURFACES.resolve(surface)
	if hit.is_empty():
		return true
	var body: Node3D = hit["collider"]
	var key := body.get_instance_id()
	var state: Dictionary = _surfaces[key] if _surfaces.has(key) else {"count": 0, "fading": 0, "active": FIFO.new()}
	if per_surface_limit > 0 and state["count"] >= per_surface_limit:
		_last_reason = "surface limit %d" % per_surface_limit
		if evict and state["active"].first >= 0 and state["fading"] == 0:
			_retire(state["active"].first)
		return false
	var limit := maxi(max_marks, 1)
	# Fading marks no longer count: a full budget retires the oldest mark and draws the new one at once,
	# so fresh blood is never held back or dropped behind old stains. The hard ceiling bounds the fade queue.
	if _records.size() >= limit + maxi(int(limit * 0.25), 1):
		_last_reason = "budget full %d/%d" % [_records.size(), limit]
		return false
	if _records.size() - _fading >= limit and evict and _active.first >= 0:
		_retire(_active.first)
	var keep: bool = definition.get("keep", false)
	var mark := MARK.new() as Node3D
	container.add_child(mark)
	var render_definition := definition.duplicate()
	if render_definition.has("local_basis"):
		render_definition["basis"] = (body.global_basis * render_definition["local_basis"]).orthonormalized()
	if not mark.call("configure", hit, render_definition, settings):
		# An unsupported projection is not a rendered mark and consumes no budget.
		_log("not drawn: projection gave no geometry at %s on %s" % [hit["position"], body.name])
		mark.free()
		return true
	_next_id += 1
	var expires := _clock + lifetime if lifetime > 0.0 else INF
	_records[_next_id] = {"mark": weakref(mark), "key": key, "expires": expires, "fading": false, "definition": definition, "surface": surface, "position": hit["position"], "keep": keep}
	_log_mark(mark, hit, definition)
	state["count"] += 1
	state["active"].append(_next_id)
	_surfaces[key] = state
	if keep:
		_kept.append(_next_id)
		@warning_ignore("integer_division")
		if evict and _kept.size > mini(KEPT_LIMIT, limit / 2):
			_retire(_kept.first)
	else:
		_active.append(_next_id)
	_wake()
	return true


func _maintenance() -> void:
	_clock += 0.1
	_read_camera()
	for request in _deaths.duplicate():
		if request["due"] <= _clock:
			_log("pool due: submitting")
			submit(request["definition"], request["surface"])
			_deaths.erase(request)
	for id in _records.keys():
		var mark := (_records[id]["mark"] as WeakRef).get_ref() as Node3D
		if mark == null:
			_remove(id)
		elif not _surface_alive(mark):
			_remove(id)
		elif _records[id]["expires"] <= _clock:
			_retire(id)
		elif _has_camera and not _records[id]["fading"] and _camera_point.distance_to(_records[id]["position"]) > unload_distance and not _on_screen(_records[id]["position"]):
			_unload(id)
	for request in _pending.duplicate():
		if request["until"] < _clock or _admit(request["definition"], request["surface"]):
			_pending.erase(request)
	_reload_near_dormant()
	_sleep_if_empty()


func _read_camera() -> void:
	_camera = get_viewport().get_camera_3d() if is_inside_tree() else null
	_has_camera = _camera != null
	if _has_camera:
		_camera_point = _camera.global_position


# Whole visible area counts: a mark the camera sees stays drawn at any distance.
func _on_screen(point: Vector3) -> bool:
	return _camera != null and _camera.is_position_in_frustum(point)


# Frees a far mark but keeps what is needed to draw it again later.
func _unload(id: int) -> void:
	var record: Dictionary = _records[id]
	if _bake_floor(record):
		_remove(id)
		return
	_dormant.append({"definition": record["definition"], "surface": record["surface"], "position": record["position"]})
	if _dormant.size() > dormant_limit:
		_dormant.pop_front()
	_remove(id)


# Floor marks become permanent stains in the bake layer instead of being discarded.
func _bake_floor(record: Dictionary) -> bool:
	var mark := (record["mark"] as WeakRef).get_ref() as Node3D
	if _floor_bake == null or mark == null or not mark.is_inside_tree() or mark.global_basis.y.dot(Vector3.UP) <= 0.9:
		return false
	var definition: Dictionary = record["definition"]
	return _floor_bake.call("stamp", definition["texture"], definition["tint"], definition["footprint"], record["position"], mark.global_basis, definition.get("normal"))


func _reload_near_dormant() -> void:
	if not _has_camera or _dormant.is_empty():
		return
	var reloaded := 0
	for entry in _dormant.duplicate():
		if reloaded >= RELOADS_PER_TICK:
			break
		if _camera_point.distance_to(entry["position"]) > load_distance and not _on_screen(entry["position"]):
			continue
		if _admit(entry["definition"], entry["surface"], false):
			_dormant.erase(entry)
			reloaded += 1


func _wake() -> void:
	# Work can be submitted while the budget is outside the tree; the next submit starts the timer.
	if _timer != null and _timer.is_stopped() and _timer.is_inside_tree():
		_timer.start()


func _sleep_if_empty() -> void:
	if _timer != null and _records.is_empty() and _pending.is_empty() and _deaths.is_empty() and _dormant.is_empty():
		_timer.stop()


func _surface_alive(mark: Node3D) -> bool:
	var surface := (mark.get("surface_ref") as WeakRef).get_ref() as Node3D
	return surface != null and surface.is_inside_tree() and not surface.is_queued_for_deletion()


func _retire(id: int) -> void:
	if not _records.has(id) or _records[id]["fading"]:
		return
	var mark := (_records[id]["mark"] as WeakRef).get_ref() as Node3D
	if mark == null:
		_remove(id)
		return
	_bake_floor(_records[id])
	_records[id]["fading"] = true
	var state: Dictionary = _surfaces[_records[id]["key"]]
	state["fading"] += 1
	_fading += 1
	state["active"].remove(id)
	_active.remove(id)
	_kept.remove(id)
	mark.call("fade_out", fade_seconds, _remove.bind(id))


func _remove(id: int) -> void:
	if not _records.has(id):
		return
	var key: int = _records[id]["key"]
	var state: Dictionary = _surfaces[key]
	state["count"] -= 1
	if _records[id]["fading"]:
		state["fading"] -= 1
		_fading -= 1
	state["active"].remove(id)
	_active.remove(id)
	_kept.remove(id)
	if state["count"] == 0:
		_surfaces.erase(key)
	var mark := (_records[id]["mark"] as WeakRef).get_ref() as Node3D
	if mark != null:
		container.remove_child(mark)
		mark.queue_free()
	_records.erase(id)
	_sleep_if_empty()


func clear_marks() -> void:
	_pending.clear()
	_deaths.clear()
	_death_ids.clear()
	_dormant.clear()
	if _floor_bake != null:
		_floor_bake.call("clear")
	for id in _records.keys():
		_remove(id)
	_sleep_if_empty()


func statistics() -> Dictionary:
	return {"marks": _records.size(), "pending": _pending.size(), "pending_pools": _deaths.size(), "dormant": _dormant.size(), "baked": _floor_bake.call("statistics") if _floor_bake != null else {}}


# F3 / console diagnostics (debug builds only): why a blood mark was or was not drawn.
func _log(message: String) -> void:
	if OS.is_debug_build():
		print("[Blood] t=%.1f %s" % [Time.get_ticks_msec() * 0.001, message])


func _log_mark(mark: Node3D, hit: Dictionary, definition: Dictionary) -> void:
	if not OS.is_debug_build():
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var hit_point: Vector3 = hit["position"]
	var pieces: Array = mark.get("_projected")
	var shown := 0
	for piece in pieces:
		var node := (piece as WeakRef).get_ref() as Node3D
		if node != null and node.is_visible_in_tree():
			shown += 1
	_log("mark %s at %s on %s | footprint %s | decal %s pieces %d visible %d | in tree %s | camera dist %s on screen %s | records %d" % [
		definition.get("category", "?"), hit_point, (hit["collider"] as Node).name, definition["footprint"],
		mark.get("_decal") != null, pieces.size(), shown, mark.is_inside_tree(),
		"%.1f" % camera.global_position.distance_to(hit_point) if camera != null else "no camera",
		camera != null and camera.is_position_in_frustum(hit_point), _records.size() + 1])


func apply_debug() -> void:
	for record in _records.values():
		var mark := (record["mark"] as WeakRef).get_ref() as Node
		if mark != null:
			mark.call("apply_debug")
