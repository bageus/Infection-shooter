extends RefCounted
## Watches frame times while the F3 overlay is open and writes every long frame to user://frame_spikes.log
## with what changed around it (loaded resources, node count, memory, draw calls, player position), so a
## stutter can be traced to loading, spawning or rendering instead of guessed.
const PATH := "user://frame_spikes.log"
const SPIKE_MSEC := 40.0
const WINDOW_SEC := 5.0
const AVG_SEC := 1.0 # every frame, not only slow ones, goes into this one-line average
const WAKE_JUMP := 300 # awake bodies gained in one frame that is logged even when the frame itself was short
const LOAD_JUMP := 20 # resources created in one frame that get an explicit "loads" marker
const SPAWN_JUMP := 50 # nodes created in one frame that get an explicit "spawns" marker
# Code that knows about a stall-prone event (a load, a spawn, a shader) calls note(); the next frame carries it.
static var pending: Array[String] = []
var spikes := 0
var _scene_id := 0
var probe_mode := 0 # F5 enemy render probe step, logged so a log can be split by mode.
var worst_msec := 0.0
var _window_worst := 0.0
var _window_age := 0.0
var _resources := 0
var _census_at := 0
var _nodes := 0
var _path := PATH
var _rigid_bodies: Array = []
var _rigid_at := 0
var _particles_at := -1000000
var _particles_text := "-"
var _session_marked := false
var _last_render := ""
var _awake_last := 0
var _script_last := 0
var _script_seen := {}
var _measuring := false
var _last_usec := 0 # wall clock of the previous tick: the engine caps delta, so a real stall only shows here
var _avg_age := 0.0
var _avg_frames := 0
var _avg_msec := 0.0
var _avg_process := 0.0
var _avg_physics := 0.0
var _avg_steps_at := -1 # physics frame counter at the start of the average window
var _self_usec := 0 # what this logger itself cost last frame, so the overlay is not blamed on the game


## Adds a marker to the frame log; a frame that is logged carries the markers noted since the previous frame.
static func note(text: String) -> void:
	if pending.size() < 20:
		pending.append(text)


## Call once per frame with the frame time in seconds; returns true when this frame was logged.
func tick(delta: float, tree: SceneTree) -> bool:
	var started := Time.get_ticks_usec()
	if not _measuring and tree != null:
		_measuring = true
		RenderingServer.viewport_set_measure_render_time(tree.root.get_viewport_rid(), true)
	var logged := _tick(delta, tree)
	_self_usec = Time.get_ticks_usec() - started
	return logged


