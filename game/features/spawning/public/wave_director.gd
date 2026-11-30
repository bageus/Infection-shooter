extends Node
## Runs the mission's spawn waves. A spawn point has one or more queues; each queue
## fires once, either when the infected linked to it die (spawn_config trigger rule)
## or a set time after the previous queue started. Fired queues share one wave queue
## and never push the living infected past MAX_ALIVE. Spawned infected hunt the player.

const SPAWN_CONFIG := preload("res://game/features/spawning/public/spawn_config.gd")
const WAVE_QUEUE := preload("res://game/features/spawning/domain/wave_queue.gd")
const ENDLESS := preload("res://game/features/spawning/domain/endless_waves.gd")
const WEB := preload("res://game/features/spawning/domain/web_waves.gd")
const BODY_WARMUP := preload("res://game/features/infected/public/body_mesh_warmup.gd")
## Meta on a placed infected: Array of link keys (spawn_config.link_key) whose queue its death can start.
const TRIGGER_META := &"spawn_triggers"
const POINT_GROUP := &"enemy_spawn_points"
## Meta on a spawn point once its waves are over and every infected they spawned is dead (a quest target is then done).
const SPENT_META := &"spawn_spent"
## Group of living infected, owned by features.infected.
const ALIVE_GROUP := &"infected_alive"
const WAVE_STEP := 0.1
const TRIGGER_POLL := 0.25
## Infected instantiated per physics frame; a big batch is spread over several frames.
const SPAWNS_PER_FRAME := 3
## Seconds between a cleared wave and the next one (the "Wave N" caption shows meanwhile).
const WAVE_PAUSE := 3.0

signal round_started(round_number: int)
## Web arena: a wave is about to start (after WAVE_PAUSE), and the Horde wave was cleared.
signal wave_announced(wave: int, is_boss: bool)
signal arena_cleared

var max_alive := WAVE_QUEUE.MAX_ALIVE
## Endless mode: authored triggers are ignored and all queues replay, harder each round.
var endless := false
var round_number := 0
## Web arena (coins, endless waves, Horde boss): wave 0 is the placed infected, then holes play wave after wave.
## `web_source` is asked on arm() whether the loaded map is a web map.
var web := false
var web_source := Callable()
var web_wave := -1
var wave_pause := WAVE_PAUSE
## Builds each enemy kind's body geometry (one kind per frame) when the director arms, and holds the waves until
## that is done, so the first enemy of a kind does not freeze a fight for about 0.8 s. The mission turns it on.
var warm_enemy_meshes := false

var _warm_paths: Array[String] = []
var _warmed := {}
var _enemies_root: Node3D
var _player: Node3D
var _queue := WAVE_QUEUE.new()
var _armed := false
var _points := {}
var _loot := {}
var _linked := {}
var _spawned := {}
var _queues := {}
var _fired_at := {}
var _scenes := {}
var _spawn_index := {}
var _elapsed := 0.0
var _backlog: Array[Dictionary] = []
var _wave_clock := 0.0
var _poll_clock := 0.0
var _holes := {}
var _web_timer := -1.0
var _web_boss_wave := 0
## Web arena: most living infected at once (the largest "alive" of the wave holes); the rest wait in the queue.
var _web_alive_cap := 0
var _web_done := false


func configure(enemies_root: Node3D, player: Node3D) -> void:
	_enemies_root = enemies_root
	_player = player


