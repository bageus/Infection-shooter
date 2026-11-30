extends PanelContainer
## Tutorial prize on the victory menu: each item with its atlas icon and the amount given.
## The rows come from web_tutorial_prize.gd; they are shown once, on the first completion.

const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")
const GOLD := Color("dcae4a")


## `rows`: [{"icon": atlas id, "label": translation key, "count": int}].
func setup(menu: Control, rows: Array) -> void:
	name = "WebTutorialPrize"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.9)
	style.border_color = Color(0.64, 0.64, 0.61, 0.32)
	style.set_border_width_all(1)
	style.set_content_margin_all(18)
	add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	var title := STYLE.label(menu.text("tutPrizeTitle"), 26, true)
	title.add_theme_color_override("font_color", GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)
	body.add_child(STYLE.label(menu.text("tutPrizeOnce"), 15))
	body.add_child(HSeparator.new())
	for row: Dictionary in rows:
		var caption: String = menu.text(str(row["label"]))
		if str(row["icon"]).begins_with("ammo_"):
			caption = menu.text("tutPrizeAmmo").replace("%s", caption)
		body.add_child(_row(caption, str(row["icon"]), int(row["count"])))


func _row(caption: String, icon_id: String, count: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.add_child(ICONS.icon(icon_id, Vector2(44, 44)))
	var name_label := STYLE.label(caption, 18)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_color_override("font_color", STYLE.INK)
	line.add_child(name_label)
	var number := STYLE.label("+%d" % count, 20, true)
	number.add_theme_color_override("font_color", GOLD)
	line.add_child(number)
	return line
