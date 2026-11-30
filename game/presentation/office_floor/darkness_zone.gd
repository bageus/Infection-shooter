extends Node3D

@export var size := Vector2(4.0, 4.0)
@export_range(0.0, 1.0, 0.05) var darkness := 1.0
@export var permanent := true
@export var reveal_distance := 2.2
@export var door_link_radius := 4.0
@export var require_door_open := true
## Exploration zones sharing a room_id (> 0) are one room under solid fog: it lifts while the
## player is inside, and otherwise shows only what the camera sees through open doors and glass.
## Doors switch a room only when its room_id is in the door's own darkness list (DOOR_LINKS).
@export var room_id := 0

const SHADER := preload("res://game/presentation/office_floor/darkness_zone.gdshader")
const DOOR_REACH := 1.5
const DOOR_PROBE := 0.9
const LIFTED_REACH := 0.35
# Float noise leaves a hero standing on a room's wall edge a hair outside the rectangle; 1 cm still counts as inside.
const EDGE_TOLERANCE := 0.01
const MAX_BLOCKERS := 8
const BLOCKER_REACH := 3.0
const DOOR_PROBE_TOLERANCE := 0.3
const ROOM_CULL := preload("res://game/presentation/office_floor/public/room_cull.gd")
const PORTALS := preload("res://game/presentation/office_floor/darkness_portals.gd")
const DOOR_LINKS := preload("res://game/presentation/office_floor/public/door_darkness_links.gd")
const FADE_SPEED := 5.0
const PORTAL_REFRESH := 0.25
const LINKS_REFRESH := 0.25

@onready var overlay: MeshInstance3D = $Overlay
var _revealed := false
var _player: Node3D
var _linked_doors: Array[Node3D] = []
var _fade := 1.0
# The fade value last applied to the overlay once it stopped moving; -1 while it moves.
var _settled := -1.0
var _portal_timer := 0.0
var _links_timer := 0.0
# Per-frame room state shared by all zones, so the room checks are one pass per frame, not one per zone.
static var _cache_frame := -1000 # msec of the last room scan
static var _room_distance: Dictionary = {}
static var _room_open: Dictionary = {}
# Glass panes stay see-through after they break, so they are remembered once found.
var _glass_portals: Dictionary = {}
var _far_glass: Dictionary = {} # Panes checked and found out of reach; the zone does not move, so they stay out of reach.
var _fog_enabled := true
# Enemies this zone hid while its cover is up: an arm leaning through a thin wall must not show in the lit room.
var _hidden_enemies: Array[Node3D] = []
var _hide_timer := 0.0
# Furniture hidden while this room sits under solid fog.
var _culled: Array[Node3D] = []
var _culled_on := false
const ENEMY_HIDE_INTERVAL := 0.2
const HERO_REVEAL_RANGE := 3.0 # an enemy this close to the hero is never hidden: it can already hit them
const REFRESH_MSEC := 80

func _ready() -> void:
	add_to_group("darkness_zone")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_revealed = false
	_rebuild()
	# Zones load together; staggered timers keep their door and portal scans from all landing on one frame.
	_portal_timer = randf() * PORTAL_REFRESH
	_links_timer = randf() * LINKS_REFRESH
	call_deferred("_find_linked_doors")