## Reads the authored map: spawn points, their queues and the infected linked to them.
func arm() -> void:
	disarm()
	_armed = true
	if web_source.is_valid():
		web = bool(web_source.call())
	for node in get_tree().get_nodes_in_group(POINT_GROUP):
		if not node is Node3D or node.is_queued_for_deletion() or node.has_meta(&"planning_preview"):
			continue
		var id := str(node.get_meta(&"planning_object_id", ""))
		if id.is_empty():
			continue
		_points[id] = node
		node.remove_meta(SPENT_META)
		var config: Dictionary = node.call("get_spawn_config")
		_loot[id] = config["loot"]
		_holes[id] = config
		if WEB.is_boss(config) and (_web_boss_wave == 0 or int(config["web"]["boss_wave"]) < _web_boss_wave):
			_web_boss_wave = int(config["web"]["boss_wave"])
		var queues: Array = config["queues"]
		for index in queues.size():
			var key := SPAWN_CONFIG.link_key(id, index)
			_queues[key] = {"point": id, "index": index, "config": queues[index]}
			_linked[key] = []
			_spawned[key] = []
	for enemy in _enemies_root.get_children():
		var ids: Variant = enemy.get_meta(TRIGGER_META, [])
		if not ids is Array:
			continue
		for id in ids:
			if _linked.has(str(id)):
				_linked[str(id)].append(enemy)
	if warm_enemy_meshes:
		_queue_warmup()


## Every enemy kind this level can show: the kinds in the spawn queues and the placed ones.
func _queue_warmup() -> void:
	var paths := {}
	for key: String in _queues:
		for entry: Dictionary in _queues[key]["config"]["enemies"]:
			paths[SPAWN_CONFIG.scene_path(str(entry["enemy"]))] = true
	for id: String in _holes:
		var web_config: Dictionary = _holes[id].get("web", {})
		if web:
			paths[SPAWN_CONFIG.scene_path("horde" if WEB.is_boss(_holes[id]) else "hunger")] = true
		for unlock: Dictionary in web_config.get("unlocks", []):
			paths[SPAWN_CONFIG.scene_path(str(unlock["enemy"]))] = true
	for enemy in _enemies_root.get_children():
		if enemy.has_method("watch_target") and not enemy.scene_file_path.is_empty():
			paths[enemy.scene_file_path] = true
			# A horde summons three more kinds; the first of each would otherwise build its body mid-fight.
			for property in [&"summon_scene", &"summon_revenant_scene", &"summon_brute_scene"]:
				var summoned := enemy.get(property) as PackedScene
				if summoned != null and not summoned.resource_path.is_empty():
					paths[summoned.resource_path] = true
	for path: String in paths:
		if not _warmed.has(path) and not _warm_paths.has(path):
			_warm_paths.append(path)


func _process(_delta: float) -> void:
	if _warm_paths.is_empty():
		return
	var path: String = _warm_paths.pop_front()
	BODY_WARMUP.warm(self, path)
	_warmed[path] = true


## Drops pending waves and removes what they spawned (planner entered or mission restarted).
func disarm() -> void:
	for id in _spawned:
		for enemy in _spawned[id]:
			if is_instance_valid(enemy):
				enemy.queue_free()
	_points.clear()
	_holes.clear()
	_loot.clear()
	_linked.clear()
	_spawned.clear()
	_queues.clear()
	_fired_at.clear()
	_scenes.clear()
	_spawn_index.clear()
	_warm_paths.clear()
	_queue.clear()
	_backlog.clear()
	_armed = false
	round_number = 0
	web_wave = -1
	_web_timer = -1.0
	_web_boss_wave = 0
	_web_alive_cap = 0
	_web_done = false
	_wave_clock = 0.0
	_poll_clock = 0.0
	_elapsed = 0.0


func is_armed() -> bool:
	return _armed


func pending_total() -> int:
	return _queue.total_pending() + _backlog.size()


func has_fired(point_id: String) -> bool:
	return _queue.has_fired(point_id)


func alive_count() -> int:
	return get_tree().get_nodes_in_group(ALIVE_GROUP).size()


func _physics_process(delta: float) -> void:
	if not _armed:
		arm()
	if endless:
		_advance_rounds()
	elif web:
		_advance_web(delta)
	_poll_clock += delta
	if _poll_clock >= TRIGGER_POLL:
		_poll_clock = 0.0
		check_triggers()
		_mark_spent()
	_wave_clock += delta
	if _wave_clock >= WAVE_STEP:
		advance(_wave_clock)
		_wave_clock = 0.0
	_drain_backlog()