func _tick(delta: float, tree: SceneTree) -> bool:
	var now := Time.get_ticks_usec()
	var wall := (now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	var msec := maxf(delta * 1000.0, wall)
	_window_age += delta
	if _window_age >= WINDOW_SEC:
		_window_age = 0.0
		_window_worst = 0.0
	_window_worst = maxf(_window_worst, msec)
	_average(delta, msec, tree)
	_census(tree)
	var resources := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	# Counting every body costs about 2 ms, so it runs every 10th physics frame; a jump is still seen within 10 frames.
	var awake := _awake_count(tree) if Engine.get_physics_frames() % 10 == 0 else _awake_last
	var woke := awake - _awake_last
	_awake_last = awake
	var logged := false
	var scripts := PhysicsCost.usec - _script_last
	_script_last = PhysicsCost.usec
	var top := _top_scripts()
	# Markers name what the frame before this tick did: loads, spawns and scene changes. Shader compiles are not visible to scripts.
	var marks: Array[String] = pending
	pending = []
	if resources - _resources >= LOAD_JUMP:
		marks.append("loads+%d" % (resources - _resources))
	if nodes - _nodes >= SPAWN_JUMP:
		marks.append("spawns+%d" % (nodes - _nodes))
	var scene := tree.current_scene if tree != null else null
	var scene_id := scene.get_instance_id() if scene != null else 0
	if scene_id != _scene_id:
		_scene_id = scene_id
		marks.append("scene %s" % (scene.scene_file_path if scene != null else "none"))
	if msec >= SPIKE_MSEC:
		spikes += 1
		worst_msec = maxf(worst_msec, msec)
	if msec >= SPIKE_MSEC or woke >= WAKE_JUMP:
		_write(msec, resources, nodes, tree, woke, scripts, top, marks)
		logged = true
	_resources = resources
	_nodes = nodes
	return logged


## Slow-frame rows say what a spike cost, not what a normal frame costs; this line per second covers every frame,
## so F5 modes can be compared without the bias of logging only the slow ones.
func _average(delta: float, msec: float, tree: SceneTree) -> void:
	if _avg_steps_at < 0:
		_avg_steps_at = Engine.get_physics_frames()
	_avg_frames += 1
	_avg_msec += msec
	_avg_process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_avg_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_avg_age += delta
	if _avg_age < AVG_SEC or _avg_frames == 0:
		return
	var file := FileAccess.open(_path, FileAccess.READ_WRITE if FileAccess.file_exists(_path) else FileAccess.WRITE)
	if file != null:
		file.seek_end()
		file.store_line("# avg t=%.1fs probe=%d scale=%.2f frames=%d frame=%.1fms process=%.1f physics=%.1f enemies=%d chasing=%d hz=%d steps=%.2f tiers=%s alert_tiers=%s" % [Time.get_ticks_msec() / 1000.0, probe_mode, tree.root.scaling_3d_scale if tree != null else 1.0, _avg_frames, _avg_msec / _avg_frames, _avg_process / _avg_frames, _avg_physics / _avg_frames, tree.get_nodes_in_group("infected_alive").size() if tree != null else 0, _enemy_states(tree)[1] if tree != null else 0, Engine.physics_ticks_per_second, float(Engine.get_physics_frames() - _avg_steps_at) / _avg_frames, _tiers(tree, false), _tiers(tree, true)])
	_avg_age = 0.0
	_avg_steps_at = -1
	_avg_frames = 0
	_avg_msec = 0.0
	_avg_process = 0.0
	_avg_physics = 0.0


func summary() -> String:
	return "Spikes: worst 5 s %.0f ms | frames over %.0f ms: %d (worst %.0f) | log %s" % [_window_worst, SPIKE_MSEC, spikes, worst_msec, PATH]


# The three physics scripts that took the most time since the last frame, as "name:ms,...".
func _top_scripts() -> String:
	var spent := {}
	for key in PhysicsCost.by_script:
		spent[key] = int(PhysicsCost.by_script[key]) - int(_script_seen.get(key, 0))
	_script_seen = PhysicsCost.by_script.duplicate()
	var keys := spent.keys()
	keys.sort_custom(func(a, b) -> bool: return spent[a] > spent[b])
	return ",".join(keys.slice(0, 3).map(func(key) -> String: return "%s:%.1f" % [key, spent[key] / 1000.0]))


## Shadow and GPU state, so a log shows why shadows are missing on one machine.
func _render_line(tree: SceneTree) -> String:
	var scene := tree.current_scene if tree != null else null
	var sun := scene.get_node_or_null("GlobalOverheadLight") as DirectionalLight3D if scene != null else null
	var sun_text := "none" if sun == null else "vis=%s shadow=%s dist=%.1f" % [sun.visible, sun.shadow_enabled, sun.directional_shadow_max_distance]
	var lamps := 0
	for lamp in tree.get_nodes_in_group("budget_lights") if tree != null else []:
		var spot := lamp.get("light") as SpotLight3D
		lamps += 1 if spot != null and spot.shadow_enabled and spot.is_visible_in_tree() else 0
	var lighting := scene.get_node_or_null("PlanningLighting") if scene != null else null
	var lights := "?" if lighting == null else "%s/cap=%d/shadows_allowed=%s" % [lighting.get("local_lights_enabled"), lighting.get("light_cap"), lighting.get("shadows_allowed")]
	return "# render: lights=" + lights + " gpu=%s driver=%s sun[%s] positional_atlas=%d shadow_lamps=%d scale3d=%.2f" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name(), sun_text, tree.root.positional_shadow_atlas_size if tree != null else 0, lamps, tree.root.scaling_3d_scale if tree != null else 1.0]


