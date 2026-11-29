extends SceneTree
## The medkit cell: default key H, rebinding shows on the cell, hidden in planning.

const BINDINGS := preload("res://game/bootstrap/app/menu/control_bindings.gd")
const BUTTON := preload("res://game/bootstrap/app/web_medkit_button.gd")
const MEDKITS := preload("res://game/bootstrap/app/web_medkits.gd")
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var bindings := BINDINGS.new()
	_expect(bindings.values["medkit"] == {"kind": "key", "code": KEY_H}, "Medkit defaults to H")
	var event := InputEventKey.new()
	event.keycode = KEY_J
	event.physical_keycode = KEY_J
	_expect(bindings.bind("medkit", event) == "", "Medkit accepts a free key")
	bindings.apply()
	_expect(InputMap.action_get_events("medkit")[0].physical_keycode == KEY_J, "Rebinding changes the medkit action")

	var main_script := GDScript.new()
	main_script.source_code = "extends Node\nvar planning_mode: Node\n"
	main_script.reload()
	var hud_script := GDScript.new()
	hud_script.source_code = "extends Node\nvar antidote_panel: Panel\nvar gas_mask_panel: Panel\nvar key_panel: Panel\nfunc action_label(action: String) -> String:\n\treturn OS.get_keycode_string(InputMap.action_get_events(action)[0].physical_keycode)\n"
	hud_script.reload()
	var planning_script := GDScript.new()
	planning_script.source_code = "extends Node\nvar active := false\n"
	planning_script.reload()

	var main := Node.new()
	main.set_script(main_script)
	root.add_child(main)
	var planning := Node.new()
	planning.set_script(planning_script)
	planning.name = "Planning"
	main.add_child(planning)
	main.set("planning_mode", planning)
	var hud := Node.new()
	hud.set_script(hud_script)
	hud.name = "PrototypeHUD"
	main.add_child(hud)
	var panel := Panel.new()
	panel.name = "AntidotePanel"
	panel.size = Vector2(70, 60)
	panel.position = Vector2(100, 400)
	var key := Button.new()
	key.name = "KeyHint"
	panel.add_child(key)
	var symbol := TextureRect.new()
	symbol.name = "Symbol"
	panel.add_child(symbol)
	var count := Label.new()
	count.name = "AntidoteCount"
	panel.add_child(count)
	hud.antidote_panel = panel
	hud.add_child(panel)
	var gas_mask := Panel.new()
	gas_mask.offset_left = 470.0
	gas_mask.offset_right = 544.0
	var key_frame := Panel.new()
	key_frame.offset_left = 552.0
	key_frame.offset_right = 626.0
	hud.gas_mask_panel = gas_mask
	hud.key_panel = key_frame
	hud.add_child(gas_mask)
	hud.add_child(key_frame)
	var button := BUTTON.new()
	main.add_child(button)
	button.setup(main)

	main.set_meta(&"active_medkits", true)
	main.set_meta(MEDKITS.META, 3)
	await process_frame
	await process_frame
	var cell := button.get("cell") as Panel
	_expect(cell != null and cell.visible, "An active run with medkits shows the cell")
	_expect(cell.get_node("KeyHint").text == "J", "The cell shows the rebound key")
	_expect(cell.get_node("AntidoteCount").text == "3", "The cell counts the medkits")
	_expect(cell.get_node("KeyHint").pressed.get_connections().size() == 1, "The cell key is connected once, to the medkit")
	_expect(gas_mask.offset_left == 552.0 and key_frame.offset_left == 634.0, "The medkit takes the slot before the gas mask and key")
	planning.set("active", true)
	await process_frame
	_expect(not cell.visible, "The cell is hidden in planning mode")
	_expect(gas_mask.offset_left == 470.0 and key_frame.offset_left == 552.0, "Hidden medkit leaves the gas mask and key in place")
	planning.set("active", false)
	main.set_meta(&"active_medkits", false)
	await process_frame
	_expect(not cell.visible, "The cell stays hidden without active medkit use")
	main.free()
	print("Web medkit cell tests: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)