## Starts every queue whose linked infected have died.
func check_triggers() -> void:
	if endless or web:
		return
	for key: String in _queues:
		var queue: Dictionary = _queues[key]
		var config: Dictionary = queue["config"]
		if _queue.has_fired(key) or not is_instance_valid(_points[queue["point"]]):
			continue
		if int(queue["index"]) > 0 and str(config["start"]) == "time":
			continue
		var dead: Array = []
		for enemy in _linked[key]:
			dead.append(not is_instance_valid(enemy) or bool(enemy.call("is_dead")))
		if WAVE_QUEUE.trigger_met(str(config["trigger"]), dead):
			_fire(key)


## Marks each spawn point whose queues have all fired, with no wave still pending for it and no living infected of its own.
func _mark_spent() -> void:
	if endless or web:
		return
	for id: String in _points:
		var point: Node3D = _points[id]
		if not is_instance_valid(point) or point.has_meta(SPENT_META):
			continue
		var done := true
		for key: String in _queues:
			if str(_queues[key]["point"]) != id:
				continue
			if not _queue.has_fired(key) or _queue.pending(key) > 0 or _backlog.any(func(order: Dictionary) -> bool: return order["key"] == key):
				done = false
				break
			for enemy in _spawned[key]:
				if is_instance_valid(enemy) and not bool(enemy.call("is_dead")):
					done = false
					break
		if done:
			point.set_meta(SPENT_META, true)


## Starts every timed queue whose predecessor started long enough ago.
func _check_delays() -> void:
	if endless or web:
		return
	for key: String in _queues:
		var queue: Dictionary = _queues[key]
		var config: Dictionary = queue["config"]
		var index := int(queue["index"])
		if index == 0 or str(config["start"]) != "time" or _queue.has_fired(key) or not is_instance_valid(_points[queue["point"]]):
			continue
		var previous := SPAWN_CONFIG.link_key(str(queue["point"]), index - 1)
		if _fired_at.has(previous) and _elapsed >= float(_fired_at[previous]) + float(config["delay"]):
			_fire(key)


## Endless: once the last round is spawned and dead, every queue starts again one step harder.
func _advance_rounds() -> void:
	if _queues.is_empty() or pending_total() > 0:
		return
	for key: String in _spawned:
		for enemy in _spawned[key]:
			if is_instance_valid(enemy) and not bool(enemy.call("is_dead")):
				return
	_queue.clear()
	round_number += 1
	for key: String in _queues:
		var queue: Dictionary = _queues[key]
		var config: Dictionary = queue["config"]
		var scaled: Dictionary = ENDLESS.first_queue_for_round(config, round_number) if int(queue["index"]) == 0 else ENDLESS.queue_for_round(config, round_number)
		_queue.activate(key, scaled)
		_fired_at[key] = _elapsed
	round_started.emit(round_number)


## Web arena: wave 0 is every placed infected dead; each later wave starts WAVE_PAUSE after the last
## one is cleared. Clearing the Horde wave ends the arena.
func _advance_web(delta: float) -> void:
	if _web_done or _queues.is_empty() or not _warm_paths.is_empty():
		return
	if _web_timer >= 0.0:
		_web_timer -= delta
		if _web_timer < 0.0:
			_start_wave(web_wave + 1)
		return
	web_wave = maxi(web_wave, 0)
	if pending_total() > 0 or alive_count() > 0:
		return
	if _web_boss_wave > 0 and web_wave >= _web_boss_wave:
		_web_done = true
		arena_cleared.emit()
		return
	_web_timer = wave_pause
	wave_announced.emit(web_wave + 1, web_wave + 1 == _web_boss_wave)


