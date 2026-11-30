extends Control

const SETTINGS := preload("res://game/bootstrap/app/menu/settings_tabs.gd")
var settings: RefCounted
var settings_tab := 0

const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const DEBUG_MAP_PICKER := preload("res://game/bootstrap/app/menu/debug_map_picker.gd")
const CHECKPOINT := preload("res://game/bootstrap/app/checkpoint_progress.gd")
const MARK := preload("res://assets/interface/branding/vectrion_mark.svg")
var view
var kind := ""
var layout: VBoxContainer
var panel: PanelContainer
var _fixed_actions: VBoxContainer
var _focus_return: Control


func setup(owner_view: Control, dialog_kind: String) -> void:
	view = owner_view
	kind = dialog_kind
	_focus_return = get_viewport().gui_get_focus_owner()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color("080b0fd9")
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("151a1cf5")
	style.border_color = Color("646760")
	style.set_border_width_all(1)
	style.set_content_margin_all(30)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -350 if kind == "settings" else -290
	panel.offset_right = 350 if kind == "settings" else 290
	panel.offset_top = -310
	panel.offset_bottom = 310
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if kind == "settings":
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if kind == "about" or kind == "about_us":
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 16)
		panel.add_child(body)
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(scroll)
		_fixed_actions = VBoxContainer.new()
		body.add_child(_fixed_actions)
		resized.connect(_fit_about_panel)
		_fit_about_panel()
	else:
		panel.add_child(scroll)
	layout = VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 12)
	scroll.add_child(layout)
	_build()
	call_deferred("_focus_first")


