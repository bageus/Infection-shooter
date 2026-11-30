extends CanvasLayer

const ICON_REGIONS := preload("res://game/presentation/prototype_hud/weapon_icon_regions.gd")
const PALETTE := preload("res://game/presentation/prototype_hud/hud_palette.gd")
const ICON_TINT := preload("res://game/presentation/prototype_hud/icon_tint.gdshader")
const TITLE_FONT := preload("res://assets/interface/fonts/title.ttf")
const BANNER_SIDE_MARGIN := 16.0
# Content margins (16 px on each side) plus the 1 px frame border on both sides.
const BANNER_CHROME_WIDTH := 34.0
const MUTATION_ALARM := preload("res://game/presentation/prototype_hud/mutation_alarm_pulse.gd")
const BAR_FEEDBACK := preload("res://game/presentation/prototype_hud/vital_bar_feedback.gd")
const POST_FX := preload("res://game/presentation/prototype_hud/post_fx.gd")
const VITALS_FX := preload("res://game/presentation/prototype_hud/vitals_screen_fx.gd")
const CONTROL_LOSS_OVERLAY := preload("res://game/presentation/prototype_hud/control_loss_overlay.gd")
const MUTATION_VEIL := preload("res://game/presentation/prototype_hud/mutation_veil.gd")
const SFX := preload("res://game/core/audio/public/sound_events.gd")
const UI_TRANSLATIONS := preload("res://game/core/localization/public/ui_translations.gd")
const GAS_MASK_ICON := preload("res://game/presentation/prototype_hud/gas_mask_icon.gd")
const ANTIDOTE_HINT := preload("res://game/presentation/prototype_hud/antidote_hint_frame.gd")
const CONTROL_NOTICE_TOP := 60.0
const ANTIDOTE_FLASH_SECONDS := 1.0
const ANTIDOTE_FLASH_BLINK := 0.25
const DNA_BLINK_COUNT := 3
const DNA_BLINK_STEP := 0.12
const CONTROL_LOSS_HINTS := 3
# Semantic cells: rifle, pistol, uzi, shotgun, syringe, launcher, key.
@export var weapon_icon_cells := PackedInt32Array([1, 2, 3, 5])
@export var antidote_icon_cell := 4
@export var key_icon_cell := 6

@export var player_path: NodePath

@onready var hp_bar: ProgressBar = $HealthPanel/HealthBar
@onready var hp_value: Label = $HealthPanel/HealthValue
@onready var mutation_bar: ProgressBar = $HealthPanel/MutationBar
@onready var mutation_value: Label = $HealthPanel/MutationValue
@onready var critical_marker: ColorRect = $HealthPanel/CriticalMarker
@onready var armor_bar: ProgressBar = $HealthPanel/ArmorBar
@onready var armor_value: Label = $HealthPanel/ArmorValue
@onready var antidote_panel: Panel = $AntidotePanel
@onready var antidote_count: Label = $AntidotePanel/AntidoteCount
@onready var gas_mask_panel: Panel = $GasMaskPanel
@onready var gas_mask_key: Button = $GasMaskPanel/KeyHint
@onready var gas_mask_cooldown: Label = $GasMaskPanel/Cooldown
@onready var weapon_name: Label = $WeaponPanel/WeaponName
@onready var magazine: Label = $WeaponPanel/Magazine
@onready var reserve: Label = $WeaponPanel/Reserve
@onready var reload_label: Label = $WeaponPanel/Reload
@onready var weapon_icon: TextureRect = $WeaponPanel/WeaponIcon
@onready var antidote_icon: TextureRect = $AntidotePanel/Symbol
@onready var slot_icons: Array[TextureRect] = [$WeaponPanel/Slot1/Icon, $WeaponPanel/Slot2/Icon, $WeaponPanel/Slot3/Icon]
@onready var fps_label: Label = $FPS
@onready var enemy_count_label: Label = $EnemyCount
@onready var slot_keys: Array[Button] = [$WeaponPanel/Slot1/KeyHint, $WeaponPanel/Slot2/KeyHint, $WeaponPanel/Slot3/KeyHint]
@onready var antidote_key: Button = $AntidotePanel/KeyHint
@onready var key_panel: Panel = $KeyPanel
@onready var key_icon: TextureRect = $KeyPanel/KeyIcon
@onready var health_caption: Label = $HealthPanel/HealthCaption
@onready var mutation_caption: Label = $HealthPanel/MutationCaption
@onready var key_caption: Label = $KeyPanel/KeyCaption
@onready var slot_frames: Array[Panel] = [$WeaponPanel/Slot1, $WeaponPanel/Slot2, $WeaponPanel/Slot3]

