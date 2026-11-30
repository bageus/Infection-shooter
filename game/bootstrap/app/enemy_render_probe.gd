extends RefCounted
## F5 debug probe: switches off parts of the enemy rendering one step at a time (particles, shadows, models), so the
## frame time shown by F3 says what the enemies cost on this GPU. Simulation keeps running; mode 0 restores everything.
const NAMES := ["normal", "enemy particles off", "+ enemy shadows off", "+ enemy models hidden", "+ blood hidden", "+ lights off", "+ all particles off", "+ enemy animation off", "+ enemy physics scripts off", "+ enemies frozen", "+ 3D drawing off"]
const HIDDEN := &"probe_hidden"
const SHADOW := &"probe_shadow"
const FROZEN := &"probe_frozen"
const NO_PHYSICS := &"probe_no_physics"
const LAMP_CAP := &"probe_lamp_cap"


## Switches off scene-wide parts for modes 4+ (blood marks, lights, particles). Walks the whole tree, so call it
## only when the mode changes, not every frame.
static func apply_world(tree: SceneTree, mode: int) -> void:
	# Mode 7 pauses enemy animation, 8 stops their physics scripts (the rest of their processing keeps running), 9 freezes
	# them entirely, 10 stops drawing 3D: what stays slow is the rest of the game.
	for enemy: Node in tree.get_nodes_in_group("infected"):
		_physics_scripts(enemy, mode >= 8)
		if mode >= 9 and enemy.process_mode != Node.PROCESS_MODE_DISABLED:
			enemy.set_meta(FROZEN, enemy.process_mode)
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
		elif mode < 9 and enemy.has_meta(FROZEN):
			enemy.process_mode = enemy.get_meta(FROZEN)
			enemy.remove_meta(FROZEN)
	_lamp_budget(tree, mode >= 5)
	tree.root.disable_3d = mode >= 10
	Engine.set_meta("probe_no_animation", mode >= 7) # The screen-reach check keeps enemy animation paused.
	for node in tree.root.find_children("*", "Node3D", true, false):
		var cls := 0
		if node.has_meta("blood_effect"):
			cls = 4
		elif node is Light3D:
			cls = 5
		elif node is GPUParticles3D or node is CPUParticles3D:
			cls = 6
		if cls > 0 and not node.is_in_group("infected"):
			_hide(node, mode >= cls)


## Applies `mode` to every living enemy; call again for new spawns.
static func apply(tree: SceneTree, mode: int) -> void:
	for enemy: Node in tree.get_nodes_in_group("infected"):
		_walk(enemy, mode)
		if enemy is Node3D:
			_hide(enemy as Node3D, mode >= 3)


static func _walk(node: Node, mode: int) -> void:
	for child in node.get_children():
		if child is GPUParticles3D:
			_hide(child as Node3D, mode >= 1)
		elif child is GeometryInstance3D:
			var mesh := child as GeometryInstance3D
			if mode >= 2 and not mesh.has_meta(SHADOW):
				mesh.set_meta(SHADOW, mesh.cast_shadow)
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif mode < 2 and mesh.has_meta(SHADOW):
				mesh.cast_shadow = mesh.get_meta(SHADOW)
				mesh.remove_meta(SHADOW)
		_walk(child, mode)


## Mode 5 sets the lamp budget to zero: hiding the lights alone is undone by the budget at the next refresh.
static func _lamp_budget(tree: SceneTree, off: bool) -> void:
	var lighting := tree.current_scene.get_node_or_null("PlanningLighting") if tree.current_scene != null else null
	if lighting == null:
		return
	if off and not lighting.has_meta(LAMP_CAP):
		lighting.set_meta(LAMP_CAP, int(lighting.get("light_cap")))
		lighting.set("light_cap", 0)
		lighting.call("refresh_light_budget")
	elif not off and lighting.has_meta(LAMP_CAP):
		lighting.set("light_cap", lighting.get_meta(LAMP_CAP))
		lighting.remove_meta(LAMP_CAP)
		lighting.call("refresh_light_budget")


## Turns `_physics_process` off on the enemy and its descendants; only nodes that had it on are turned back on.
static func _physics_scripts(node: Node, off: bool) -> void:
	if off and node.is_physics_processing():
		node.set_meta(NO_PHYSICS, true)
		node.set_physics_process(false)
	elif not off and node.has_meta(NO_PHYSICS):
		node.set_physics_process(true)
		node.remove_meta(NO_PHYSICS)
	for child in node.get_children():
		_physics_scripts(child, off)


# Only nodes this probe hid are shown again, so enemies hidden by fog rooms stay hidden.
static func _hide(node: Node3D, hidden: bool) -> void:
	if hidden and node.visible:
		node.set_meta(HIDDEN, true)
		node.visible = false
	elif not hidden and node.has_meta(HIDDEN):
		node.visible = true
		node.remove_meta(HIDDEN)
