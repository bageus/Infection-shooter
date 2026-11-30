extends SceneTree
## Web shop panel in the main menu: shown only where the platform has the shop, buying changes the saved profile.

const SCREEN := preload("res://game/bootstrap/app/menu/menu_screen.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
var failures := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)


func _init() -> void:
	call_deferred("_run")


func _buttons(node: Node, found: Array[Button]) -> void:
	for child in node.get_children():
		if child is Button:
			found.append(child)
		_buttons(child, found)


func _run() -> void:
	WALLET.path = "user://web_shop_panel_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WALLET.path))
	WALLET.reset_cache()
	root.size = Vector2i(1280, 720)
	var menu := Control.new()
	menu.set_script(SCREEN)
	root.add_child(menu)
	menu.get("preferences").values.language = "ru"
	menu.get("preferences").values.volume = 0.0 # a playing click would still hold its audio stream at exit
	_check(menu.shop == null, "no shop on a platform without the endless mode")
	menu.shop_enabled = true
	menu.refresh()
	await process_frame
	_check(is_instance_valid(menu.shop), "the shop shows on the main menu")
	WALLET.profile()["coins"] = 0 # debug builds grant 1,000,000 on the first shop; this test starts poor
	var all: Array[Button] = []
	_buttons(menu.shop, all)
	var pistol_pack := all.filter(func(b: Button) -> bool: return str(b.get_meta("caption", b.text)).contains("80"))
	_check(not pistol_pack.is_empty(), "the pistol pack costs 80")
	pistol_pack[0].pressed.emit()
	_check(WALLET.profile()["ammo"].is_empty(), "too few coins: nothing is bought")
	WALLET.profile()["coins"] = 500
	menu.refresh()
	await process_frame
	all.clear()
	_buttons(menu.shop, all)
	all.filter(func(b: Button) -> bool: return str(b.get_meta("caption", b.text)).contains("80"))[0].pressed.emit()
	await process_frame
	_check(WALLET.profile()["ammo"].get("pistol", 0) == 60 and WALLET.coins() == 420, "the pack is bought: +60 ammo, -80 coins")
	menu.set("screen_kind", "pause")
	menu.refresh()
	await process_frame
	_check(is_instance_valid(menu.shop), "the shop shows in the pause menu too, for purchases during a run")
	# Slot strip: shown for a picked weapon, closed by a click elsewhere, and closed by choosing a slot (even the same one).
	WALLET.profile()["owned"].append("sniper")
	menu.shop._pick("sniper")
	await process_frame
	var row: Control = menu.shop._slot_row
	_check(row.visible, "a picked weapon shows the slot strip")
	var inside := InputEventMouseButton.new()
	inside.button_index = MOUSE_BUTTON_LEFT
	inside.pressed = true
	inside.global_position = row.get_global_rect().get_center()
	menu.shop._input(inside)
	_check(row.visible, "a click on the strip is left to its buttons")
	var away := InputEventMouseButton.new()
	away.button_index = MOUSE_BUTTON_LEFT
	away.pressed = true
	away.global_position = Vector2(5, 5)
	menu.shop._input(away)
	_check(not row.visible and menu.shop._picked.is_empty(), "a click elsewhere closes the strip without assigning")
	menu.shop._pick("sniper")
	await process_frame
	menu.shop._slot_row.get_child(1).pressed.emit()
	_check(WALLET.profile()["slots"][1] == "sniper" and not menu.shop._slot_row.visible, "choosing slot 2 assigns it and closes the strip")
	menu.shop._pick("sniper")
	await process_frame
	menu.shop._slot_row.get_child(1).pressed.emit()
	_check(WALLET.profile()["slots"][1] == "sniper" and not menu.shop._slot_row.visible, "choosing the slot it is already in closes the strip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WALLET.path))
	menu.free()
	await process_frame
	print("web shop panel tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)