var player: Node
var infection: Node
var _perf_timer := 0.0
var _antidote_hint_remaining := 0.0
var _key_outline: StyleBoxFlat
var _key_filled: StyleBoxFlat
var _control_notice: PanelContainer
var _last_weapon_index := -1
var _weapon_icons: Array[Texture2D] = []
var _slot_weapon_indices := [-2, -2, -2] # -2 never matches a slot value, so the first refresh also clears empty slots.
var _vital_snapshot: Array = []
var _hp_flash: Tween
var _health_feedback: Control
var _mutation_feedback: Control
var _weapon_snapshot: Array = []

var _has_key := false
var _key_signature := ""
var _mutation_alarm: RefCounted
var _vitals_fx: Control
var _post_fx: CanvasLayer
var _objective: PanelContainer
var _tutorial_objective := ""
var _texts_locale := ""
var _scale_blink: Tween
var _veil: ColorRect
var _control_overlay: ColorRect
var _antidote_flash_remaining := 0.0
var _was_control_lost := false
var _control_losses := 0
var _antidote_hint: Control
var _gas_mask_icon: Control


func _ready() -> void:
	UI_TRANSLATIONS.ensure_registered()
	player = get_node(player_path)
	infection = player.get_node("InfectionRuntime")
	hp_bar.max_value = player.max_health
	mutation_bar.max_value = 100.0
	_mutation_alarm = MUTATION_ALARM.new(mutation_bar)
	_health_feedback = BAR_FEEDBACK.new()
	_health_feedback.configure(hp_bar, hp_value)
	_mutation_feedback = BAR_FEEDBACK.new()
	_mutation_feedback.configure(mutation_bar, mutation_value, critical_marker)
	_vitals_fx = VITALS_FX.new()
	_vitals_fx.name = "VitalsScreenFx"
	add_child(_vitals_fx)
	move_child(_vitals_fx, 0)
	_post_fx = POST_FX.new()
	_post_fx.name = "PostFx"
	add_child(_post_fx)
	_configure_icon_tints()
	_configure_icon_regions()
	_configure_key_buttons()
	_gas_mask_icon = GAS_MASK_ICON.new()
	_gas_mask_icon.name = "Icon"
	_gas_mask_icon.position = Vector2(26, 14)
	_gas_mask_icon.size = Vector2(42, 38)
	var gas_tint := ShaderMaterial.new() # greyed like the other HUD icons
	gas_tint.shader = ICON_TINT
	gas_tint.set_shader_parameter("tint", PALETTE.INK)
	_gas_mask_icon.material = gas_tint
	gas_mask_panel.add_child(_gas_mask_icon)
	gas_mask_key.pressed.connect(_on_gas_mask_key_pressed)
	weapon_name.hide()
	weapon_name.text = ""
	_veil = MUTATION_VEIL.new()
	_veil.name = "MutationVeil"
	add_child(_veil)
	move_child(_veil, 0)
	_control_overlay = CONTROL_LOSS_OVERLAY.new()
	_control_overlay.name = "ControlLossOverlay"
	add_child(_control_overlay)
	move_child(_control_overlay, 1)
	_control_notice = _make_banner("", PALETTE.WARNING)
	_control_notice.name = "ControlNotice"
	_control_notice.offset_top = CONTROL_NOTICE_TOP
	_control_notice.visible = false
	add_child(_control_notice)
	_build_objective()
	get_viewport().size_changed.connect(_fit_banners)
	_antidote_hint = ANTIDOTE_HINT.new()
	_antidote_hint.name = "AntidoteHint"
	add_child(_antidote_hint)
	_apply_texts()
	infection.connect("control_ampule_collected", _on_control_ampule_collected)