func _process(delta: float) -> void:
	if not _fog_enabled:
		return
	if room_id > 0 and not permanent:
		# Door lists can change after the zone starts (planner, layout load), so links are re-read a few times a second.
		_links_timer -= delta
		if _links_timer <= 0.0:
			_links_timer = LINKS_REFRESH
			_find_linked_doors()
		if _player == null:
			_player = get_tree().get_first_node_in_group("player") as Node3D
		var target := 0.0 if _player_inside() or _room_has_open_door() else 1.0
		_cull_room(target > 0.0 and _fade >= 1.0 and _glass_portals.is_empty() and not Engine.get_meta("planning_active", false) and int(Engine.get_meta("legacy_perf", 0)) < 3)
		_hide_timer -= delta
		# A lifting cover reveals its enemies (and their health bars) on the same frame, not on the next interval.
		if _hide_timer <= 0.0 or (target == 0.0 and not _hidden_enemies.is_empty()):
			_hide_timer = ENEMY_HIDE_INTERVAL
			_update_hidden_enemies(target > 0.0 and _fade > 0.5 and _glass_portals.is_empty())
		# A settled cover (fully up or fully lifted) needs no per-frame writes, which is most rooms most of the time.
		# A covered room still re-reads its portals now and then, since doors and glass can appear after it loads.
		if _fade == target and _settled == target:
			if target > 0.0:
				_portal_timer -= delta
				if _portal_timer <= 0.0:
					_portal_timer = PORTAL_REFRESH * 4.0
					_push_portals()
			return
		# Lifting is instant (an open door or entry shows the room at once); only covering fades in.
		_fade = 0.0 if target == 0.0 else move_toward(_fade, target, FADE_SPEED * delta)
		_settled = target if _fade == target else -1.0
		overlay.visible = _fade > 0.01
		set_meta("explored", not overlay.visible)
		_portal_timer -= delta
		if overlay.visible and _portal_timer <= 0.0:
			_portal_timer = PORTAL_REFRESH
			_push_portals()
		var material := overlay.mesh.material as ShaderMaterial if overlay.mesh != null else null
		if material != null:
			material.set_shader_parameter("darkness", _fade)
		return
	if permanent or _revealed or _player == null:
		return
	var delta_pos := _player.global_position - global_position
	delta_pos.y = 0.0
	if delta_pos.length() <= reveal_distance:
		reveal()
		return
	if require_door_open and _has_open_door():
		reveal()
		return

## While the cover is up, enemies standing inside the room are hidden whole, so no limb shows past the wall.
func _update_hidden_enemies(covered: bool) -> void:
	var keep: Array[Node3D] = []
	if covered:
		for enemy: Node in get_tree().get_nodes_in_group("infected_alive"):
			var body := enemy as Node3D
			if body != null and body.visible and _may_contain(body.global_position) and _edge_distance(body.global_position) <= 0.0 and not _near_hero(body):
				body.visible = false
				body.set_meta(&"zone_hidden", true)
				keep.append(body)
		for body in _hidden_enemies:
			if is_instance_valid(body) and not body.visible and _edge_distance(body.global_position) <= 0.0 and not _near_hero(body):
				keep.append(body)
	for body in _hidden_enemies:
		if is_instance_valid(body) and not keep.has(body):
			body.visible = true
			body.remove_meta(&"zone_hidden")
	_hidden_enemies = keep


func _near_hero(body: Node3D) -> bool:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	return _player != null and Vector2(body.global_position.x - _player.global_position.x, body.global_position.z - _player.global_position.z).length() <= HERO_REVEAL_RANGE


## Hides the furniture of a room that is fully fogged, shows it again as soon as the fog lifts.
func _cull_room(hidden: bool) -> void:
	if hidden == _culled_on:
		return
	_culled_on = hidden
	if hidden:
		_culled = ROOM_CULL.props_in(self, size, get_tree())
		ROOM_CULL.set_shown(_culled, false)
	else:
		ROOM_CULL.set_shown(_culled, true)
		_culled = []


func uncull_room() -> void: _cull_room(false)


# Cheap circle test that skips the exact rectangle distance for enemies far from this zone.
func _may_contain(point: Vector3) -> bool:
	var reach := size.length() * 0.5
	return Vector2(point.x - global_position.x, point.z - global_position.z).length_squared() <= reach * reach

## Rendering permission from bootstrap; authored zones and exploration stay intact.
func set_fog_of_war_enabled(enabled: bool) -> void:
	_fog_enabled = enabled
	if not enabled:
		_cull_room(false)
	set_meta("planning_pick_disabled", not enabled)
	set_process(enabled)
	if overlay != null:
		overlay.visible = enabled and not _revealed and (permanent or room_id <= 0 or _fade > 0.01)


