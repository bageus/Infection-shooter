extends CanvasLayer
## Arena coin balance under the radar (a coin icon and the number) and the reward popups: a bonus shows
## in the middle of the screen, then flies to the balance, which counts up, swells, goes bold and flashes.

const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const INK := Color("e2dfd4")
const GOLD := Color("dcae4a")
const RIGHT := 20.0
## Below the radar (it ends 146.5 px from the top).
const TOP := 160.0
const ICON := 30.0
const HOLD := 1.1
const FLIGHT := 0.7
const OUTLINE := 5
const BOLD_OUTLINE := 11

var _label: Label
var _icon: Control
var _row: HBoxContainer
var _shown := 0.0
var _target := 0
## Coins already in the wallet whose popup has not reached the balance yet.
var _hidden := 0
var _total := 0
var _popups := 0
var _pulse: Tween


## The coin drawn in the HUD palette; the interface atlas has none.
class CoinIcon:
	extends Control

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		draw_circle(center, radius, Color("3a2c10"))
		draw_circle(center, radius * 0.88, GOLD)
		draw_arc(center, radius * 0.66, 0.0, TAU, 32, Color("8a6a22"), maxf(radius * 0.12, 1.0), true)
		draw_arc(center, radius * 0.7, PI * 1.1, PI * 1.6, 12, Color("fbe9ad"), maxf(radius * 0.14, 1.0), true)
		draw_rect(Rect2(center - Vector2(radius * 0.09, radius * 0.38), Vector2(radius * 0.18, radius * 0.76)), Color("8a6a22"))


func _init() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS # popups finish even when the end screen pauses the game
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 8)
	_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_row.offset_right = -RIGHT
	_row.offset_top = TOP
	_icon = CoinIcon.new()
	_icon.custom_minimum_size = Vector2(ICON, ICON)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_icon)
	_label = _make_label(28, INK)
	_row.add_child(_label)
	_row.resized.connect(func() -> void: _row.pivot_offset = Vector2(_row.size.x, _row.size.y * 0.5))
	root.add_child(_row)
	set_process(false)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", STYLE.TITLE)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", OUTLINE)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	return label


## The wallet total; bonus coins whose popup is still on its way stay out of the shown number.
func sync(total: int) -> void:
	_total = total
	_retarget(0.0)


func start(total: int) -> void:
	_hidden = 0
	_total = total
	_target = total
	_shown = float(total)
	_label.text = str(total)


func _retarget(swell: float) -> void:
	var target := maxi(_total - _hidden, 0)
	if target > _target and swell <= 0.0:
		swell = 0.08
	_target = target
	set_process(true)
	if swell > 0.0:
		_swell(swell)


func _process(delta: float) -> void:
	var gap := float(_target) - _shown
	if absf(gap) < 0.01:
		_shown = float(_target)
		set_process(false)
	else:
		var step := maxf(25.0, absf(gap) * 3.0) * delta
		_shown = move_toward(_shown, float(_target), step)
	_label.text = str(roundi(_shown))


## The balance grows, thickens and flashes; `amount` is how much bigger it gets.
func _swell(amount: float) -> void:
	if _pulse != null:
		_pulse.kill()
	_pulse = create_tween().set_parallel(true)
	_pulse.tween_property(_row, "scale", Vector2.ONE * (1.0 + amount), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pulse.tween_property(_label, "theme_override_constants/outline_size", BOLD_OUTLINE, 0.12)
	_pulse.tween_property(_row, "modulate", Color(1.9, 1.7, 1.2), 0.12)
	_pulse.chain().set_parallel(true)
	_pulse.tween_property(_row, "scale", Vector2.ONE, 0.35)
	_pulse.tween_property(_label, "theme_override_constants/outline_size", OUTLINE, 0.35)
	_pulse.tween_property(_row, "modulate", Color.WHITE, 0.35)


## A bonus of `coins` pops up in the middle of the screen under `caption`, then flies to the balance.
func reward(coins: int, caption: String) -> void:
	_hidden += coins
	var view := get_viewport().get_visible_rect().size
	var popup := VBoxContainer.new()
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.alignment = BoxContainer.ALIGNMENT_CENTER
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 12)
	var coin := CoinIcon.new()
	coin.custom_minimum_size = Vector2(54, 54)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(coin)
	line.add_child(_make_label(58, GOLD))
	(line.get_child(1) as Label).text = "+%d" % coins
	popup.add_child(line)
	var title := _make_label(24, INK)
	title.text = caption.to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.add_child(title)
	get_child(0).add_child(popup)
	var size := popup.get_combined_minimum_size()
	popup.size = size
	popup.pivot_offset = size * 0.5
	var start := Vector2(view.x * 0.5 - size.x * 0.5, view.y * 0.34 + _popups * (size.y + 8.0))
	popup.position = start
	popup.scale = Vector2.ONE * 0.4
	popup.modulate.a = 0.0
	_popups += 1
	var goal := _icon.global_position + _icon.size * 0.5 - size * 0.5
	var tween := create_tween()
	tween.tween_property(popup, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(popup, "modulate:a", 1.0, 0.15)
	tween.tween_interval(HOLD)
	tween.tween_property(popup, "position", goal, FLIGHT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(popup, "scale", Vector2.ONE * 0.3, FLIGHT)
	tween.parallel().tween_property(popup, "modulate:a", 0.5, FLIGHT)
	tween.tween_callback(_arrived.bind(popup, coins))


func _arrived(popup: Control, coins: int) -> void:
	popup.queue_free()
	_popups = maxi(_popups - 1, 0)
	_hidden = maxi(_hidden - coins, 0)
	_retarget(0.3)
