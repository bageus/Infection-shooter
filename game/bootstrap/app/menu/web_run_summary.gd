extends PanelContainer
## Arena run summary on the right of the victory and defeat menu: waves held, kills, coins earned,
## kills by enemy kind, melee and ability kills. The numbers come from web_rewards.gd.

const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const KINDS: Array[String] = ["hunger", "revenant", "brute", "titan", "colossus", "horde"]
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")
const GOLD := Color("dcae4a")
## Kinds killed are written under the total, indented like a paragraph.
const KIND_INDENT := 24
## The earned coins are drawn 30% bigger than the 20 px rows (icon 24 px, number 20 px before).
const COINS_FONT := 26
const COINS_ICON := 31.0


## `summary`: {"waves": int, "kills": int, "earned": int, "by_kind": {kind: count}, "melee": int, "skill": int}.
func setup(menu: Control, summary: Dictionary) -> void:
	name = "WebRunSummary"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.9)
	style.border_color = Color(0.64, 0.64, 0.61, 0.32)
	style.set_border_width_all(1)
	style.set_content_margin_all(18)
	add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	if summary.has("tutorial"):
		var kills := STYLE.label(menu.text("tutStatsTitle"), 26, true)
		kills.add_theme_color_override("font_color", GOLD)
		body.add_child(kills)
		body.add_child(_row(menu.text("summaryKills"), summary["kills"], 20))
		return
	var title := STYLE.label(menu.text("summaryWaves").replace("%d", str(summary["waves"])), 26, true)
	title.add_theme_color_override("font_color", GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	body.add_child(HSeparator.new())
	body.add_child(_coins(int(summary["earned"])))
	body.add_child(_row(menu.text("summaryKills"), summary["kills"], 20))
	for kind in KINDS:
		var count := int(summary["by_kind"].get(kind, 0))
		if count > 0:
			var indented := MarginContainer.new()
			indented.add_theme_constant_override("margin_left", KIND_INDENT)
			indented.add_child(_row(menu.text("tutEnemy%sTitle" % kind.capitalize()), count, 16))
			body.add_child(indented)
	body.add_child(HSeparator.new())
	body.add_child(_row(menu.text("summaryMelee"), summary["melee"], 16))
	body.add_child(_row(menu.text("summarySkill"), summary["skill"], 16))


## Puts the panel in the middle of `area` (the right part of the screen), once it has its final size.
func center_in(area: Rect2) -> void:
	position = area.position + (area.size - size) / 2.0


## The coin icon and the number, centred, with no caption.
func _coins(value: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Coins"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(ICONS.icon("coin", Vector2(COINS_ICON, COINS_ICON)))
	var number := STYLE.label(str(value), COINS_FONT, true)
	number.add_theme_color_override("font_color", GOLD)
	row.add_child(number)
	return row


func _row(caption: String, value: int, font_size: int, color: Color = STYLE.INK) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := STYLE.label(caption, font_size)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_color_override("font_color", STYLE.MUTED if color == STYLE.INK else color)
	var number := STYLE.label(str(value), font_size, true)
	number.add_theme_color_override("font_color", color)
	row.add_child(name_label)
	row.add_child(number)
	return row