# Static HUD text follows the UI language; the dynamic labels refresh on their next update.
func _apply_texts() -> void:
	_texts_locale = TranslationServer.get_locale()
	(_control_notice.get_child(0) as Label).text = tr("controlLost")
	_set_objective_text()
	_fit_banners()
	health_caption.text = tr("hudHealth")
	mutation_caption.text = tr("hudMutation")
	key_caption.text = tr("hudKey")
	key_panel.tooltip_text = tr("hudEmergencyKeyTip")
	gas_mask_panel.tooltip_text = tr("hudGasMaskTip")
	_key_signature = ""
	_vital_snapshot = []
	_weapon_snapshot = []


# Key captions follow the live InputMap, so a rebinding in settings shows here on the next frame.
func _refresh_key_labels() -> void:
	var antidote := action_label("antidote")
	var weapons: Array[String] = []
	for index in slot_keys.size():
		weapons.append(action_label("weapon_%d" % (index + 1)))
	var signature := TranslationServer.get_locale() + "|" + antidote + "|" + "|".join(weapons)
	if signature == _key_signature:
		return
	_key_signature = signature
	antidote_key.text = antidote
	antidote_key.tooltip_text = tr("hudAntidoteTip") % antidote
	for index in slot_keys.size():
		slot_keys[index].text = weapons[index]
		slot_keys[index].tooltip_text = tr("hudSelectWeapon") % weapons[index]


static func action_label(action: String) -> String:
	var events := InputMap.action_get_events(action)
	if events.is_empty():
		return "?"
	var event: InputEvent = events[0]
	if event is InputEventMouseButton:
		return ["LMB", "RMB", "MMB"][clampi((event as InputEventMouseButton).button_index - 1, 0, 2)]
	if event is InputEventKey:
		var key := event as InputEventKey
		return OS.get_keycode_string(key.physical_keycode if key.physical_keycode else key.keycode)
	return event.as_text()


# Current goal, styled like the HUD frames: find the key first, then head for the fire exit.
func _build_objective() -> void:
	_objective = _make_banner("", PALETTE.INK)
	_objective.name = "Objective"
	add_child(_objective)


## A tutorial lesson may put its task in the objective banner until it clears the text.
func set_tutorial_objective(text: String) -> void:
	_tutorial_objective = text
	_set_objective_text()


func _set_objective_text() -> void:
	# The banner shows only the quest the map's quest list is playing; without one it is hidden.
	(_objective.get_child(0) as Label).text = _tutorial_objective
	_objective.visible = not _tutorial_objective.is_empty()
	_fit_banners()


# The banners are centred on the screen, so a single line wider than the screen would be cut at its edges.
# Long text wraps inside the largest width that still fits, and the viewport size is checked on every resize.
func _fit_banners() -> void:
	if _objective == null or _control_notice == null:
		return
	var room := get_viewport().get_visible_rect().size.x - 2.0 * BANNER_SIDE_MARGIN - BANNER_CHROME_WIDTH
	for banner in [_objective, _control_notice]:
		var label := (banner as PanelContainer).get_child(0) as Label
		var natural := TITLE_FONT.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = minf(natural, maxf(room, 0.0))


