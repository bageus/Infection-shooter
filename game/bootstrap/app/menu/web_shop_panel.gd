extends PanelContainer
## Web arena shop on the right of the main menu (layout of Vadim's mockup): loadout strip, ammo packs,
## supplies and weapons to buy or rent, each in a framed card. Rules live in web_shop.gd; the profile is saved by web_wallet.gd.

const SHOP := preload("res://game/bootstrap/app/web_shop.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const ARENA := preload("res://game/bootstrap/app/web_arena.gd")
const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")
const LOADOUT_ORDER: Array[String] = ["pistol", "uzi", "shotgun", "m16", "ak", "sniper", "minigun"]
const AMMO_ORDER: Array[String] = ["pistol", "uzi", "shotgun", "rifle", "sniper", "minigun"]
const SUPPLY_ORDER: Array[String] = ["health", "antidote", "armor", "dna"]
const WEAPON_ORDER: Array[String] = ["uzi", "shotgun", "m16", "ak", "sniper", "minigun"]
const RED := Color("c8232c")
## Narrowest card that still fits a buy button next to the free-ad button.
const CARD_WIDTH := 150.0
const GAP := 8

var menu: Control
var coins_label: Label
var body: VBoxContainer
var _pending_ad: Callable
var _built_width := -1.0
var _picked := "" ## weapon whose slot buttons are showing


func setup(owner_menu: Control) -> void:
	menu = owner_menu
	name = "WebShop"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.9)
	style.border_color = Color(0.64, 0.64, 0.61, 0.32)
	style.set_border_width_all(1)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	resized.connect(_on_resized)
	WALLET.grant_debug_coins()
	rebuild()


## Card columns depend on the width, so the shop is laid out again when the width changes.
func _on_resized() -> void:
	if body != null and absf(size.x - _built_width) >= CARD_WIDTH / 2.0:
		call_deferred("rebuild")


func rebuild() -> void:
	_built_width = size.x
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var profile := WALLET.profile()
	coins_label = STYLE.label(menu.text("shopCoins").replace("%d", str(profile["coins"])), 18)
	coins_label.name = "ShopCoins"
	body.add_child(coins_label)
	body.add_child(_heading("shopLoadout"))
	body.add_child(_loadout(profile))
	body.add_child(_heading("shopAmmo"))
	var ammo := _grid(6)
	body.add_child(ammo)
	for pack: String in AMMO_ORDER:
		_ammo_card(ammo, profile, pack)
	body.add_child(_heading("shopSupplies"))
	var supplies := _grid(4)
	body.add_child(supplies)
	for id: String in SUPPLY_ORDER:
		_supply_card(supplies, profile, id)
	body.add_child(_heading("shopWeapons"))
	var weapons := _grid(3)
	body.add_child(weapons)
	for id: String in WEAPON_ORDER:
		_weapon_card(weapons, profile, id)


func _heading(key: String) -> Label:
	var label := STYLE.label(menu.text(key).to_upper(), 16, true)
	label.add_theme_color_override("font_color", RED)
	return label