func reveal() -> void:
	if permanent or _revealed:
		return
	_revealed = true
	overlay.visible = false
	set_meta("explored", true)


func _find_linked_doors() -> void:
	_linked_doors.clear()
	if permanent:
		return
	for door in _all_doors():
		if door is Node3D:
			var door_node := door as Node3D
			if room_id > 0:
				if DOOR_LINKS.rooms(door_node).has(room_id):
					_linked_doors.append(door_node)
			elif global_position.distance_to(door_node.global_position) <= door_link_radius:
				_linked_doors.append(door_node)


## Doors and glass panes are the same for every zone, so one frame's (or second's) scan is shared by all of them.
static var _doors_frame := -1
static var _doors: Array = []
static var _glass_time := -1000000
static var _glass_shapes: Array = []
static var _opening_shapes: Array = [] # shapes of breakable wood partitions (group darkness_opening)
const GLASS_SCAN_MSEC := 1000


## Zones that fade (not permanent), re-read from the group once a second or when the group changes size.
static var _room_zone_list: Array = []
static var _room_zone_count := -1
static var _room_zone_time := -1000000


func _room_zones() -> Array:
	var all := get_tree().get_nodes_in_group("darkness_zone")
	var now := Time.get_ticks_msec()
	if all.size() != _room_zone_count or now - _room_zone_time >= GLASS_SCAN_MSEC:
		_room_zone_count = all.size()
		_room_zone_time = now
		_room_zone_list = all.filter(func(zone): return not zone.permanent)
	return _room_zone_list


func _all_doors() -> Array:
	var frame := Engine.get_process_frames()
	if frame != _doors_frame:
		_doors_frame = frame
		_doors = get_tree().get_nodes_in_group("interactive_doors")
	return _doors


func _glass_panes() -> Array:
	var now := Time.get_ticks_msec()
	if now - _glass_time >= GLASS_SCAN_MSEC:
		_glass_time = now
		_glass_shapes = []
		for body in get_tree().get_nodes_in_group("infected_breakable_glass"):
			for shape in body.find_children("*", "CollisionShape3D", true, false):
				_glass_shapes.append(shape)
		_opening_shapes = []
		for body in get_tree().get_nodes_in_group("darkness_opening"):
			for shape in body.find_children("*", "CollisionShape3D", true, false):
				_opening_shapes.append(shape)
	return _glass_shapes


## A door leads into this zone when the point just in front of it or just behind it, along the door's
## own normal, lies in the zone. Used by the planner's auto setting; the game itself follows the door's list.
func door_leads_here(door_node: Node3D) -> bool:
	var wall := (door_node.get_parent() as Node3D) if door_node.name == &"DoorController" else door_node
	var normal := wall.global_basis.orthonormalized().z
	normal.y = 0.0
	if normal.length() < 0.5:
		return _edge_distance(door_node.global_position) <= DOOR_REACH
	normal = normal.normalized()
	for side in [-1.0, 1.0]:
		if _edge_distance(wall.global_position + normal * DOOR_PROBE * side) <= DOOR_PROBE_TOLERANCE:
			return true
	return false


## Horizontal distance from a world point to this zone's rectangle (0 inside).
func _edge_distance(point: Vector3) -> float:
	var local := global_transform.affine_inverse() * point
	var half := size * 0.5
	var edge := Vector3(clampf(local.x, -half.x, half.x), 0.0, clampf(local.z, -half.y, half.y))
	var nearest := global_transform * edge
	return Vector2(nearest.x - point.x, nearest.z - point.z).length()


## An open door into any part of the room shows the whole room, as entering it does.
func _room_has_open_door() -> bool:
	_refresh_rooms()
	return _room_open.has(room_id)