# Top-centre banner in the shared HUD frame; objective and control-loss notices use the same look.
func _make_banner(message: String, ink: Color) -> PanelContainer:
	var frame := StyleBoxFlat.new()
	frame.bg_color = PALETTE.PANEL
	frame.border_color = PALETTE.BORDER
	frame.set_border_width_all(1)
	frame.set_content_margin_all(0)
	frame.content_margin_left = 16.0
	frame.content_margin_right = 16.0
	frame.content_margin_top = 6.0
	frame.content_margin_bottom = 6.0
	frame.shadow_color = Color(0, 0, 0, 0.35)
	frame.shadow_size = 8
	var text := Label.new()
	text.text = message
	text.add_theme_font_override("font", TITLE_FONT)
	text.add_theme_font_size_override("font_size", 16)
	text.add_theme_color_override("font_color", ink)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner := PanelContainer.new()
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.offset_top = 16.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_theme_stylebox_override("panel", frame)
	banner.add_child(text)
	return banner


## Brings every run readout up to date now. The HUD's process step pauses with the tree, so the pause menu's
## changes (stock, weapon slots) call this to show at once.
func refresh_now() -> void:
	_update_vitals()
	_update_weapon()
	_update_key_buttons()
	_update_gas_mask()


func _process(delta: float) -> void:
	if TranslationServer.get_locale() != _texts_locale:
		_apply_texts()
	_control_notice.visible = bool(infection.call("is_control_lost"))
	if _control_notice.visible and not _was_control_lost:
		_on_control_lost()
	if _was_control_lost and not _control_notice.visible:
		_start_antidote_flash()
	_was_control_lost = _control_notice.visible
	_veil.call("update", delta, bool(infection.call("is_escalated")))
	_control_overlay.call("update", delta, float(infection.call("get_control_loss_remaining")))
	_antidote_flash_remaining = maxf(0.0, _antidote_flash_remaining - delta)
	_mutation_alarm.update(delta, _control_notice.visible)
	_vitals_fx.update(delta, float(infection.call("get_mutation")), float(infection.call("get_critical_threshold")), _control_notice.visible, float(player.health), float(player.max_health))
	_post_fx.update(delta, float(player.health), float(player.max_health))
	_update_vitals()
	_health_feedback.advance(delta)
	_mutation_feedback.advance(delta, MUTATION_ALARM.LOST_SCALE if _control_notice.visible else Vector2.ONE)
	_update_weapon()
	_antidote_hint_remaining = maxf(0.0, _antidote_hint_remaining - delta)
	_update_key_buttons()
	_refresh_key_labels()
	_update_gas_mask()
	_perf_timer += delta
	if _perf_timer >= 0.25:
		_perf_timer = 0.0
		fps_label.text = tr("hudFps") % Engine.get_frames_per_second()
		enemy_count_label.text = tr("hudEnemies") % get_tree().get_nodes_in_group("infected_alive").size()


## Settings: the FPS and enemy counters in the corner, each on or off.
func set_perf_counters_visible(show_fps: bool, show_enemies: bool) -> void:
	fps_label.visible = show_fps
	enemy_count_label.visible = show_enemies


func _configure_icon_regions() -> void:
	var texture := weapon_icon.texture
	if texture == null:
		return
	var icons := ICON_REGIONS.extract(texture)
	_weapon_icons.clear()
	for cell in weapon_icon_cells:
		_weapon_icons.append(icons[cell] if cell >= 0 and cell < icons.size() else null)
	if _weapon_icons.size() < 4 or _weapon_icons[3] == null:
		push_warning("Weapon atlas: launcher cell unavailable; check weapon_icon_cells reading order.")
	_weapon_icons.append_array([preload("res://assets/interface/icon/weapon_ak.png"), preload("res://assets/interface/icon/weapon_m4.png"), preload("res://assets/interface/icon/weapon_sniper.png"), preload("res://assets/interface/icon/weapon_minigun.png")])
	_refresh_slot_icons()
	if antidote_icon_cell >= 0 and antidote_icon_cell < icons.size():
		antidote_icon.texture = icons[antidote_icon_cell]
	if key_icon_cell >= 0 and key_icon_cell < icons.size():
		key_icon.texture = icons[key_icon_cell]


func _configure_icon_tints() -> void:
	for rect: TextureRect in [weapon_icon, antidote_icon, key_icon] + slot_icons:
		var material := ShaderMaterial.new()
		material.shader = ICON_TINT
		material.set_shader_parameter("tint", PALETTE.INK)
		rect.material = material
	_tint(key_icon, PALETTE.KEY_GOLD)