func _build() -> void:
	match kind:
		"settings":
			_settings()
		"about":
			var logo := TextureRect.new()
			logo.texture = MARK
			logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			logo.custom_minimum_size = Vector2(70, 70)
			layout.add_child(logo)
			_heading("VECTRION", false)
			(layout.get_child(layout.get_child_count() - 1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_copy("corporation")
			(layout.get_child(layout.get_child_count() - 1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			for index in range(1, 7):
				_heading("corpChapter" + str(index))
				_copy("corpHistory" + str(index))
			_back_button()
		"about_us":
			_heading("aboutUs")
			_copy("developer")
			_copy("creditsModels")
			_copy("creditsFont")
			_copy("creditsAudio")
			_audio_credits()
			_social_links()
			_back_button()
		"briefing":
			_heading("new")
			if not CHECKPOINT.passed_map().is_empty():
				_copy("newWarning")
			_button("deploy", view.dispatch.bind("start"))
			_button("back", view.close_dialog)
		"load_map":
			_heading("loadMap")
			DEBUG_MAP_PICKER.build(view, layout)
		_:
			var prefix: String = {"quit": "exit", "main": "leave", "restart": "retry"}[kind]
			_heading(prefix + "Title")
			_copy("leaveCopyWeb" if kind == "main" and view.shop_enabled else prefix + "Copy")
			_button("confirm", view.dispatch.bind(kind))
			_button("cancel", view.close_dialog)


func _social_links() -> void:
	for entry in [["x.com/Infection_sh0tr", "https://x.com/Infection_sh0tr"],
			["instagram.com/infection.shooter", "https://www.instagram.com/infection.shooter/"],
			["tiktok.com/@infection.shooter", "https://www.tiktok.com/@infection.shooter"]]:
		var link := LinkButton.new()
		link.text = entry[0]
		link.uri = entry[1]
		layout.add_child(link)


func _back_button() -> void:
	_button("back", view.close_dialog).reparent(_fixed_actions)


# Attribution for CC-BY / CC-BY-SA sources; CREDITS.md itself is not exported.
func _audio_credits() -> void:
	var file := FileAccess.open("res://assets/interface/credits.json", FileAccess.READ)
	var data: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	if not data is Dictionary:
		return
	for entry: Array in data.get("audio", []):
		var line := STYLE.label("%s, %s\n%s" % [entry[0], entry[1], entry[2]], roundi(11 * view.preferences.values.text_scale))
		line.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		line.add_theme_color_override("font_color", STYLE.MUTED)
		layout.add_child(line)


func _heading(key: String, translated: bool = true) -> void:
	var title := STYLE.label((view.text(key) if translated else key).to_upper(), 30, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(title)


func _copy(key: String, prefix: String = "") -> void:
	var label := STYLE.label(prefix + view.text(key), roundi(14 * view.preferences.values.text_scale))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", STYLE.MUTED)
	layout.add_child(label)


func _button(key: String, callback: Callable) -> Button:
	var result := STYLE.button(view.text(key), callback)
	if kind != "settings":
		result.mouse_entered.connect(view.play_hover.bind(result))
	layout.add_child(result)
	return result


func _settings() -> void:
	_heading("settings")
	settings = SETTINGS.new()
	settings.setup(self, settings_tab)
	_button("defaults", _defaults)
	_button("done", view.close_dialog)


func consume_binding_input(event: InputEvent) -> bool:
	return settings != null and settings.controls.consume(event)


func _slider(label_key: String, setting_key: String, minimum: float, maximum: float, step_size: float, value_format: String = "") -> void:
	var slider := HSlider.new()
	slider.name = setting_key.to_pascal_case()
	slider.custom_minimum_size.x = 160
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step_size
	slider.value = view.preferences.values[setting_key]
	# While the handle is dragged only the live effect (volume, brightness) follows; the file is
	# written and the menu rebuilt once on release. Keyboard steps have no drag and commit at once.
	var dragging := [false]
	slider.drag_started.connect(func() -> void: dragging[0] = true)
	slider.drag_ended.connect(func(_changed: bool) -> void:
		dragging[0] = false
		_commit())
	slider.value_changed.connect(func(value: float) -> void:
		view.preferences.values[setting_key] = value
		view.preferences.apply_to_game(view.get_tree())
		if not dragging[0]:
			_commit())
	if value_format.is_empty():
		_row(label_key, slider)
	else:
		var box := HBoxContainer.new()
		box.add_child(slider)
		var value_label := STYLE.label(value_format % slider.value, 13)
		value_label.name = slider.name + "Value"
		value_label.custom_minimum_size.x = 62
		box.add_child(value_label)
		slider.value_changed.connect(func(value: float) -> void: value_label.text = value_format % value)
		_row(label_key, box)


func _row(key: String, widget: Control) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	var label := STYLE.label(view.text(key), 13)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if kind != "settings":
		widget.mouse_entered.connect(view.play_hover.bind(widget))
	row.add_child(widget)
	layout.add_child(row)


func _change(key: String, value: Variant) -> void:
	view.preferences.values[key] = value
	_commit(key in ["window_mode", "resolution"])


## Saves the settings, applies them and redraws the screen.
func _commit(display_user_action: bool = false) -> void:
	view.preferences.apply_to_game(view.get_tree(), display_user_action)
	if view.preferences.save_settings() != OK:
		settings.notices.set_notice(settings_tab, view.text("storeUnavailable"))
	view.refresh()


func _language_changed(index: int) -> void:
	_change("language", "en" if index == 1 else "ru")
	_rebuild()


func _scale_changed(index: int) -> void:
	_change("text_scale", [1.0, 1.15, 1.3][index])
	_rebuild()


func _defaults() -> void:
	var blood := [view.preferences.values.blood_style, view.preferences.values.blood_level, view.preferences.values.blood_green]
	view.preferences.reset()
	if settings != null and settings.blood_locked():
		view.preferences.values.blood_style = blood[0]
		view.preferences.values.blood_level = blood[1]
		view.preferences.values.blood_green = blood[2]
	if view.preferences.save_settings() != OK:
		settings.notices.set_notice(settings_tab, view.text("storeUnavailable"))
	view.preferences.apply_to_game(view.get_tree())
	view.refresh()
	_rebuild()


func _rebuild() -> void:
	if settings != null:
		settings.notices.dispose()
	for child in layout.get_children():
		layout.remove_child(child)
		child.queue_free()
	_build()
	call_deferred("_focus_first")


func _focus_first() -> void:
	if not is_inside_tree():
		return
	var controls := _dialog_controls()
	if not controls.is_empty():
		controls[0].grab_focus()


func _fit_about_panel() -> void:
	var half := Vector2(minf(290, (size.x - 48) * 0.5), minf(310, (size.y - 48) * 0.5))
	panel.offset_left = -half.x
	panel.offset_right = half.x
	panel.offset_top = -half.y
	panel.offset_bottom = half.y


func _dialog_controls() -> Array[Control]:
	var controls := _controls(layout)
	if _fixed_actions != null:
		controls.append_array(_controls(_fixed_actions))
	return controls


func _controls(parent: Node) -> Array[Control]:
	var result: Array[Control] = []
	for child in parent.get_children():
		if child is Control and child.is_visible_in_tree() and child.focus_mode == Control.FOCUS_ALL:
			result.append(child)
		result.append_array(_controls(child))
	return result


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var controls := _dialog_controls()
	if controls.is_empty():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if event.keycode == KEY_TAB or (event.keycode in [KEY_UP, KEY_DOWN] and focused is Button and not focused is OptionButton):
		var reverse: bool = event.shift_pressed if event.keycode == KEY_TAB else event.keycode == KEY_UP
		var index := controls.find(focused)
		controls[posmod(index + (-1 if reverse else 1), controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
