extends SceneTree
const DESTRUCTION_QUALITY := preload("res://game/core/vfx/public/destruction_quality.gd")
const FRONT := preload("res://game/bootstrap/app/menu/front_end.tscn")
const EFFECTS_QUALITY := preload("res://game/core/vfx/public/effects_quality.gd")
const BAKED := preload("res://game/presentation/office_floor/public/baked_biomass_floor.gd")
const PROP := preload("res://game/presentation/office_floor/public/props/environment_prop.tscn")
const PREFS := preload("res://game/bootstrap/app/menu/menu_preferences.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var had := FileAccess.file_exists(PREFS.FILE)
	var saved := FileAccess.get_file_as_bytes(PREFS.FILE) if had else PackedByteArray()
	var frontend := FRONT.instantiate()
	root.add_child(frontend)
	current_scene = frontend
	await process_frame
	var menu: Control = frontend.get_node("Menu")
	menu.preferences.reset()
	menu.refresh()
	_check(menu.content.find_child("NoSave", true, false) == null, "No save: no continue row or notice is reserved")
	_check(menu.text("noSave") == "Нет сохранения", "No campaign suffix")
	menu.activate("settings")
	await process_frame
	var dialog: Control = menu.modal
	var tabs: TabContainer = dialog.settings.tabs
	_check(tabs.get_tab_count() == 4, "Exactly four settings pages")
	_check(tabs.get_tab_title(0) == "Основные" and tabs.get_tab_title(3) == "Аудио", "Tabs have translated names")
	_check(tabs.get_child(0).find_child("Language", true, false) != null, "Language belongs to General")
	_check(tabs.get_child(2).find_child("Occlusion", true, false) != null, "Occlusion belongs to Video")
	_general_checks(tabs)
	var lighting := tabs.get_child(2).find_child("Lighting", true, false) as CheckButton
	_check(lighting != null and lighting.button_pressed, "Lighting belongs to Video and defaults on")
	lighting.set_pressed(false)
	var light_prefs := PREFS.new()
	light_prefs.load_settings()
	_check(not light_prefs.values.lighting, "Lighting toggle survives settings reload")
	lighting.set_pressed(true)
	_sunlight_checks(tabs, dialog)
	await _shadow_checks(tabs, dialog)
	_check(tabs.get_child(3).find_child("SoundToggle", true, false) == null and tabs.get_child(3).find_child("MenuMusicToggle", true, false) == null, "Audio has no on/off toggles; sliders control volume")
	_slider_checks(tabs)
	_check_notice_badge(dialog, tabs)
	_web_rule_checks()
	dialog.settings.notices._show(1)
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	_check(dialog.settings.notices.popup.visible and dialog.settings.notices.popup.size.y >= 100 and dialog.settings.notices.popup.size.y < dialog.get_viewport_rect().size.y - 24, "Notice text opens in a visible popup with usable height")
	dialog.settings.notices.popup.hide()
	tabs.current_tab = 1
	var editor: RefCounted = dialog.settings.controls
	editor.begin("move_up")
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_CTRL
	event.ctrl_pressed = true
	_check(not menu.preferences.bindings.from_event(event).is_empty(), "Standalone Ctrl is a bindable key")
	event.physical_keycode = KEY_I
	_check(menu.preferences.bindings.from_event(event).is_empty(), "Ctrl plus another key is rejected as a chord")
	event.ctrl_pressed = false
	event.physical_keycode = KEY_D
	menu.call("_input", event)
	_check(not editor.pending.is_empty(), "Conflicting assignment is rejected")
	event.physical_keycode = KEY_I
	menu.call("_input", event)
	_check(editor.pending.is_empty() and InputMap.action_has_event("move_up", event), "Binding capture changes actual movement input")
	var loaded := PREFS.new()
	loaded.load_settings()
	_check(loaded.bindings.values.move_up.code == KEY_I, "Binding survives config reload")
	editor.begin("reload")
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	menu.call("_input", event)
	_check(editor.pending.is_empty() and menu.modal == dialog, "Escape cancels capture without closing settings")
	var mouse := InputEventMouseButton.new()
	mouse.pressed = true
	mouse.button_index = MOUSE_BUTTON_RIGHT
	editor.begin("mutation_tree")
	menu.call("_input", mouse)
	_check(InputMap.action_has_event("mutation_tree", mouse), "Mouse button rebinding applies to mutation action")
	dialog.call("_language_changed", 1)
	await process_frame
	_check(dialog.find_children("*", "PopupPanel", true, false).size() == 1, "Language rebuild frees the previous notice popup")
	_check(dialog.settings.tabs.current_tab == 1 and dialog.settings.tabs.get_tab_title(1) == "Controls", "Language change preserves active tab")
	dialog.call("_defaults")
	_check(menu.preferences.bindings.values.move_up.code == KEY_W and menu.preferences.values.bullet_impact_smoke and menu.preferences.values.sunlight and menu.preferences.values.walk_speed_multiplier == 1.0 and menu.preferences.values.walk_animation_multiplier == 1.0, "Reset restores controls, sunlight and both walk multipliers")
	menu.close_dialog()
	await _check_about(menu)
	frontend.free()
	await process_frame
	if had:
		var file := FileAccess.open(PREFS.FILE, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(PREFS.FILE)
	InputMap.load_from_project_settings()
	await create_timer(0.2).timeout
	print("Settings tabs tests: %d failures" % failures)
	quit(failures)

const SHADOWS_OFF_DISTANCE := 0.5


func _sunlight_checks(tabs: TabContainer, dialog: Control) -> void:
	_smoke_checks(tabs)
	var sunlight := tabs.get_child(2).find_child("Sunlight", true, false) as CheckButton
	_check(sunlight != null, "Sunlight toggle belongs to Video")
	if sunlight == null:
		return
	_check(sunlight.button_pressed and sunlight.text == "Солнце" and not sunlight.tooltip_text.is_empty(), "Sunlight defaults on and has a translated explanation")
	sunlight.set_pressed(false)
	var saved := PREFS.new()
	saved.load_settings()
	_check(not saved.values.sunlight and saved.values.lighting, "Sunlight off persists independently of local lighting")
	var config := ConfigFile.new()
	_check(config.load(PREFS.FILE) == OK, "Settings file is readable")
	config.erase_section_key("interface_v1", "sunlight")
	config.set_value("interface_v1", "lighting", false)
	_check(config.save(PREFS.FILE) == OK, "Legacy settings fixture is saved")
	var legacy := PREFS.new()
	legacy.load_settings()
	_check(legacy.values.sunlight and not legacy.values.lighting, "Legacy settings default sunlight on without enabling old lighting-off preference")
	config.set_value("interface_v1", "sunlight", "false")
	config.save(PREFS.FILE)
	var malformed := PREFS.new()
	malformed.load_settings()
	_check(malformed.values.sunlight, "Malformed sunlight value retains typed default")
	_check(dialog.view.preferences.save_settings() == OK, "Live settings replace the fixture")
	sunlight.set_pressed(true)
	_check(dialog.view.preferences.values.sunlight, "Sunlight can be re-enabled")


func _retained_shadow_layers(stage: Node3D) -> Dictionary:
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	image.fill(Color(.2, .15, .1, .8))
	var baked := BAKED.new()
	baked.cache = {"version": 1, "y": .02, "pages": [{"x": 0, "z": 0, "png": Marshalls.raw_to_base64(image.save_png_to_buffer())}]}
	stage.add_child(baked)
	var mesh := baked.get_child(0) as MeshInstance3D
	var prop := PROP.instantiate() as RigidBody3D
	prop.model_path = "res://models/objects/enviroments/07/07_table_longest.glb"
	stage.add_child(prop)
	prop.freeze = true
	var contact := prop.get_node("ContactShadow/ContactShadowQuad") as MeshInstance3D
	var material := mesh.material_override as StandardMaterial3D
	return {"baked": baked, "mesh": mesh, "material": material, "texture": material.albedo_texture, "contact": contact}


func _shadow_checks(tabs: TabContainer, dialog: Control) -> void:
	await _destruction_checks(tabs)
	var shadows := tabs.get_child(2).find_child("Shadows", true, false) as CheckButton
	var quality := tabs.get_child(2).find_child("ShadowQuality", true, false) as HSlider
	_check(shadows.text == "Динамические тени" and not shadows.tooltip_text.is_empty(), "Shadow toggle clearly describes dynamic-only behavior")
	_check(quality.tooltip_text == dialog.view.text("shadowQualityHint"), "Quality slider explains dynamic-only scope")
	_check(shadows != null and not shadows.button_pressed, "Shadows toggle belongs to Video and defaults off")
	_check(quality != null and quality.value == 1.0 and quality.max_value == 3.0 and quality.step == 1.0, "Shadow quality slider has 4 levels and defaults to Medium")
	quality.value = 0.0
	await create_timer(0.6).timeout
	_check(PREFS.new().values.shadow_quality == 1, "Fresh preferences keep the default quality")
	var shadow_prefs := PREFS.new()
	shadow_prefs.load_settings()
	_check(int(shadow_prefs.values.shadow_quality) == 0, "Shadow quality survives settings reload")
	_check(dialog.view.text("shadowQuality0") == "Низкое", "Shadow quality level is named")
	var few := tabs.get_child(2).find_child("FewLamps", true, false) as CheckButton
	_check(few != null and not few.button_pressed and not few.tooltip_text.is_empty(), "The few-lamps switch is in Video and off by default")
	var scale := tabs.get_child(2).find_child("RenderScale", true, false) as HSlider
	_check(scale != null and scale.value == 100.0 and scale.min_value == 50.0, "The 3D scale slider is in Video at 100% by default")
	var stage := Node3D.new()
	var sun := DirectionalLight3D.new()
	sun.name = "GlobalOverheadLight"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	stage.add_child(sun)
	root.add_child(stage)
	var retained := _retained_shadow_layers(stage)
	var previous_scene := current_scene
	current_scene = stage
	shadow_prefs.values.shadows = false
	shadow_prefs.values.shadow_quality = 0
	shadow_prefs.apply_to_game(self)
	_check(retained.baked.visible and retained.baked.get_child_count() == 1 and retained.mesh.material_override == retained.material, "Dynamic off retains the actual baked-layer material")
	_check(retained.contact.visible and retained.material.albedo_texture == retained.texture, "Dynamic off preserves contact shadows and baked texture")
	_check(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, SHADOWS_OFF_DISTANCE), "Off shrinks the sun's range without touching shader-variant switches")
	shadow_prefs.values.shadows = true
	shadow_prefs.values.shadow_quality = 2
	shadow_prefs.apply_to_game(self)
	_check(sun.shadow_enabled and sun.directional_shadow_max_distance == 80.0 and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "High quality restores the authored shadow setup")
	shadow_prefs.values.shadow_quality = 0
	shadow_prefs.apply_to_game(self)
	_check(sun.directional_shadow_max_distance == 32.0 and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "Low quality shortens range and keeps the split mode")
	shadow_prefs.values.shadow_quality = 2
	shadow_prefs.apply_to_game(self)
	_check(retained.mesh.material_override == retained.material and retained.material.albedo_texture == retained.texture and retained.contact.visible, "Quality changes never rebuild or hide baked/contact layers")
	var mesh_lod := tabs.get_child(2).find_child("MeshLod", true, false) as CheckButton
	_check(mesh_lod != null and mesh_lod.button_pressed and PREFS.new().values.mesh_lod, "LOD toggle belongs to Video and defaults on")
	shadow_prefs.values.mesh_lod = false
	shadow_prefs.apply_to_game(self)
	_check(root.mesh_lod_threshold == 0.0, "LOD off disables automatic mesh LOD")
	shadow_prefs.values.mesh_lod = true
	shadow_prefs.apply_to_game(self)
	_check(root.mesh_lod_threshold == 1.0, "LOD on restores the engine default")
	current_scene = previous_scene
	stage.queue_free()
	quality.value = 2.0


func _general_checks(tabs: TabContainer) -> void:
	_quality_checks(tabs)
	_check_presentation_options(tabs)
	_enemy_modes_checks(tabs)
	_walk_checks(tabs)


func _walk_checks(tabs: TabContainer) -> void:
	for key in ["walk_speed_multiplier", "walk_animation_multiplier"]:
		var slider := tabs.get_child(0).find_child(key.to_pascal_case(), true, false) as HSlider
		_check(slider != null, "Walk tuning slider belongs to General: " + key)
		if slider == null:
			continue
		var label := tabs.get_child(0).find_child(slider.name + "Value", true, false) as Label
		_check(slider.value == 1.0 and slider.min_value == 0.5 and slider.step == 0.05, "Walk tuning defaults and steps are usable")
		_check(slider.max_value == (1.5 if key == "walk_speed_multiplier" else 2.0), "Walk tuning maximum matches the runtime range")
		_check(label != null and label.text == "1.00×", "Multiplier value is displayed beside the slider")
		var before := PREFS.new()
		before.load_settings()
		slider.drag_started.emit()
		slider.value = 1.25
		var during := PREFS.new()
		during.load_settings()
		_check(during.values[key] == before.values[key], "Dragging walk tuning avoids settings writes")
		_check(label.text == "1.25×", "Displayed multiplier follows live changes")
		slider.drag_ended.emit(true)
		var saved := PREFS.new()
		saved.load_settings()
		_check(saved.values[key] == 1.25, "Walk tuning survives config reload")
		slider.value = 1.0


func _destruction_checks(tabs: TabContainer) -> void:
	var slider := tabs.get_child(2).find_child("DestructionQuality", true, false) as HSlider
	_check(slider != null and slider.min_value == 0.0 and slider.max_value == 2.0 and slider.step == 1.0 and slider.value == 1.0, "Destruction quality slider in Video has 3 levels and defaults to Medium")
	slider.value = 2.0
	await create_timer(0.6).timeout
	var prefs := PREFS.new()
	prefs.load_settings()
	_check(int(prefs.values.destruction_quality) == 2, "Destruction quality survives settings reload")
	_check(int(PREFS.new().values.destruction_quality) == DESTRUCTION_QUALITY.MEDIUM, "Fresh preferences use Medium destruction")
	prefs.apply_to_game(self)
	_check(DESTRUCTION_QUALITY.level == DESTRUCTION_QUALITY.HIGH, "Destruction quality reaches the destruction systems")
	slider.value = 1.0
	await create_timer(0.6).timeout


func _quality_checks(tabs: TabContainer) -> void:
	var quality := tabs.get_child(2).find_child("EffectsQuality", true, false) as OptionButton
	_check(quality != null and quality.item_count == 3 and quality.selected == 2, "Effects quality belongs to Video: low, medium, high, default high")
	quality.select(0)
	quality.item_selected.emit(0)
	var quality_prefs := PREFS.new()
	quality_prefs.load_settings()
	_check(quality_prefs.values.effects_quality == 0 and EFFECTS_QUALITY.level == 0, "Effects quality survives reload and reaches the effects")
	quality.select(2)
	quality.item_selected.emit(2)


func _check_about(menu: Node) -> void:
	menu.activate("about")
	await process_frame
	var found := false
	for label: Label in menu.modal.find_children("*", "Label", true, false):
		if label.text == "VECTRION":
			found = true
			_check(label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "VECTRION heading is centred")
	_check(found, "Lore heading exists")
	menu.close_dialog()
	menu.activate("about_us")
	await process_frame
	var credit_lines := 0
	for label: Label in menu.modal.find_children("*", "Label", true, false):
		credit_lines += int(label.text.contains("http") or label.text.contains("CC"))
	_check(credit_lines == 0, "About us shows no sound attribution; authorship ships in credits.json")
	_check(menu.modal.find_children("*", "LinkButton", true, false).size() == 3, "About us keeps the three social links")


## Web builds fix these values in code: checked on the pure rule, since headless tests run as desktop.
func _web_rule_checks() -> void:
	var values: Dictionary = PREFS.new().values.duplicate()
	values.blood_green = true
	values.blood_level = 0
	PREFS.apply_web_rules(values)
	_check(not values.shadows and not values.sunlight and values.lighting and values.mesh_lod and values.keep_corpses, "Web fixes shadows, sun, lights, mesh LOD and body budget")
	_check(values.occlusion_mode == 0 and values.blood_style == 1, "Web uses silhouettes and procedural blood")
	_check(values.blood_green, "Web keeps green blood when chosen")
	_check(values.blood_level == PREFS.DEFAULTS.blood_level, "Web fixes the blood amount at medium")
	values.blood_green = false
	values.blood_level = 2
	PREFS.apply_web_rules(values)
	_check(not values.blood_green and values.blood_level == PREFS.DEFAULTS.blood_level, "Web keeps red blood when chosen, at the fixed amount")
	values.test_mutagen = true
	values.enemies_no_damage = true
	values.walk_speed_multiplier = 1.3
	PREFS.apply_web_rules(values)
	_check(not values.test_mutagen and not values.enemies_no_damage and values.walk_speed_multiplier == 1.0, "Web resets debug toggles and speed tuning, which have no rows")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _check_notice_badge(dialog: Control, tabs: TabContainer) -> void:
	var notices: RefCounted = dialog.settings.notices
	var badge: Button = notices.badge
	_check(badge.is_inside_tree() and dialog.is_ancestor_of(badge) and badge.text == "!", "One shared ! badge serves every tab")
	for page_index in 4:
		_check(not tabs.get_child(page_index).is_ancestor_of(badge), "Notice badge stays outside scrolling tab contents")
	tabs.current_tab = 0
	_check(not badge.visible, "General has no ! badge")
	tabs.current_tab = 3
	_check(not badge.visible, "Audio without a notice hides the badge")
	tabs.current_tab = 1
	_check(badge.visible and badge.tooltip_text == notices.messages[1], "Badge follows the active tab's notice")
	tabs.current_tab = 0
	var page_margin := tabs.get_child(0).get_child(0) as MarginContainer
	_check(page_margin.get_theme_constant("margin_top") >= 24, "Tab contents keep a clear gap below the tabs")
	var page_style := tabs.get_theme_stylebox("panel") as StyleBoxFlat
	_check(page_style != null and page_style.bg_color.a == 0.0, "Tab pages share the dialog background")


# A dragged slider changes the live value at once but writes the file only when released.
func _slider_checks(tabs: TabContainer) -> void:
	var sliders := tabs.get_child(3).find_children("*", "HSlider", true, false)
	_check(not sliders.is_empty(), "Audio page has volume sliders")
	if sliders.is_empty():
		return
	var slider := tabs.get_child(3).find_child("MusicVolume", true, false) as HSlider
	_check(slider != null, "Gameplay music slider is found by its setting key")
	if slider == null:
		return
	var before := PREFS.new()
	before.load_settings()
	slider.drag_started.emit()
	slider.value = 0.15
	var during := PREFS.new()
	during.load_settings()
	_check(is_equal_approx(during.values.music_volume, before.values.music_volume), "Dragging a slider does not write the settings file")
	slider.drag_ended.emit(true)
	var after := PREFS.new()
	after.load_settings()
	_check(is_equal_approx(after.values.music_volume, 0.15), "Releasing the slider saves the new value once")


func _smoke_checks(tabs: TabContainer) -> void:
	var smoke := tabs.get_child(2).find_child("BulletImpactSmoke", true, false) as CheckButton
	_check(smoke != null and smoke.button_pressed and smoke.text == "Дым от попаданий пуль", "Translated smoke toggle defaults on in Video")
	if smoke == null:
		return
	_check(not smoke.tooltip_text.is_empty(), "Smoke toggle explains its effect")
	smoke.set_pressed(false)
	var saved := PREFS.new()
	saved.load_settings()
	_check(not saved.values.bullet_impact_smoke, "Smoke off persists")
	smoke.set_pressed(true)


func _check_presentation_options(tabs: TabContainer) -> void:
	_check(tabs.get_child(0).find_child("TextScale", true, false) != null, "Text scale belongs to General")
	_check(tabs.get_child(2).find_child("TextScale", true, false) == null, "Text scale is absent from Video")
	_check(tabs.find_child("SkillEffects", true, false) == null, "Obsolete sprite choice is removed")
	var only := tabs.get_child(2).find_child("GameLightsOnly", true, false) as CheckButton
	_check(only != null and not only.button_pressed, "Game-only lighting belongs to Video and preserves the legacy default")
	var prefs := PREFS.new()
	prefs.load_settings()
	var previous: bool = prefs.values.game_lights_only
	prefs.values.game_lights_only = true
	prefs.save_settings()
	var reloaded := PREFS.new()
	reloaded.load_settings()
	_check(reloaded.values.game_lights_only, "Game-only lighting survives settings reload")
	prefs.values.game_lights_only = previous
	prefs.save_settings()
func _enemy_modes_checks(tabs: TabContainer) -> void:
	for entry in [["EnemiesIgnorePlayer", "enemies_ignore_player"], ["EnemiesNoDamage", "enemies_no_damage"]]:
		var toggle := tabs.get_child(0).find_child(entry[0], true, false) as CheckButton
		_check(toggle != null, "Enemy mode belongs to General")
		if toggle == null:
			continue
		_check(not toggle.button_pressed and not toggle.tooltip_text.is_empty(), "Enemy mode defaults off with explanation")
		toggle.set_pressed(true)
		var saved := PREFS.new()
		saved.load_settings()
		_check(bool(saved.values[entry[1]]), "Enemy mode survives settings reload")
		toggle.set_pressed(false)
	var defaults := PREFS.new()
	defaults.values.enemies_ignore_player = true
	defaults.values.enemies_no_damage = true
	defaults.reset()
	_check(not defaults.values.enemies_ignore_player and not defaults.values.enemies_no_damage, "Reset restores ordinary enemy rules")
	var before := FileAccess.get_file_as_bytes(PREFS.FILE)
	var malformed := ConfigFile.new()
	malformed.set_value("interface_v1", "enemies_ignore_player", "yes")
	malformed.set_value("interface_v1", "enemies_no_damage", 1)
	malformed.save(PREFS.FILE)
	var legacy := PREFS.new()
	legacy.load_settings()
	_check(not legacy.values.enemies_ignore_player and not legacy.values.enemies_no_damage, "Malformed or missing preference flags preserve ordinary gameplay")
	FileAccess.open(PREFS.FILE, FileAccess.WRITE).store_buffer(before)
	var mission := load("res://game/bootstrap/app/main.gd").new() as Node3D
	var target := Node3D.new()
	mission.set("player", target)
	mission.call("set_enemy_gameplay_modes", true, false)
	_check(target.get_meta("enemy_gameplay_modes_v1").ignore_player, "Mission settings command injects policy into its player")
	target.free()
	mission.free()