func _write(msec: float, resources: int, nodes: int, tree: SceneTree, woke: int, scripts_usec: int, top: String, marks: Array[String]) -> void:
	var player := tree.get_first_node_in_group("player") as Node3D if tree != null else null
	var at := "%.1f,%.1f" % [player.global_position.x, player.global_position.z] if player != null else "?"
	var file := FileAccess.open(_path, FileAccess.READ_WRITE if FileAccess.file_exists(_path) else FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	if not _session_marked:
		_session_marked = true
		# The file is appended across runs and builds; this line lets a log be split per run.
		file.store_line("# session start %s" % Time.get_datetime_string_from_system())
	var render := _render_line(tree)
	if render != _last_render:
		_last_render = render
		file.store_line(render)
	var viewport := tree.root.get_viewport_rid() if tree != null else RID()
	var render_cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport) if viewport.is_valid() else 0.0
	var render_gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport) if viewport.is_valid() else 0.0
	var states := _enemy_states(tree)
	var hidden := _culled(tree)
	var plan := _plan_state(tree)
	var rigid := _rigid(tree)
	file.store_line("t=%.1fs frame=%.0fms process=%.1f physics=%.1f draw=%d objects=%d resources=%+d nodes=%+d (%d) static=%dMiB video=%dMiB tex=%dMiB buf=%dMiB enemies=%d culled=%d/%d merged=%d trim=%d/%d rigid=%d awake=%d frozen=%d monitored=%d awake_top=%s probe=%d woke=%+d phys_active=%d nav=%.1f asleep=%d chasing=%d scripts=%.1f top=%s wakes=%s player=%s rcpu=%.1f rgpu=%.1f fps=%d self=%.1f particles=%s events=%s" % [
		Time.get_ticks_msec() / 1000.0, msec, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		resources - _resources, nodes - _nodes, nodes, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
		(tree.get_nodes_in_group("infected_alive").size() if tree != null else 0), hidden[0], hidden[1], plan[0], plan[1], plan[2], rigid[0], rigid[1], rigid[2], rigid[3], rigid[4], probe_mode, woke,
		Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0, states[0], states[1], scripts_usec / 1000.0, top, PhysicsCost.top_wakes(), at, render_cpu, render_gpu, int(Engine.get_frames_per_second()), _self_usec / 1000.0, _particles(tree), ",".join(marks) if not marks.is_empty() else "-"])


# Living infected that are asleep (far and unaware) and that are hunting the hero: [asleep, chasing].
## Living enemies by simulation tier, as "near/mid/lazy/far" (alerted only when `alerted_only`): near = full simulation
## range, mid = in view past it, lazy = out of view past it, far = beyond the sleep distance (ticks every 12th step).
func _tiers(tree: SceneTree, alerted_only: bool) -> String:
	var player := tree.get_first_node_in_group("player") as Node3D if tree != null else null
	if player == null:
		return "-"
	var counts := [0, 0, 0, 0]
	for enemy in tree.get_nodes_in_group("infected_alive"):
		if alerted_only and not (enemy.has_method("is_alerted") and bool(enemy.call("is_alerted"))):
			continue
		var full: float = enemy.get("full_simulation_distance")
		var sleep: float = enemy.get("sleep_distance")
		var distance_sq := (enemy as Node3D).global_position.distance_squared_to(player.global_position)
		var tier := 0 if distance_sq < full * full else (3 if distance_sq > sleep * sleep else (2 if bool(enemy.get("offscreen")) else 1))
		counts[tier] += 1
	return "%d/%d/%d/%d" % counts


func _enemy_states(tree: SceneTree) -> Array:
	var asleep := 0
	var chasing := 0
	for enemy in (tree.get_nodes_in_group("infected_alive") if tree != null else []):
		asleep += int(enemy.process_mode == Node.PROCESS_MODE_DISABLED)
		chasing += int(enemy.has_method("is_alerted") and bool(enemy.call("is_alerted")))
	return [asleep, chasing]


# Room-culled furniture: [hidden now, tagged in total].
func _culled(tree: SceneTree) -> Array:
	var props := tree.get_nodes_in_group(&"room_prop") if tree != null else []
	return [props.filter(func(prop): return not prop.visible).size(), props.size()]


# Scene state every way into play must reach alike: [merged source meshes, trim-hidden decor, trimmable decor].
func _plan_state(tree: SceneTree) -> Array:
	if tree == null:
		return [0, 0, 0]
	var merged := 0
	for holder in tree.get_nodes_in_group(&"static_merged"):
		merged += (holder.get_meta(&"static_merge_sources", []) as Array).size()
	var trimmed := tree.get_nodes_in_group(&"trim_decor")
	return [merged, trimmed.filter(func(node): return not node.visible).size(), trimmed.size()]


# Physics monitors read 0 with Jolt, so count the rigid bodies ourselves: [all, simulated and awake, frozen, reporting contacts, top awake kinds].
# A frozen body never sleeps by the engine's flag but costs nothing, so it is counted apart. The tree is walked at most every 5 s.
func _rigid(tree: SceneTree) -> Array:
	var bodies := _bodies(tree)
	var awake := 0
	var frozen := 0
	var monitored := 0
	var kinds := {}
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var rigid := body as RigidBody3D
		frozen += int(rigid.freeze)
		monitored += int(rigid.contact_monitor)
		if not rigid.freeze and not rigid.sleeping:
			awake += 1
			var kind := _kind(rigid)
			kinds[kind] = int(kinds.get(kind, 0)) + 1
	return [bodies.size(), awake, frozen, monitored, _top(kinds)]


