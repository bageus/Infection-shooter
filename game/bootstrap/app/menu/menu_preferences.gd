extends RefCounted

const DISPLAY := preload("res://game/bootstrap/app/menu/display_settings.gd")
const SHADOWS := preload("res://game/bootstrap/app/menu/shadow_quality.gd")
const BINDINGS := preload("res://game/bootstrap/app/menu/control_bindings.gd")
const UI_TRANSLATIONS := preload("res://game/core/localization/public/ui_translations.gd")
const CORPSE_BUDGET := preload("res://game/features/infected/public/corpse_budget.gd")
const ROOM_CULL := preload("res://game/presentation/office_floor/public/room_cull.gd")
const ENEMY_DIFFICULTY := preload("res://game/features/infected/public/enemy_difficulty.gd")
const ENEMY_TUNING := preload("res://game/features/infected/public/enemy_tuning.gd")
const PLATFORM := preload("res://game/infrastructure/platform/public/platform.gd")
const BLOOD_LEVEL := preload("res://game/core/vfx/public/blood_level.gd")
const PROP_TRIM := preload("res://game/bootstrap/app/planning_prop_trim.gd")
const EFFECTS_QUALITY := preload("res://game/core/vfx/public/effects_quality.gd")
const DUST := preload("res://game/presentation/office_floor/public/dust_zone.gd")
const DESTRUCTION_QUALITY := preload("res://game/core/vfx/public/destruction_quality.gd")
var bindings := BINDINGS.new()

const FILE := "user://interface_settings.cfg"
const DEFAULTS := {"window_mode": 0, "resolution": "1280x720", "language": "ru", "brightness": 1.0, "text_scale": 1.0,
	"enemies_ignore_player": false, "enemies_no_damage": false, "enemy_difficulty": 1,
	"walk_speed_multiplier": 1.0, "walk_animation_multiplier": 1.0,
	"enemy_move_speed_multiplier": 1.0, "enemy_animation_multiplier": 1.0,
	"volume": 0.4, "effects_volume": 1.0, "music_volume": 1.0, "menu_music_volume": 1.0, "occlusion_mode": 0, "test_mutagen": false, "infinite_antidotes": false, "active_medkits": false, "lighting": true, "game_lights_only": false, "blood_style": 0, "blood_level": 1, "blood_green": false, "effects_quality": 2, "destruction_quality": 1,
	"bullet_impact_smoke": true, "enemy_health_bars": false, "show_fps": true, "show_enemy_count": true, "sunlight": true, "shadows": false, "shadow_quality": 1, "few_lamps": false, "render_scale": 100, "mesh_lod": true, "keep_corpses": true, "hide_unseen_props": true, "floor_hints": true, "camera_shake": true, "post_fx": true, "dust": true}
var values: Dictionary = DEFAULTS.duplicate()


func load_settings() -> void:
	# The web build starts on green blood but the player can switch it (a saved choice wins below).
	values.blood_green = store_web()
	var config := ConfigFile.new()
	if config.load(FILE) != OK:
		return
	bindings.load_config(config)
	var legacy_blood := not config.has_section_key("interface_v1", "blood_green")
	for key in DEFAULTS:
		var value: Variant = config.get_value("interface_v1", key, DEFAULTS[key])
		if typeof(value) == typeof(DEFAULTS[key]):
			values[key] = value
	if legacy_blood:
		# Older saves kept one list: 0 green, then red few, medium, maximum as 1..3.
		var old_level := int(values.blood_level)
		values.blood_green = old_level == 0
		values.blood_level = BLOOD_LEVEL.MEDIUM if old_level == 0 else clampi(old_level - 1, BLOOD_LEVEL.LOW, BLOOD_LEVEL.COUNT - 1)
		if store_web():
			values.blood_green = true
	values.window_mode = clampi(values.window_mode, 0, 1)
	if values.resolution != "auto" and DISPLAY.CATALOG.parse(values.resolution) == Vector2i.ZERO:
		values.resolution = DISPLAY.CATALOG.DEFAULT
	values.language = "en" if values.language == "en" else "ru"
	values.brightness = clampf(values.brightness, 0.8, 1.4)
	values.occlusion_mode = clampi(values.occlusion_mode, 0, 1)
	values.enemy_difficulty = clampi(values.enemy_difficulty, ENEMY_DIFFICULTY.LOW, ENEMY_DIFFICULTY.HIGH)
	values.blood_style = clampi(values.blood_style, 0, 1)
	values.blood_level = clampi(values.blood_level, 0, BLOOD_LEVEL.COUNT - 1)
	values.blood_green = bool(values.blood_green)
	if BLOOD_LEVEL.forced_green:
		values.blood_green = true
	values.effects_quality = clampi(values.effects_quality, 0, EFFECTS_QUALITY.COUNT - 1)
	values.destruction_quality = clampi(values.destruction_quality, 0, DESTRUCTION_QUALITY.COUNT - 1)
	values.walk_speed_multiplier = clampf(values.walk_speed_multiplier, 0.5, 1.5) if is_finite(values.walk_speed_multiplier) else 1.0
	values.walk_animation_multiplier = clampf(values.walk_animation_multiplier, 0.5, 2.0) if is_finite(values.walk_animation_multiplier) else 1.0
	values.enemy_move_speed_multiplier = ENEMY_TUNING.clamp_multiplier(values.enemy_move_speed_multiplier)
	values.enemy_animation_multiplier = ENEMY_TUNING.clamp_multiplier(values.enemy_animation_multiplier)
	values.shadow_quality = clampi(values.shadow_quality, 0, SHADOWS.level_count() - 1)
	values.render_scale = clampi(int(values.render_scale), 50, 100)
	values.volume = clampf(values.volume, 0.0, 1.0)
	values.effects_volume = clampf(values.effects_volume, 0.0, 1.0)
	values.music_volume = clampf(values.music_volume, 0.0, 1.0)
	values.menu_music_volume = clampf(values.menu_music_volume, 0.0, 1.0)
	if values.text_scale not in [1.0, 1.15, 1.3]:
		values.text_scale = 1.0
	if OS.has_feature("web"):
		apply_web_rules(values)