func _tint(rect: TextureRect, color: Color) -> void:
	(rect.material as ShaderMaterial).set_shader_parameter("tint", color)


func _refresh_slot_icons() -> void:
	for i in slot_icons.size():
		var weapon_index: int = player.get_weapon_in_slot(i)
		if _slot_weapon_indices[i] == weapon_index:
			continue
		_slot_weapon_indices[i] = weapon_index
		slot_icons[i].texture = _weapon_icons[weapon_index] if weapon_index >= 0 and weapon_index < _weapon_icons.size() else null


func _set_active_weapon_icon(index: int) -> void:
	if index < 0 or index >= slot_icons.size():
		weapon_icon.texture = null
		return
	weapon_icon.texture = slot_icons[index].texture


func _update_vitals() -> void:
	var mutation: float = infection.call("get_mutation")
	var critical: float = infection.call("get_critical_threshold")
	var has_key: bool = player.has_emergency_key()
	var snapshot: Array = [player.health, player.max_health, player.armor, player.max_armor, mutation, critical, player.antidotes, player.infinite_antidotes, has_key]
	if snapshot == _vital_snapshot:
		return
	var previous_health: float = float(_vital_snapshot[0]) if not _vital_snapshot.is_empty() else float(player.health)
	_vital_snapshot = snapshot
	if player.health - previous_health >= 3.0:
		_flash_health_bar()
	_health_feedback.set_value(float(player.health), float(player.max_health))
	_update_armor(float(player.armor), float(player.max_armor))
	# Floor, not round: 24.7 must not read as 25 while the skills at 25 are still locked out.
	_mutation_feedback.set_value(floorf(mutation), 100.0)
	_mutation_feedback.set_marker_fraction(critical / 100.0)
	antidote_count.text = "∞" if player.infinite_antidotes else ("MAX" if player.antidotes >= player.max_antidotes else str(player.antidotes))
	_update_key_cell(has_key)


# Armor is a thin strip stacked on the top edge of the health bar, shown only while armor is held.
func _update_armor(armor: float, max_armor: float) -> void:
	# The bar always mirrors the player's armor: the scene's default value would otherwise stick at 100 while hidden.
	armor_bar.max_value = max_armor
	armor_bar.value = armor
	armor_value.text = str(roundi(armor))
	var has_armor := armor > 0.0
	armor_bar.visible = has_armor
	armor_value.visible = has_armor


# A green pulse on the health bar marks a noticeable heal (medkit, kill heal).
func _flash_health_bar() -> void:
	if not is_inside_tree():
		return
	if _hp_flash != null:
		_hp_flash.kill()
	hp_bar.modulate = Color(0.75, 1.9, 0.9)
	_hp_flash = create_tween()
	_hp_flash.tween_property(hp_bar, "modulate", Color.WHITE, 0.6).set_ease(Tween.EASE_IN)


func _update_key_cell(has_key: bool) -> void:
	if has_key == _has_key:
		return
	_has_key = has_key
	key_panel.visible = has_key
	_set_objective_text()
	if has_key and is_inside_tree():
		# Brief flash so the newly filled cell is noticed in combat.
		key_panel.modulate = Color(1.8, 1.6, 1.1)
		create_tween().tween_property(key_panel, "modulate", Color.WHITE, 0.9)
		_objective.modulate = Color(1, 1, 1, 0)
		create_tween().tween_property(_objective, "modulate:a", 1.0, 0.4)


# Three quick dips of the mutation scale and its critical marker: the DNA moved it.
func _on_control_ampule_collected(_critical_threshold: float) -> void:
	if not is_inside_tree():
		return
	if _scale_blink != null:
		_scale_blink.kill()
	_scale_blink = create_tween().set_loops(DNA_BLINK_COUNT)
	_scale_blink.tween_property(mutation_bar, "self_modulate:a", 0.2, DNA_BLINK_STEP)
	_scale_blink.parallel().tween_property(critical_marker, "modulate:a", 0.2, DNA_BLINK_STEP)
	_scale_blink.tween_property(mutation_bar, "self_modulate:a", 1.0, DNA_BLINK_STEP)
	_scale_blink.parallel().tween_property(critical_marker, "modulate:a", 1.0, DNA_BLINK_STEP)