# Emitting particle systems by what owns them, as "total:owner=count,...|systems=visible/all|lights=visible/all" (top 3). The walk runs at most once a second.
## Every 15 s: live Decals, their distinct textures and SubViewports, to tie VRAM growth (tex=) to a source.
func _census(tree: SceneTree) -> void:
	var now := Time.get_ticks_msec()
	if tree == null or tree.current_scene == null or now - _census_at < 15000:
		return
	_census_at = now
	var decals := 0
	var textures := {}
	for node in tree.current_scene.find_children("*", "Decal", true, false):
		decals += 1
		for texture: Texture2D in [node.texture_albedo, node.texture_normal, node.texture_emission]:
			if texture != null:
				textures[texture.get_rid()] = true
	var views := 0
	var pixels := 0
	for node in tree.root.find_children("*", "SubViewport", true, false):
		views += 1
		pixels += node.size.x * node.size.y
	var file := FileAccess.open(_path, FileAccess.READ_WRITE if FileAccess.file_exists(_path) else FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line("# census t=%.1fs decals=%d decal_textures=%d subviewports=%d viewport_px=%d tex=%dMiB" % [now / 1000.0, decals, textures.size(), views, pixels, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0)])


func _particles(tree: SceneTree) -> String:
	if tree == null or tree.current_scene == null:
		return "-"
	if Time.get_ticks_msec() - _particles_at < 1000:
		return _particles_text
	_particles_at = Time.get_ticks_msec()
	var kinds := {}
	var total := 0
	var systems := 0 # every particle system, emitting or not, visible or not
	var shown := 0
	var idle := {} # visible but not emitting: what the F5 particle step hides for free
	for node in tree.current_scene.find_children("*", "GeometryInstance3D", true, false):
		if not (node is GPUParticles3D or node is CPUParticles3D):
			continue
		systems += 1
		var visible_now: bool = node.is_visible_in_tree()
		shown += 1 if visible_now else 0
		if not visible_now:
			continue
		var owner_node := node.get_parent()
		var script: Script = owner_node.get_script() if owner_node != null else null
		var kind := script.resource_path.get_file().get_basename() if script != null else String(node.name).rstrip("0123456789@")
		if node.emitting:
			total += 1
			kinds[kind] = int(kinds.get(kind, 0)) + 1
		else:
			idle[kind] = int(idle.get(kind, 0)) + 1
	var lights := 0
	var lights_shown := 0
	var lit := {} # visible lights by owner: lamps from the budget, or flashlight, flashes, enemy glows
	for node in tree.current_scene.find_children("*", "Light3D", true, false):
		lights += 1
		if node.is_visible_in_tree():
			lights_shown += 1
			var light_owner := node.get_parent()
			var light_script: Script = light_owner.get_script() if light_owner != null else null
			var light_kind := light_script.resource_path.get_file().get_basename() if light_script != null else String(node.name).rstrip("0123456789@")
			lit[light_kind] = int(lit.get(light_kind, 0)) + 1
	_particles_text = "%d:%s|systems=%d/%d|lights=%d/%d|idle=%s|lit=%s" % [total, _top(kinds), shown, systems, lights_shown, lights, _top(idle), _top(lit)]
	return _particles_text


# Awake (simulated, not sleeping) rigid bodies now; cheap enough to run every frame while the overlay is open.
func _awake_count(tree: SceneTree) -> int:
	var awake := 0
	for body in _bodies(tree):
		if is_instance_valid(body) and not body.freeze and not body.sleeping:
			awake += 1
	return awake


# Every RigidBody3D in the current scene, walked at most every 5 s.
func _bodies(tree: SceneTree) -> Array:
	if tree == null or tree.current_scene == null:
		return []
	if _rigid_bodies.is_empty() or Time.get_ticks_msec() - _rigid_at > 5000:
		_rigid_at = Time.get_ticks_msec()
		_rigid_bodies = tree.current_scene.find_children("*", "RigidBody3D", true, false)
	return _rigid_bodies


# What an awake body is: its model for a prop, else its script file, else its class.
func _kind(body: RigidBody3D) -> String:
	var model = body.get("model_path")
	if model is String and not model.is_empty():
		return model.get_file().get_basename()
	var script := body.get_script() as Script
	return script.resource_path.get_file().get_basename() if script != null else body.get_class()


# The four most common awake kinds as "kind:count,..." so a body type that never sleeps shows up in the log.
func _top(kinds: Dictionary) -> String:
	var keys := kinds.keys()
	keys.sort_custom(func(a, b) -> bool: return kinds[a] > kinds[b])
	return ",".join(keys.slice(0, 4).map(func(key) -> String: return "%s:%d" % [key, kinds[key]]))
