extends SceneTree
const MAP := preload("res://game/presentation/office_floor/public/base_office_layout.tscn")
const HUNGER := preload("res://game/features/infected/public/infected_hunger.tscn")
const SEARCH_BUDGET := preload("res://game/features/infected/public/chase_search_budget.gd")
var stage: Node3D
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 90
	var mode := args[1] if args.size() > 1 else "chase"
	stage = Node3D.new()
	root.add_child(stage)
	var m := MAP.instantiate()
	stage.add_child(m)
	var fb := StaticBody3D.new(); fb.collision_layer = 3
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(80,.2,60); cs.shape = bx; cs.position.y = -.1
	fb.add_child(cs); stage.add_child(fb)
	var target := Node3D.new(); stage.add_child(target); target.position = Vector3(12,1,0)
	var budget := SEARCH_BUDGET.new(); stage.add_child(budget)
	var actors: Array = []
	for i in n:
		var a := HUNGER.instantiate() as CharacterBody3D
		a.position = Vector3(-20 + (i % 10) * .85, 1, -10 + (i / 10) * .85)
		stage.add_child(a)
		if mode == "unaware": a.call("watch_target", target)
		else: a.call("set_target", target)
		a.call("configure_chase_budget", budget)
		actors.append(a)
	Engine.max_fps = 0
	if OS.get_environment("NOANIM") == "1": Engine.set_meta("probe_no_animation", true)
	for i in 300: await process_frame
	var ph: Array[float] = []; var pr: Array[float] = []; var nv: Array[float] = []; var tot: Array[float] = []
	PhysicsCost.by_script.clear()
	var last := Engine.get_physics_frames()
	var t_start := Time.get_ticks_usec()
	var prev := t_start
	var frames := 0
	for i in 600:
		await process_frame
		var now := Time.get_ticks_usec()
		tot.append((now - prev) / 1000.0); prev = now
		pr.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		if Engine.get_physics_frames() != last:
			ph.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
			nv.append(Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0)
			last = Engine.get_physics_frames()
		frames += 1
	var wall := (Time.get_ticks_usec() - t_start) / 1000.0
	print("BENCH n=%d mode=%s frames=%d wall_ms_per_frame=%.2f %s | process %s | physics %s | nav %s | ticks=%d" % [n, mode, frames, wall / frames, _s(tot), _s(pr), _s(ph), _s(nv), ph.size()])
	print("nodes=%d objects=%d bodies=%d active=%d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), 0, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)])




	var ks := PhysicsCost.by_script.keys()
	ks.sort_custom(func(a, b): return PhysicsCost.by_script[a] > PhysicsCost.by_script[b])
	for k in ks.slice(0, 14): print("COST %s %.3f ms/tick" % [k, PhysicsCost.by_script[k] / 1000.0 / maxi(ph.size(), 1)])
	quit(0)
func _s(a: Array[float]) -> String:
	var b := a.duplicate(); b.sort()
	var s := 0.0
	for v in b: s += v
	return "mean=%.2f p50=%.2f p95=%.2f p99=%.2f" % [s / b.size(), b[b.size()/2], b[int(b.size()*0.95)], b[int(b.size()*0.99)]]
