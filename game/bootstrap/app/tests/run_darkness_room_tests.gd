extends SceneTree
## Exploration darkness rooms: shared door and presence, re-darkening, hero view and validator.
const ZONE := preload("res://game/presentation/office_floor/public/props/darkness_zone.tscn")
const LAYOUT_VALIDATOR := preload("res://game/bootstrap/app/planning_layout_validator.gd")
const DOOR_LINKS := preload("res://game/presentation/office_floor/public/door_darkness_links.gd")
var failures := 0


class FakeDoor extends Node3D:
	var open := false
	func is_open_for_exploration() -> bool:
		return open


func _init() -> void:
	call_deferred("_run")


func _portals(zone: Node3D) -> int:
	return int((zone.overlay.mesh.material as ShaderMaterial).get_shader_parameter("portal_count"))


func _zone(x: float, room: int) -> Node3D:
	var zone := ZONE.instantiate() as Node3D
	zone.set("permanent", false)
	zone.set("room_id", room)
	zone.position = Vector3(x, 2.75, 0.0)
	root.add_child(zone)
	return zone


func _run() -> void:
	var player := Node3D.new()
	player.add_to_group("player")
	player.position = Vector3(50.0, 0.0, 50.0)
	root.add_child(player)
	var door := FakeDoor.new()
	door.add_to_group("interactive_doors")
	DOOR_LINKS.set_rooms(door, [3])
	door.position = Vector3(-2.0, 0.0, 0.0)
	door.rotation.y = PI * 0.5
	root.add_child(door)
	# A door beside the room, not opening onto it, must not open it.
	var side_door := FakeDoor.new()
	side_door.add_to_group("interactive_doors")
	side_door.position = Vector3(0.0, 0.0, 3.0)
	side_door.rotation.y = PI * 0.5
	root.add_child(side_door)
	var first := _zone(0.0, 3)
	var second := _zone(4.0, 3)
	var other := _zone(20.0, 4)
	await create_timer(0.6).timeout
	_expect(first.overlay.visible and second.overlay.visible and other.overlay.visible, "Closed rooms are dark")
	_expect(_portals(first) == 0, "A closed door gives no view")
	door.open = true
	await create_timer(0.6).timeout
	_expect(not first.overlay.visible and not second.overlay.visible, "An open door shows the whole room at once")
	_expect(other.overlay.visible, "An open door does not reveal another room")
	door.open = false
	side_door.open = true
	await create_timer(0.6).timeout
	_expect(first.overlay.visible and second.overlay.visible, "A door beside the room does not open it")
	side_door.open = false
	await create_timer(0.6).timeout
	_expect(first.overlay.visible and second.overlay.visible, "Closing the door darkens the room again")
	player.position = Vector3(4.5, 0.0, 0.5)
	await create_timer(0.6).timeout
	_expect(not first.overlay.visible and not second.overlay.visible, "Standing in one part lifts the fog of the whole room")
	_expect(other.overlay.visible, "Another room stays dark")
	# Covered again, then the hero stands on the room's wall edge: float noise must not keep the room dark.
	player.position = Vector3(-30.0, 0.0, -30.0)
	await create_timer(0.6).timeout
	_expect(second.overlay.visible, "Leaving the room darkens it again")
	player.position = Vector3(6.00001, 0.0, 0.5)
	await create_timer(0.6).timeout
	_expect(not second.overlay.visible, "A hero on the room's wall edge lifts the fog")
	player.position = Vector3(6.3, 0.0, 0.5)
	await create_timer(0.6).timeout
	_expect(not first.overlay.visible and not second.overlay.visible, "A lifted room stays lifted along its inner wall, just outside the rectangles")
	player.position = Vector3(50.0, 0.0, 50.0)
	await create_timer(0.6).timeout
	player.position = Vector3(-2.2, 0.0, 0.5)
	await create_timer(0.6).timeout
	_expect(first.overlay.visible, "Hugging the outside of a wall keeps the neighbouring room dark")
	player.position = Vector3(-3.0, 0.0, 0.5)
	await create_timer(0.6).timeout
	_expect(first.overlay.visible, "Leaving the room brings the fog back")
	player.position = Vector3(50.0, 0.0, 50.0)
	await create_timer(0.6).timeout
	_expect(first.blocks_view(Vector3(0.0, 8.0, 6.0), Vector3(0.0, 0.5, 0.0)), "Dark cover blocks the camera ray to the hero")
	_expect(not first.blocks_view(Vector3(0.0, 8.0, 6.0), Vector3(30.0, 0.5, 0.0)), "A ray outside the cover is not blocked")
	var bad := {"objects": [{"scene": "res://x.tscn", "room_id": "a"}]}
	_expect(LAYOUT_VALIDATOR.error(bad) != "", "Validator rejects a non-numeric room_id")
	# Door darkness lists: a door switches only the rooms it lists; auto finds the zones it leads into.
	_expect(DOOR_LINKS.detect(door, root) == [3], "Auto finds the room the door opens onto")
	_expect(DOOR_LINKS.detect(side_door, root).is_empty(), "Auto skips a room the door does not open onto")
	DOOR_LINKS.set_rooms(side_door, [3, 3, 0, -1])
	_expect(DOOR_LINKS.rooms(side_door) == [3], "A saved list keeps only unique positive room ids")
	DOOR_LINKS.set_rooms(side_door, [])
	_expect(DOOR_LINKS.to_record(side_door).is_empty(), "A door with no list saves nothing")
	DOOR_LINKS.set_rooms(side_door, [3], true)
	var record := DOOR_LINKS.to_record(side_door)
	_expect(DOOR_LINKS.is_valid_record(record) and record["auto"] == true, "An auto record round-trips as valid")
	_expect(not DOOR_LINKS.is_valid_record({"rooms": [0], "auto": false}), "Validator rejects a non-positive room id")
	_expect(not DOOR_LINKS.is_valid_record({"rooms": [3], "auto": "yes"}), "Validator rejects a non-bool auto flag")
	# An enemy inside a covered room is hidden whole, and shown again when it leaves or the cover lifts.
	var enemy := Node3D.new()
	enemy.add_to_group("infected_alive")
	enemy.position = Vector3(0.0, 0.0, 0.0)
	root.add_child(enemy)
	first._update_hidden_enemies(true)
	_expect(not enemy.visible, "An enemy inside a covered room is hidden")
	enemy.position = Vector3(30.0, 0.0, 30.0)
	first._update_hidden_enemies(true)
	_expect(enemy.visible, "An enemy that left the covered room is shown")
	enemy.position = Vector3.ZERO
	first._update_hidden_enemies(true)
	first._update_hidden_enemies(false)
	_expect(enemy.visible, "A lifted cover shows its enemies again")
	# An enemy close enough to hit the hero stays visible, even inside a covered room.
	_near_hero_check(first, player, enemy)
	# Unexplored (permanent) darkness must be at least as dark as a covered exploration room, which is fully black.
	var unexplored := ZONE.instantiate() as Node3D
	root.add_child(unexplored)
	_expect(is_equal_approx(unexplored.get("darkness"), 1.0), "A new permanent darkness zone is fully black by default")
	print("Darkness room tests: %d failure(s)." % failures)
	quit(failures)


func _near_hero_check(zone: Node3D, player: Node3D, enemy: Node3D) -> void:
	player.position = Vector3(1.5, 0.0, 0.0)
	zone._update_hidden_enemies(true)
	_expect(enemy.visible, "An enemy next to the hero is never hidden")
	player.position = Vector3(50.0, 0.0, 50.0)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
