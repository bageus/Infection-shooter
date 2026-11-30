extends SceneTree
## Store web profile (Yandex and itch share it): forced options, no lore, no rows for forced options, tutorial gift until beaten.

const PREFS := preload("res://game/bootstrap/app/menu/menu_preferences.gd")
const PLATFORM := preload("res://game/infrastructure/platform/public/platform.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const FRONT := preload("res://game/bootstrap/app/menu/front_end.tscn")
const TUTORIAL := "tutorial_lvl"
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	PLATFORM.debug_id = "itch" # debug builds read this, so the store profile runs headless
	_check(PREFS.store_web(), "itch and yandex share the store profile")
	PLATFORM.debug_id = "yandex"
	_check(PREFS.store_web(), "yandex is in the store profile")
	PLATFORM.debug_id = "desktop"
	_check(not PREFS.store_web(), "desktop is not in the store profile")
	PLATFORM.debug_id = "itch"
	var prefs := PREFS.new()
	prefs.reset()
	prefs.apply_to_game(self)
	for key in ["active_medkits", "enemy_health_bars", "camera_shake", "post_fx", "bullet_impact_smoke", "hide_unseen_props", "dust"]:
		_check(prefs.values[key] == true, "Store build forces %s on" % key)
	await _menu_checks()
	PLATFORM.debug_id = ""
	print("Store web menu tests: %d failures" % failures)
	quit(failures)


func _menu_checks() -> void:
	var frontend := FRONT.instantiate()
	root.add_child(frontend)
	current_scene = frontend
	await process_frame
	var menu: Control = frontend.get_node("Menu")
	menu.refresh()
	await process_frame
	_check(menu.content.find_child("About", true, false) == null, "Store build has no lore button")
	_check(menu.content.find_child("AboutUs", true, false) != null, "Store build keeps the about-us button")
	var tutorial := menu.content.find_child("Tutorial", true, false) as Button
	if tutorial != null:
		var gift := tutorial.find_child("TutorialGift", false, false)
		_check((gift != null) == (not WALLET.is_beaten(TUTORIAL)), "Tutorial gift shows until the tutorial is beaten")
	menu.call("_open_dialog", "settings") # not activate(): that plays the click sound, which outlives the test
	await process_frame
	var dialog: Control = menu.modal
	_check(dialog.find_child("ActiveMedkits", true, false) == null, "Store build has no active medkits row")
	_check(dialog.find_child("EnemyHealthBars", true, false) == null, "Store build has no enemy health bars row")
	_check(dialog.find_child("CameraShake", true, false) == null, "Store build has no camera shake row")
	_check(dialog.find_child("PostFx", true, false) == null, "Store build has no post-processing row")
	var hints := dialog.find_child("FloorHints", true, false) as CheckButton
	_check(hints != null and hints.text == "Вспомогательные указатели", "Floor hints are renamed to auxiliary markers")
	_check(dialog.find_child("Counter_show_fps", true, false) != null, "Debug build keeps the FPS counter row")
	menu.close_dialog()
	# Finish teardown before quitting, or the menu's click stream reports as leaked.
	frontend.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