func _start_wave(wave: int) -> void:
	web_wave = wave
	round_number = wave
	_web_timer = -1.0
	_queue.clear()
	for key: String in _queues:
		var queue: Dictionary = _queues[key]
		var hole: Dictionary = _holes[queue["point"]]
		if int(queue["index"]) != 0 or not WEB.spawns_in_wave(hole, wave):
			continue
		var scaled := WEB.queue_for_wave(hole, wave)
		queue["config"] = scaled # _spawn reads the wave's health and damage from here
		if _queue.activate(key, scaled):
			_fired_at[key] = _elapsed
	round_started.emit(wave)


func _fire(key: String) -> void:
	if _queue.activate(key, _queues[key]["config"]):
		_fired_at[key] = _elapsed


func advance(delta: float) -> void:
	_elapsed += delta
	_check_delays()
	if _queue.total_pending() == 0:
		return
	var own := {}
	for key: String in _spawned:
		_spawned[key] = _spawned[key].filter(func(enemy: Variant) -> bool: return is_instance_valid(enemy) and not bool(enemy.call("is_dead")))
		own[key] = _spawned[key].size() + _backlog.filter(func(order: Dictionary) -> bool: return order["key"] == key).size()
	# Infected still waiting in the backlog already hold their slots under the cap.
	for order in _queue.step(delta, alive_count() + _backlog.size(), _web_alive_cap if web and _web_alive_cap > 0 else max_alive, own):
		for index in order["enemies"].size():
			_backlog.append({"key": str(order["id"]), "enemy": order["enemies"][index], "skin": order["skins"][index]})


func _drain_backlog() -> void:
	if not _warm_paths.is_empty():
		return
	var budget := mini(SPAWNS_PER_FRAME, _backlog.size())
	for step in budget:
		var order: Dictionary = _backlog.pop_front()
		_spawn(str(order["key"]), str(order["enemy"]), str(order["skin"]))


func _spawn(key: String, enemy_id: String, skin_id: String) -> void:
	var queue: Dictionary = _queues.get(key, {})
	var point: Node3D = _points.get(queue.get("point", ""))
	if queue.is_empty() or not is_instance_valid(point):
		return
	if not _scenes.has(enemy_id):
		_scenes[enemy_id] = load(SPAWN_CONFIG.scene_path(enemy_id)) as PackedScene
	var packed: PackedScene = _scenes[enemy_id]
	if packed == null:
		return
	var point_id: String = queue["point"]
	var config: Dictionary = queue["config"]
	var index: int = _spawn_index.get(point_id, 0)
	_spawn_index[point_id] = index + 1
	var enemy := packed.instantiate() as Node3D
	if enemy.has_method("configure_stats"):
		enemy.call("configure_stats", {"health": config["health"], "damage": config["damage"]})
	enemy.set_meta(&"skin", skin_id)
	_apply_loot(enemy, _loot.get(point_id, {}))
	var ground: Vector3 = point.call("spawn_position", index)
	# Out of the hole: each one faces away from its centre, so a wave climbs out in different directions.
	var outward := ground - point.global_position
	var yaw := atan2(-outward.x, -outward.z) if outward.length_squared() > 0.01 else 0.0
	# Placed before it enters the tree so its blood trail starts at the hole.
	enemy.transform = Transform3D(Basis(Vector3.UP, yaw), _enemies_root.to_local(ground))
	enemy.set_meta(&"spawned_by", point_id)
	enemy.set_meta(&"spawned_queue", int(queue["index"]))
	enemy.set_meta(&"spawn_origin", ground)
	_enemies_root.add_child(enemy)
	if enemy.has_method("set_target"):
		enemy.call("set_target", _player)
	_spawned[key].append(enemy)


## The point's loot setting becomes the infected's own loot config; auto keeps the usual drops.
func _apply_loot(enemy: Node, loot: Dictionary) -> void:
	if not enemy.has_method("configure_loot"):
		return
	match str(loot.get("mode", "auto")):
		"none":
			enemy.call("configure_loot", {"mode": "empty"})
		"manual":
			enemy.call("configure_loot", {"mode": "auto", "chance": float(loot.get("chance", 0.0))})

