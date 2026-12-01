extends PanelContainer
## "Not enough coins" HUD of the web shop: four coin packs paid in real money through the platform's payment terminal.
## Coins are granted only after the platform reports the purchase as paid.

signal changed ## coins were granted; the shop redraws

const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
## Product ids must match the products declared in the Playgama dashboard.
const PACKS: Array[Dictionary] = [
	{"product": "coins_2000", "coins": 2000, "usd": "$0.5"},
	{"product": "coins_5000", "coins": 5000, "usd": "$1"},
	{"product": "coins_15000", "coins": 15000, "usd": "$3"},
	{"product": "coins_28000", "coins": 28000, "usd": "$5"},
]

var menu: Control


## Coins granted for a product id; 0 for an unknown product, so nothing is granted.
static func coins_for(product: String) -> int:
	for pack in PACKS:
		if str(pack["product"]) == product:
			return int(pack["coins"])
	return 0


func setup(owner_menu: Control) -> void:
	menu = owner_menu
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.97)
	style.border_color = Color(0.64, 0.64, 0.61, 0.32)
	style.set_border_width_all(1)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	column.add_child(STYLE.label(menu.text("topupTitle"), 18, true))
	var info := STYLE.label(menu.text("topupText"), 14)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(info)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	column.add_child(grid)
	for pack: Dictionary in PACKS:
		grid.add_child(_card(pack))
	column.add_child(STYLE.button(menu.text("topupClose"), _close))


func open() -> void:
	show()


func _card(pack: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(150, 0)
	var column := VBoxContainer.new()
	card.add_child(column)
	var amount := HBoxContainer.new()
	amount.add_child(ICONS.icon("coin", Vector2(22, 22)))
	amount.add_child(STYLE.label(str(pack["coins"]), 18))
	column.add_child(amount)
	column.add_child(STYLE.label(str(pack["usd"]), 16))
	column.add_child(STYLE.button(menu.text("topupBuy"), _buy.bind(pack)))
	return card


func _buy(pack: Dictionary) -> void:
	menu.play_click()
	var platform := get_tree().root.get_node_or_null("Platform")
	if platform == null:
		return
	var product := str(pack["product"])
	if not platform.is_connected("purchase_finished", _bought):
		platform.connect("purchase_finished", _bought, CONNECT_ONE_SHOT)
	platform.call("buy", product)


func _bought(product: String, paid: bool) -> void:
	var platform := get_tree().root.get_node_or_null("Platform")
	if not paid:
		return # the terminal was closed or failed; nothing is granted and the HUD stays open
	var coins := coins_for(product)
	if coins <= 0:
		return
	WALLET.add_coins(coins)
	WALLET.mark_dirty()
	if platform != null:
		platform.call("consume", product)
	hide()
	changed.emit()


func _close() -> void:
	menu.play_click()
	hide()