## Web builds show no rows for these, so their values are fixed here: shadows and the sun off,
## lights and mesh LOD on, silhouettes only, bodies kept to the 60 budget, blood procedural
## (no decal assets) and green or red. Effects quality keeps its default.
static func apply_web_rules(settings: Dictionary) -> void:
	settings.shadows = false
	settings.sunlight = false
	settings.lighting = true
	settings.game_lights_only = false
	settings.mesh_lod = true
	settings.occlusion_mode = 0
	settings.keep_corpses = true
	settings.effects_quality = DEFAULTS.effects_quality
	settings.blood_style = 1
	# The amount step is fixed on web; the colour switch stays.
	settings.blood_level = DEFAULTS.blood_level
	for key in ["enemies_ignore_player", "enemies_no_damage", "test_mutagen", "infinite_antidotes"]:
		settings[key] = false
	for key in ["walk_speed_multiplier", "walk_animation_multiplier", "enemy_move_speed_multiplier", "enemy_animation_multiplier"]:
		settings[key] = 1.0


## The web (Compatibility) renderer ignores the Environment brightness adjustment, so the web
## build dims or lifts the 3D view with a full-screen overlay under the HUD (layer -1).
func _apply_web_brightness(scene: Node) -> void:
	var layer := scene.get_node_or_null("WebBrightness") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "WebBrightness"
		layer.layer = -1
		var overlay := ColorRect.new()
		overlay.name = "Overlay"
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.material = CanvasItemMaterial.new()
		layer.add_child(overlay)
		scene.add_child(layer)
	var rect := layer.get_node("Overlay") as ColorRect
	var level := float(values.brightness)
	(rect.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if level > 1.0 else CanvasItemMaterial.BLEND_MODE_MIX
	rect.color = Color(1, 1, 1, (level - 1.0) * 0.5) if level > 1.0 else Color(0, 0, 0, 1.0 - level)


func save_settings() -> Error:
	var config := ConfigFile.new()
	for key in values:
		config.set_value("interface_v1", key, values[key])
	bindings.save_config(config)
	return config.save(FILE)


func reset() -> void:
	values = DEFAULTS.duplicate()
	bindings.reset()


## Yandex, itch and Playgama are one store profile: the same settings rows and the same forced options.
static func store_web() -> bool:
	return PLATFORM.detect_id() in ["yandex", "itch", "playgama"]


## Store builds have no row for these: they are always on, whatever a saved file says.
static func apply_store_rules(settings: Dictionary) -> void:
	settings.active_medkits = true
	settings.enemy_health_bars = true
	settings.camera_shake = true
	settings.post_fx = true
	settings.bullet_impact_smoke = true
	settings.hide_unseen_props = true
	settings.dust = true


## Applies the settings to the running game, not just the menu: master
## volume (the default 0.4 keeps the authored mix at 0 dB, up to +6 dB),
## sound on/off and the 3D scene brightness.
func apply_to_game(tree: SceneTree, display_user_action: bool = false) -> void:
	if store_web():
		apply_store_rules(values)
	if tree != null:
		DISPLAY.apply_to(tree.root, values, display_user_action)
	bindings.apply()
	UI_TRANSLATIONS.apply_language(str(values.language))
	var master := AudioServer.get_bus_index(&"Master")
	if master >= 0:
			AudioServer.set_bus_volume_db(master, linear_to_db(clampf(float(values.volume) / float(DEFAULTS.volume), 0.0001, 2.0)))
	for bus_name in [&"SFX", &"UI", &"Music"]:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			var level := float(values.music_volume if bus_name == &"Music" else values.effects_volume)
			AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.0001)))
			AudioServer.set_bus_mute(index, level <= 0.0)
	var menu_bus := AudioServer.get_bus_index(&"MenuMusic")
	if menu_bus >= 0:
		AudioServer.set_bus_volume_db(menu_bus, linear_to_db(maxf(float(values.menu_music_volume), 0.0001)))
		AudioServer.set_bus_mute(menu_bus, float(values.menu_music_volume) <= 0.0)
	EFFECTS_QUALITY.set_level(int(values.effects_quality))
	BLOOD_LEVEL.set_green(bool(values.blood_green))
	PROP_TRIM.apply_live(tree)
	DESTRUCTION_QUALITY.set_level(int(values.destruction_quality))
	DUST.set_enabled(tree, bool(values.dust))
	var scene := tree.current_scene if tree != null else null
	if scene != null and scene.has_method("refresh_control_labels"):
		scene.call("refresh_control_labels")
	var world := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment if scene != null else null
	if world != null and world.environment != null:
		world.environment.adjustment_enabled = true
		world.environment.adjustment_brightness = float(values.brightness)
	if scene != null and OS.has_feature("web"):
		_apply_web_brightness(scene)
	if scene != null and scene.has_method("set_enemy_gameplay_modes"):
		scene.call("set_enemy_gameplay_modes", bool(values.enemies_ignore_player), bool(values.enemies_no_damage))
	if scene != null and scene.has_method("set_test_mutagen_enabled"):
		scene.call("set_test_mutagen_enabled", bool(values.test_mutagen))
	if scene != null:
		scene.set_meta(&"active_medkits", bool(values.active_medkits)) # read by the run's medkit button
	if scene != null and scene.has_method("set_infinite_antidotes_enabled"):
		scene.call("set_infinite_antidotes_enabled", bool(values.infinite_antidotes))
	if scene != null and scene.has_method("set_post_fx_enabled"):
		scene.call("set_post_fx_enabled", bool(values.post_fx))
	if scene != null and scene.has_method("set_camera_shake_enabled"):
		scene.call("set_camera_shake_enabled", bool(values.camera_shake))
	if scene != null and scene.has_method("set_floor_hints_enabled"):
		scene.call("set_floor_hints_enabled", bool(values.floor_hints))
	if scene != null and scene.has_method("set_enemy_health_bars_enabled"):
		scene.call("set_enemy_health_bars_enabled", bool(values.enemy_health_bars))
	if scene != null and scene.has_method("set_perf_counters_enabled"):
		scene.call("set_perf_counters_enabled", OS.is_debug_build() and bool(values.show_fps), OS.is_debug_build() and bool(values.show_enemy_count))
	if scene != null and scene.has_method("set_blood_level"):
		scene.call("set_blood_level", int(values.blood_level), int(values.blood_style) == 1)
	if scene != null and scene.has_method("set_walk_tuning"):
		scene.call("set_walk_tuning", float(values.walk_speed_multiplier), float(values.walk_animation_multiplier))
	var impacts := scene.get_node_or_null("ImpactEffects") if scene != null else null
	if impacts != null:
		impacts.set("bullet_smoke_enabled", bool(values.bullet_impact_smoke))
	var lighting := scene.get_node_or_null("PlanningLighting") if scene != null else null
	if lighting != null:
		lighting.call("set_local_lights_enabled", bool(values.lighting))
		lighting.call("set_game_lights_only", bool(values.game_lights_only))
		lighting.call("set_few_lamps", bool(values.few_lamps))
	var overhead := scene.get_node_or_null("GlobalOverheadLight") as DirectionalLight3D if scene != null else null
	if overhead != null:
		# Hiding the source removes its light and shadows without changing shader variants.
		overhead.visible = bool(values.lighting) and bool(values.sunlight) and not bool(values.game_lights_only)
	SHADOWS.apply(tree, bool(values.shadows), int(values.shadow_quality))
	if tree != null:
		# 0 turns automatic mesh LOD off; 1 is the engine default. No shader recompile.
		tree.root.mesh_lod_threshold = 1.0 if values.mesh_lod else 0.0
	CORPSE_BUDGET.keep = bool(values.keep_corpses)
	ROOM_CULL.enabled = bool(values.hide_unseen_props)
	if tree != null and not ROOM_CULL.enabled:
		ROOM_CULL.restore_all(tree)
	ENEMY_DIFFICULTY.level = int(values.enemy_difficulty)
	ENEMY_TUNING.move_multiplier = float(values.enemy_move_speed_multiplier)
	ENEMY_TUNING.animation_multiplier = float(values.enemy_animation_multiplier)
	if tree != null:
		ENEMY_TUNING.drive_live_enemies(tree)
	var occlusion := scene.get_node_or_null("OcclusionEffects") if scene != null else null
	if occlusion != null:
		occlusion.call("set_mode", int(values.occlusion_mode))