func _update_weapon() -> void:
	var weapon: Node = player.get_current_weapon()
	_refresh_slot_icons()
	var magazine_ammo: int = weapon.call("get_magazine_ammo")
	var reserve_ammo: int = weapon.call("get_reserve_ammo")
	var reloading: bool = weapon.call("is_reloading")
	var empty := magazine_ammo == 0
	var active: int = player.get_current_weapon_index()
	var snapshot: Array = [weapon, active, magazine_ammo, reserve_ammo, reloading, _slot_weapon_indices.duplicate()]
	if snapshot == _weapon_snapshot:
		return
	_weapon_snapshot = snapshot
	_set_active_weapon_icon(active)
	weapon_icon.tooltip_text = weapon.call("get_weapon_name").to_upper()

	magazine.text = str(magazine_ammo)
	reserve.text = tr("hudTotal") if bool(weapon.get("direct_reserve_feed")) else "/ %d" % reserve_ammo
	_update_reload_message(reloading, empty, reserve_ammo)
	_update_weapon_warning(empty)
	_update_weapon_slots(empty)


func _update_reload_message(reloading: bool, empty: bool, reserve_ammo: int) -> void:
	if reloading:
		reload_label.text = tr("hudReloading")
	elif empty and reserve_ammo > 0:
		reload_label.text = tr("hudReload")
	elif empty:
		reload_label.text = tr("hudNoAmmo")
	else:
		reload_label.text = ""


func _update_weapon_warning(empty: bool) -> void:
	var ink := PALETTE.WARNING if empty else PALETTE.INK
	weapon_name.add_theme_color_override("font_color", ink)
	magazine.add_theme_color_override("font_color", ink)
	reload_label.add_theme_color_override("font_color", PALETTE.WARNING if empty else PALETTE.MUTED)


var _slot_state := Vector2i(-99, -1)
var _key_states: Dictionary = {}


func _update_weapon_slots(empty: bool) -> void:
	var active_index: int = player.get_current_weapon_index()
	# Styles are rebuilt only when the active slot or empty state changes.
	var state := Vector2i(active_index, int(empty))
	if state == _slot_state:
		return
	_slot_state = state
	_tint(weapon_icon, PALETTE.WARNING if empty else PALETTE.INK)
	for i in slot_frames.size():
		var frame := slot_frames[i]
		var style := frame.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		var active := i == active_index
		# Active slot: lighter cell with the menus' red focus underline.
		style.set_border_width_all(1)
		style.border_width_bottom = 2 if active else 1
		style.border_color = (PALETTE.WARNING if empty else PALETTE.ACCENT) if active else PALETTE.BORDER_DIM
		style.bg_color = PALETTE.CELL_ACTIVE if active else PALETTE.CELL
		frame.add_theme_stylebox_override("panel", style)
		_tint(slot_icons[i], PALETTE.INK if active else PALETTE.FAINT)
	_last_weapon_index = active_index


func _configure_key_buttons() -> void:
	_key_outline = StyleBoxFlat.new()
	_key_outline.bg_color = Color.TRANSPARENT
	_key_outline.border_color = PALETTE.FAINT
	_key_outline.set_border_width_all(1)
	_key_outline.set_content_margin_all(0)
	_key_filled = _key_outline.duplicate() as StyleBoxFlat
	_key_filled.bg_color = PALETTE.ACCENT
	_key_filled.border_color = PALETTE.ACCENT
	for index in slot_keys.size():
		slot_keys[index].pressed.connect(_on_weapon_key_pressed.bind(index))
		slot_keys[index].focus_mode = Control.FOCUS_NONE
	antidote_key.pressed.connect(_on_antidote_key_pressed)
	antidote_key.focus_mode = Control.FOCUS_NONE
	_update_key_buttons()


