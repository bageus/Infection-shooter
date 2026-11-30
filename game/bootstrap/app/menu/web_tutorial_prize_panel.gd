extends PanelContainer
## Tutorial prize on the victory menu: one prize at a time, centred. The player presses "Claim" to take each one;
## the next one then shows. Rows come from web_tutorial_prize.gd and are removed from the menu as they are claimed.

const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")
const PRIZE := preload("res://game/bootstrap/app/web_tutorial_prize.gd")
const GOLD := Color("dcae4a")

var _menu: Control
var _rows: Array = []
var _body: VBoxContainer


## `rows`: [{"icon": atlas id, "label": translation key, "count": int}]; the menu keeps its list in sync.
func setup(menu: Control, rows: Array) -> void:
	name = "WebTutorialPrize"
	_menu = menu
	_rows = rows.duplicate()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.94)
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.set_content_margin_all(24)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(360, 0)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	_body.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_body)
	_show_current()


## Keeps the card in the middle of the menu as its size changes.
func _center() -> void:
	if is_inside_tree():
		reset_size()
		position = (get_parent_area_size() - size) * 0.5


func _show_current() -> void:
	for child in _body.get_children():
		child.queue_free()
	if _rows.is_empty():
		_menu.call("refresh") # the menu shows the run's stats once the prizes are taken
		return
	var row: Dictionary = _rows[0]
	var title := STYLE.label(_menu.text("tutPrizeTitle"), 26, true)
	title.add_theme_color_override("font_color", GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(title)
	var hint := STYLE.label(_menu.text("tutPrizeOnce"), 15)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(hint)
	var icon := ICONS.icon(str(row["icon"]), Vector2(140, 140))
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(icon)
	var caption: String = _menu.text(str(row["label"]))
	if str(row["icon"]).begins_with("ammo_"):
		caption = _menu.text("tutPrizeAmmo").replace("%s", caption)
	var name_label := STYLE.label(caption, 22, true)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(name_label)
	var amount := STYLE.label("+%d" % int(row["count"]), 30, true)
	amount.add_theme_color_override("font_color", GOLD)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(amount)
	_body.add_child(STYLE.button(_menu.text("tutPrizeClaim"), _claim))
	_center.call_deferred()


func _claim() -> void:
	var row: Dictionary = _rows.pop_front()
	PRIZE.claim(row)
	_menu.set("prize", _rows.duplicate())
	_show_current()