## A grid with as many columns as fit the width, at most `preferred`.
func _grid(preferred: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = clampi(int((size.x - 24.0) / CARD_WIDTH), 1, preferred)
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	return grid


## Every weapon in one row. A held weapon is clicked to show buttons 1-3 above the row; its number is its run slot.
func _loadout(profile: Dictionary) -> Control:
	var column := VBoxContainer.new()
	if SHOP.held(profile, _picked):
		column.add_child(_slot_picker(profile))
	var row := _grid(7)
	column.add_child(row)
	for id: String in LOADOUT_ORDER:
		row.add_child(_loadout_cell(profile, id))
	return column


func _loadout_cell(profile: Dictionary, id: String) -> Button:
	var held := SHOP.held(profile, id)
	var slot: int = profile["slots"].find(id)
	var cell := STYLE.button("%d" % (slot + 1) if slot >= 0 else "", _pick.bind(id), not held)
	cell.icon = ICONS.texture(id)
	cell.expand_icon = true
	cell.alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.custom_minimum_size = Vector2(0, 44)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.clip_text = true
	cell.add_theme_font_size_override("font_size", 11)
	cell.modulate = Color.WHITE if held else Color(1, 1, 1, 0.3)
	return cell


## Buttons 1-3 for the picked weapon; the slot it sits in is in brackets.
func _slot_picker(profile: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var current: int = profile["slots"].find(_picked)
	for index in 3:
		var label := "%d" % (index + 1)
		row.add_child(_button("[%s]" % label if index == current else label, SHOP.assign_slot.bind(profile, index, _picked), true))
	return row


func _pick(id: String) -> void:
	menu.play_click()
	_picked = id
	rebuild()


## One framed card in `grid`; returns the column the card's buttons go into. `count` (when 0 or more)
## shows the player's stock in the top corner, "-" for none.
func _card(grid: GridContainer, title: String, detail: String, icon_id: String, count := -1) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", _frame_style())
	grid.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	frame.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title_label := STYLE.label(title, 12, true)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	if count >= 0:
		var owned := STYLE.label("-" if count == 0 else str(count), 12)
		owned.name = "Owned"
		owned.add_theme_color_override("font_color", STYLE.MUTED)
		head.add_child(owned)
	if ICONS.texture(icon_id) != null:
		column.add_child(ICONS.icon(icon_id, Vector2(0, 48)))
	if not detail.is_empty():
		var info := STYLE.label(detail, 11)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_color_override("font_color", STYLE.MUTED)
		column.add_child(info)
	return column


func _frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.03)
	style.border_color = Color(0.64, 0.64, 0.61, 0.28)
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	return style


func _ammo_card(grid: GridContainer, profile: Dictionary, pack: String) -> void:
	var offer: Dictionary = SHOP.AMMO[pack]
	var column := _card(grid, menu.text("shopItem_" + pack), "+%d" % offer["amount"], "ammo_" + pack, int(profile["ammo"].get(pack, 0)))
	_offer_buttons(column, int(offer["price"]), bool(offer["ad"]), SHOP.buy_ammo.bind(profile, pack), SHOP.claim_ammo_ad.bind(profile, pack))


func _supply_card(grid: GridContainer, profile: Dictionary, id: String) -> void:
	var offer: Dictionary = SHOP.SUPPLIES[id]
	var column := _card(grid, menu.text("shopItem_" + id), menu.text("shopDesc_" + id), id, int(profile["supplies"].get(id, 0)))
	_offer_buttons(column, int(offer["price"]), bool(offer["ad"]), SHOP.buy_supply.bind(profile, id), SHOP.claim_supply_ad.bind(profile, id))


func _weapon_card(grid: GridContainer, profile: Dictionary, id: String) -> void:
	var offer: Dictionary = SHOP.WEAPONS[id]
	var column := _card(grid, menu.text("shopItem_" + id), "", id)
	if id in profile["owned"]:
		column.add_child(STYLE.label("✓ " + menu.text("shopOwned"), 12))
		return
	var row := HBoxContainer.new()
	column.add_child(row)
	row.add_child(_button(menu.text("shopBuy") + "  " + str(offer["price"]), SHOP.buy_weapon.bind(profile, id), int(offer["price"]) > 0))
	if id in profile["rented"]:
		row.add_child(STYLE.label(menu.text("shopRented"), 12))
	elif int(offer["rent"]) > 0:
		row.add_child(_button(menu.text("shopRent") + "  " + str(offer["rent"]), SHOP.rent_weapon.bind(profile, id), true))
	elif bool(offer["rent_ad"]):
		row.add_child(_ad_button(SHOP.rent_weapon.bind(profile, id, true)))


func _offer_buttons(column: Control, price: int, ad: bool, buy: Callable, claim: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	column.add_child(row)
	if price > 0:
		row.add_child(_button(menu.text("shopBuy") + "  " + str(price), buy, true))
	if ad:
		row.add_child(_ad_button(claim))


func _button(label: String, action: Callable, enabled: bool) -> Button:
	var button := STYLE.button(label, _run.bind(action), not enabled)
	_fit(button)
	return button


## The free-ad button: the atlas ad icon with the word "FREE" (shopAd).
func _ad_button(grant: Callable) -> Button:
	var button := STYLE.button(menu.text("shopAd"), _watch_ad.bind(grant), false)
	_fit(button)
	button.icon = ICONS.texture("ad")
	button.expand_icon = true
	return button


func _fit(button: Button) -> void:
	button.custom_minimum_size = Vector2(0, 30)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 11)


## Runs a shop action; a refusal (too few coins, stock full) changes nothing and the panel just redraws.
func _run(action: Callable) -> void:
	menu.play_click()
	if action.call().is_empty():
		WALLET.mark_dirty()
		_sync_run()
	rebuild()


## A purchase made in the pause menu reaches the live player at once, so the HUD shows it.
func _sync_run() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		ARENA.sync_stock(scene)


## The reward is granted only if the player saw the ad (the platform reports it).
func _watch_ad(grant: Callable) -> void:
	menu.play_click()
	var platform := get_tree().root.get_node_or_null("Platform")
	if platform == null:
		return
	_pending_ad = grant
	if not platform.is_connected("ad_finished", _ad_done):
		platform.connect("ad_finished", _ad_done, CONNECT_ONE_SHOT)
	platform.call("show_ad")


func _ad_done(shown: bool) -> void:
	if shown and _pending_ad.is_valid() and _pending_ad.call().is_empty():
		WALLET.mark_dirty()
		_sync_run()
	_pending_ad = Callable()
	rebuild()
