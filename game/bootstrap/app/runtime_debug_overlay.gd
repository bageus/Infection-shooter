extends CanvasLayer
## Read-only runtime diagnostics; no infection or simulation state changes.
var infection: Node
var occlusion: Node
var label: Label
const PROBE := preload("res://game/bootstrap/app/enemy_render_probe.gd")
const COST_PROBE := preload("res://game/bootstrap/app/render_cost_probe.gd")
const SPIKES := preload("res://game/bootstrap/app/frame_spike_log.gd")
var spikes := SPIKES.new()
var planning_ui: Control
var _wanted := false
var _elapsed := 0.0
var _probe := 0
var _cost_probe := COST_PROBE.new()


func setup(runtime: Node, effects: Node) -> void:
	infection = runtime
	occlusion = effects
	planning_ui = get_parent().get_node_or_null("PlanningUI") as Control
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	label = Label.new()
	label.position = Vector2(16, 110)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.hide()
	set_process(false)
	infection.control_loss_changed.connect(_control_loss_changed)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_wanted = not _wanted
		set_process(_wanted)
		_apply_visibility()
		refresh()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		_probe = (_probe + 1) % PROBE.NAMES.size()
		spikes.probe_mode = _probe
		PROBE.apply(get_tree(), _probe)
		PROBE.apply_world(get_tree(), _probe)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		# Bisect switch for the recent speed-ups: 1 animation always on, 2 + sounds every frame, 3 + rooms not culled.
		Engine.set_meta("legacy_perf", (int(Engine.get_meta("legacy_perf", 0)) + 1) % 4)
		if int(Engine.get_meta("legacy_perf")) >= 3:
			get_tree().call_group("darkness_zone", "uncull_room")
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F7:
		_cost_probe.start(get_tree())
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		# Probe: halves the physics rate (and back) to see how many physics steps per frame the crowd costs; the log's hz= shows it.
		Engine.physics_ticks_per_second = 30 if Engine.physics_ticks_per_second >= 60 else 60
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F4:
		var effects = get_parent().get("blood_effects")
		if is_instance_valid(effects):
			print("[Blood] F4 debug paint mode %d (0 off, 1 magenta unshaded, 2 magenta over everything)" % effects.call("cycle_debug"))


func _process(delta: float) -> void:
	spikes.tick(delta, get_tree())
	_cost_probe.tick(delta, get_tree())
	_apply_visibility()
	_elapsed += delta
	if _elapsed >= .25:
		_elapsed = 0.0
		if _probe > 0:
			PROBE.apply(get_tree(), _probe)
		refresh()


## The planner's panels are drawn under this label's layer, so the text is hidden while the planner is open.
func _apply_visibility() -> void:
	label.visible = _wanted and not (is_instance_valid(planning_ui) and planning_ui.visible)


func refresh() -> void:
	if not is_instance_valid(infection) or not is_instance_valid(occlusion):
		return
	label.text = "F3 DEBUG | FPS %d | process %.1f ms | physics %.1f ms\nMutation %.1f / threshold %.1f | control lost %s | paused %s\nOcclusion %d | walls %d | material variants %d | queued %d | rebuilds %d\nRender: draw calls %d | objects %d | primitives %dk | video %d MiB\n%s\n%s\nF5 probe: %s" % [
		Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		infection.call("get_mutation"), infection.call("get_critical_threshold"), infection.call("is_control_lost"), get_tree().paused,
		occlusion.mode, occlusion.walls.records.size(), occlusion.walls.active_materials.size(), occlusion.walls.pending.size(), occlusion.rebuild_count,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _blood_line(), spikes.summary(), "%s | F6 legacy: %d | F9 physics: %d Hz" % [PROBE.NAMES[_probe], int(Engine.get_meta("legacy_perf", 0)), Engine.physics_ticks_per_second]]


func _blood_line() -> String:
	var effects = get_parent().get("blood_effects")
	if not is_instance_valid(effects):
		return "Blood: not ready"
	var stats: Dictionary = effects.call("statistics")
	return "Blood: requests %d | dropped %d | no surface %d | marks %d | pending %d | dormant %d | baked tiles %d" % [stats.requests, stats.dropped, stats.no_surface, stats.marks, stats.pending, stats.dormant, stats.baked.get("tiles", 0)]


func _control_loss_changed(active: bool) -> void:
	if active and _wanted:
		print("Runtime debug: mutation control loss, mutation=%.2f threshold=%.2f" % [infection.call("get_mutation"), infection.call("get_critical_threshold")])


func _exit_tree() -> void:
	if is_instance_valid(infection) and infection.control_loss_changed.is_connected(_control_loss_changed):
		infection.control_loss_changed.disconnect(_control_loss_changed)