func _on_weapon_key_pressed(index: int) -> void:
	if player.call("select_weapon_slot", index):
		_update_weapon()
	_update_key_buttons()


func _on_antidote_key_pressed() -> void:
	if player.call("use_antidote"):
		_antidote_hint_remaining = 0.18
		_update_vitals()
	_update_key_buttons()


# Screen rectangles the tutorial spotlights; the HUD keeps ownership of its own layout.
func tutorial_rect(kind: String) -> Rect2:
	match kind:
		"mutation":
			return mutation_bar.get_global_rect().merge(mutation_caption.get_global_rect()).merge(mutation_value.get_global_rect())
		"antidote":
			return antidote_panel.get_global_rect()
		"gas_mask":
			return gas_mask_panel.get_global_rect()
		"armor":
			return armor_bar.get_global_rect().merge(armor_value.get_global_rect())
		"weapons":
			return $WeaponPanel.get_global_rect()
	return Rect2()


func _on_gas_mask_key_pressed() -> void:
	infection.call("put_on_gas_mask")


# Worn mask: dark icon and a locked panel. The mask comes off after 60 s, then the 120 s cooldown runs.
func _update_gas_mask() -> void:
	var worn := bool(infection.call("is_gas_mask_worn"))
	var timer := float(infection.call("gas_mask_timer_remaining"))
	_gas_mask_icon.modulate = Color(1, 1, 1, 0.3) if worn else Color.WHITE
	gas_mask_cooldown.text = str(ceili(timer)) if timer > 0.0 else ""
	_set_key_state(gas_mask_key, worn, timer > 0.0 or bool(infection.call("is_control_lost")))


func _update_key_buttons() -> void:
	var blocked := bool(infection.call("is_control_lost")) or bool(infection.call("is_defeated"))
	var active: int = player.get_current_weapon_index()
	for index in slot_keys.size():
		_set_key_state(slot_keys[index], index == active, blocked)
	var flashing := _antidote_flash_remaining > 0.0 and fmod(_antidote_flash_remaining, ANTIDOTE_FLASH_BLINK * 2.0) > ANTIDOTE_FLASH_BLINK
	var using_antidote := flashing or _antidote_hint_remaining > 0.0 or Input.is_action_pressed("antidote") or antidote_key.is_pressed()
	_set_key_state(antidote_key, using_antidote, blocked or (player.antidotes <= 0 and not player.infinite_antidotes))


# The Nth loss of the run plays the antidote frame N times; later losses get no hint.
func _on_control_lost() -> void:
	_control_losses += 1
	if _control_losses > CONTROL_LOSS_HINTS or not _has_antidote():
		return
	_antidote_hint.call("play", antidote_panel.get_global_rect(), _control_losses)


func _has_antidote() -> bool:
	return player.antidotes > 0 or player.infinite_antidotes


# Control returned: a usable antidote blinks for a second with a soft cue.
func _start_antidote_flash() -> void:
	if not _has_antidote():
		return
	_antidote_flash_remaining = ANTIDOTE_FLASH_SECONDS
	SFX.play_ui(self, &"mutation_hover")


func _set_key_state(button: Button, selected: bool, blocked: bool) -> void:
	var key_state := int(selected) + 2 * int(blocked)
	if int(_key_states.get(button.get_instance_id(), -1)) == key_state:
		return
	_key_states[button.get_instance_id()] = key_state
	button.disabled = blocked
	var style := _key_filled if selected else _key_outline
	var ink := PALETTE.INK if selected else PALETTE.MUTED
	for state in ["normal", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, style)
	button.add_theme_stylebox_override("pressed", _key_filled)
	for state in ["font_color", "font_hover_color", "font_disabled_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_pressed_color", PALETTE.INK)


## Settings: grade, vignette, grain and the damage aberration flash.
func set_post_fx_enabled(enabled: bool) -> void:
	_post_fx.call("set_enabled", enabled)