func _refresh_rooms() -> void:
	# One room scan serves every zone for REFRESH_MSEC: 180 zones re-scanning every frame cost ~1 ms.
	var now := Time.get_ticks_msec()
	if now - _cache_frame < REFRESH_MSEC:
		return
	_cache_frame = now
	_room_distance.clear()
	_room_open.clear()
	var player_position := _player.global_position if _player != null else Vector3.ZERO
	for zone in _room_zones():
		if not is_instance_valid(zone):
			_room_zone_count = -1
			continue
		var id: Variant = zone.room_id
		if _player != null:
			_room_distance[id] = minf(_room_distance.get(id, INF), zone._edge_distance(player_position))
		if zone._has_open_door():
			_room_open[id] = true


## An open door, or a broken glass pane or partition near this zone, is a way in. A broken piece's collision is disabled.
func _has_open_door() -> bool:
	for door in _linked_doors:
		if is_instance_valid(door) and door.has_method("is_open_for_exploration") and bool(door.call("is_open_for_exploration")):
			return true
	_glass_panes()
	return _broken_opening(_glass_shapes) or _broken_opening(_opening_shapes)


## shortcut: a partition counts by its shape centres, so a long one is measured from its nearest shape only; upgrade if a far part of a broken partition should open the room.
func _broken_opening(shapes: Array) -> bool:
	for shape in shapes:
		if is_instance_valid(shape) and shape.disabled and _edge_distance(shape.global_position) <= PORTALS.GLASS_REACH:
			return true
	return false


## The cover lifts while the player stands in any part of the room. Entering takes standing inside a
## zone rectangle (hugging the far side of a wall does not count); once lifted it stays lifted a little
## beyond the rectangles, because the floor along an inner wall can lie just outside them.
func _player_inside() -> bool:
	if _player == null:
		return false
	_refresh_rooms()
	return _room_distance.get(room_id, INF) <= (LIFTED_REACH if _fade < 0.5 else EDGE_TOLERANCE)


## Fog is solid; the camera still sees in through open doors and glass, wherever they meet this room.
func _push_portals() -> void:
	var material := overlay.mesh.material as ShaderMaterial if overlay.mesh != null else null
	if material == null:
		return
	for shape in _glass_panes():
		if not is_instance_valid(shape) or _glass_portals.has(shape.get_instance_id()) or _far_glass.has(shape.get_instance_id()):
			continue
		if _edge_distance(shape.global_position) > PORTALS.GLASS_REACH:
			_far_glass[shape.get_instance_id()] = true # shortcut: a far pane is not re-measured, so a zone must not move; upgrade if zones can move
			continue
		var pane: Dictionary = PORTALS.pane(shape, global_position)
		if not pane.is_empty():
			_glass_portals[shape.get_instance_id()] = pane
	var portals: Array = _glass_portals.values()
	for door in _linked_doors:
		if is_instance_valid(door) and door.has_method("is_open_for_exploration") and bool(door.call("is_open_for_exploration")):
			portals.append(PORTALS.door(door, global_position))
	portals = portals.slice(0, PORTALS.MAX_PORTALS)
	var centres := PackedVector3Array()
	var normals := PackedVector3Array()
	var us := PackedVector3Array()
	var vs := PackedVector3Array()
	for portal: Dictionary in portals:
		centres.append(portal.centre)
		normals.append(portal.normal)
		us.append(portal.u)
		vs.append(portal.v)
	for _i in range(portals.size(), PORTALS.MAX_PORTALS):
		centres.append(Vector3.ZERO)
		normals.append(Vector3.ZERO)
		us.append(Vector3.ZERO)
		vs.append(Vector3.ZERO)
	material.set_shader_parameter("portal_count", portals.size())
	material.set_shader_parameter("portal_centre", centres)
	material.set_shader_parameter("portal_normal", normals)
	material.set_shader_parameter("portal_u", us)
	material.set_shader_parameter("portal_v", vs)


## True when the cover is up and the segment from `from` to `to` passes through it.
func blocks_view(from: Vector3, to: Vector3) -> bool:
	if not overlay.visible or not is_visible_in_tree():
		return false
	var top := global_position.y
	if (from.y - top) * (to.y - top) >= 0.0:
		return false
	var hit := from.lerp(to, (top - from.y) / (to.y - from.y))
	return _edge_distance(Vector3(hit.x, top, hit.z)) <= 0.0


func set_view_hole(center: Vector2, viewport: Vector2, radius: float, depth: float) -> void:
	var material := overlay.mesh.material as ShaderMaterial if overlay.mesh != null else null
	if material == null:
		return
	material.set_shader_parameter("hole_center", center)
	material.set_shader_parameter("viewport_size", viewport)
	material.set_shader_parameter("hole_radius", radius)
	material.set_shader_parameter("player_depth", depth)
	material.set_shader_parameter("lens_zone", _hero_in_room())
	material.set_shader_parameter("zone_inverse", global_transform.affine_inverse())
	material.set_shader_parameter("zone_half", size * 0.5)
	if _player != null:
		material.set_shader_parameter("hero_pos", _player.global_position)
		var blockers := _closed_rects_near(_player.global_position)
		material.set_shader_parameter("blocker_count", blockers.size())
		while blockers.size() < MAX_BLOCKERS:
			blockers.append(Vector4.ZERO)
		material.set_shader_parameter("blockers", blockers)


## Footprints (centre x, centre z, half x, half z) of the covers still up near the hero, once per frame.
## The lens never opens a surface inside one: that floor belongs to a closed room, not to the hero's side.
## shortcut: zones are treated as axis-aligned, which every authored zone is; handle rotation if one is not.
static var _rects_frame := -1
static var _rects: PackedVector4Array = PackedVector4Array()


func _closed_rects_near(point: Vector3) -> PackedVector4Array:
	var frame := Engine.get_process_frames()
	if frame != _rects_frame:
		_rects_frame = frame
		_rects = PackedVector4Array()
		var near: Array[Node3D] = []
		for zone: Node3D in get_tree().get_nodes_in_group("darkness_zone"):
			if zone.get("permanent") or not zone.overlay.visible:
				continue
			var half: Vector2 = zone.get("size") * 0.5
			if absf(zone.global_position.x - point.x) <= half.x + BLOCKER_REACH and absf(zone.global_position.z - point.z) <= half.y + BLOCKER_REACH:
				near.append(zone)
		near.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_squared_to(point) < b.global_position.distance_squared_to(point))
		for zone in near.slice(0, MAX_BLOCKERS):
			var half: Vector2 = zone.get("size") * 0.5
			_rects.append(Vector4(zone.global_position.x, zone.global_position.z, half.x, half.y))
	return _rects.duplicate()


## The lens opens this cover only when the hero stands in this zone, or in another part of its room.
func _hero_in_room() -> bool:
	if _player == null:
		return false
	if room_id <= 0:
		return _edge_distance(_player.global_position) <= EDGE_TOLERANCE
	for zone in get_tree().get_nodes_in_group("darkness_zone"):
		if zone.get("room_id") == room_id and zone.call("_edge_distance", _player.global_position) <= EDGE_TOLERANCE:
			return true
	return false


func configure_zone(new_size: Vector2, new_darkness: float, is_permanent: bool) -> void:
	size = new_size
	darkness = new_darkness
	permanent = is_permanent
	_rebuild()

func _rebuild() -> void:
	if overlay == null:
		return
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.orientation = PlaneMesh.FACE_Y
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 10
	material.set_shader_parameter("darkness", darkness)
	mesh.material = material
	overlay.mesh = mesh
	overlay.position = Vector3.ZERO
	overlay.rotation_degrees = Vector3.ZERO
	set_fog_of_war_enabled(_fog_enabled)
