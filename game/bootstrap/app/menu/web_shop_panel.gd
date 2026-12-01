extends PanelContainer
## Web arena shop on the right of the main menu (layout of Vadim's mockup): loadout strip, ammo packs,
## supplies and weapons to buy or rent, each in a framed card. Rules live in web_shop.gd; the profile is saved by web_wallet.gd.

const SHOP := preload("res://game/bootstrap/app/web_shop.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const ARENA := preload("res://game/bootstrap/app/web_arena.gd")
const STYLE := preload("res://game/bootstrap/app/menu/menu_style.gd")
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")
const CAMPAIGN := preload("res://game/bootstrap/app/campaign_config.gd")
const PLATFORM := preload("res://game/infrastructure/platform/public/platform.gd")
const WEB_TOPUP := preload("res://game/bootstrap/app/menu/web_topup_panel.gd")
const LOADOUT_ORDER: Array[String] = ["pistol", "uzi", "shotgun", "m16", "ak", "sniper", "minigun", "launcher"]
const AMMO_ORDER: Array[String] = ["pistol", "uzi", "shotgun", "rifle", "sniper", "minigun", "grenade"]
const SUPPLY_ORDER: Array[String] = ["health", "antidote", "armor", "dna"]
const WEAPON_ORDER: Array[String] = ["uzi", "shotgun", "m16", "ak", "sniper", "minigun", "launcher"]
const RED := Color("c8232c")
## Narrowest card that still fits a buy button and the free-ad button one above the other.
const CARD_WIDTH := 150.0
const GAP := 8
## Space kept clear on the right of the cards for the scrollbar, so it never covers them.
const SCROLLBAR_GAP := 16
## The ad icon is drawn twice its old size (about 13 px wide) in its button.
const AD_ICON_WIDTH := 26
## The coin that stands in for the word "buy" on a purchase button.
const COIN_ICON_WIDTH := 18
## Card rows keep the same height whatever the card holds: two lines for the title, two for the info text.
const TITLE_HEIGHT := 34.0
const INFO_HEIGHT := 30.0
## Every card's button zone is two fixed-height places pinned to the card's bottom, so buttons line up in each row.
const BUTTON_HEIGHT := 36.0
## A rentable weapon shows its rent button instead of the buy button every other period.
const RENT_PERIOD := 20.0
## Width of the right-hand column holding the slot number, the same in every loadout cell.
const SLOT_NUMBER_WIDTH := 28.0

var menu: Control
var coins_label: Label
var body: VBoxContainer
var _pending_ad: Callable
var _built_width := -1.0
var _picked := "" ## weapon whose slot buttons are showing
var _slot_row: Control ## the 1-3 strip; hidden unless a weapon is picked
var _rent_phase := false ## true while rentable weapons show rent instead of buy
var _swap_buttons: Array[Array] = [] ## [buy button, rent button] of each rentable weapon card
var _rewarded := false ## the platform allows rewarded video; itch forbids it, so its shop has no ad buttons
var _payments := false ## the platform sells coins; a coin shortage then opens the top-up HUD
var _topup: Control


func setup(owner_menu: Control) -> void:
	menu = owner_menu
	name = "WebShop"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.9)
	style.border_color = Color(0.64, 0.64, 0.61, 0.32)
	style.set_border_width_all(1)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	# The coin balance stays above the scrolling part.
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var coins_row := HBoxContainer.new()
	coins_row.add_theme_constant_override("separation", 8)
	column.add_child(coins_row)
	coins_row.add_child(ICONS.icon("coin", Vector2(24, 24)))
	coins_label = STYLE.label("", 18)
	coins_label.name = "ShopCoins"
	coins_row.add_child(coins_label)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", SCROLLBAR_GAP)
	scroll.add_child(margin)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	margin.add_child(body)
	resized.connect(_on_resized)
	var rent_timer := Timer.new()
	rent_timer.wait_time = RENT_PERIOD
	rent_timer.timeout.connect(_toggle_rent)
	add_child(rent_timer)
	rent_timer.start()
	WALLET.grant_debug_coins()
	var campaign := CAMPAIGN.new()
	campaign.load_file()
	_rewarded = campaign.shows_rewarded_ads(PLATFORM.detect_id())
	_payments = campaign.has_payments(PLATFORM.detect_id())
	_topup = WEB_TOPUP.new()
	add_child(_topup)
	_topup.setup(owner_menu)
	_topup.changed.connect(rebuild)
	rebuild()


## Card columns depend on the width, so the shop is laid out again when the width changes.
func _on_resized() -> void:
	if body != null and absf(size.x - _built_width) >= CARD_WIDTH / 2.0:
		call_deferred("rebuild")


## Any click outside the slot strip ends the pick without changing anything. The strip's own buttons are
## left alone, and the strip is only hidden here, never rebuilt, so the click that was pressed still lands.
func _input(event: InputEvent) -> void:
	if _picked.is_empty() or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	if is_instance_valid(_slot_row) and _slot_row.is_visible_in_tree() and _slot_row.get_global_rect().has_point(event.global_position):
		return
	_picked = ""
	if is_instance_valid(_slot_row):
		_slot_row.visible = false


func rebuild() -> void:
	_built_width = size.x
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var profile := WALLET.profile()
	coins_label.text = str(profile["coins"]) # the coin icon next to it says what it is
	_swap_buttons.clear()
	body.add_child(_heading("shopLoadout"))
	body.add_child(_loadout(profile))
	body.add_child(_heading("shopAmmo"))
	var ammo := _grid(7)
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


## Every weapon in one grid. A held weapon is clicked to show buttons 1-3 above the grid; its number is its run slot.
func _loadout(profile: Dictionary) -> Control:
	var column := VBoxContainer.new()
	_slot_row = _slot_picker(profile)
	column.add_child(_slot_row)
	var row := _grid(7)
	column.add_child(row)
	for id: String in LOADOUT_ORDER:
		row.add_child(_loadout_cell(profile, id))
	return column


func _loadout_cell(profile: Dictionary, id: String) -> Button:
	var held := SHOP.held(profile, id)
	var slot: int = profile["slots"].find(id)
	var cell := STYLE.button("", _pick.bind(id), not held)
	cell.icon = ICONS.texture(id)
	cell.expand_icon = true
	cell.alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.custom_minimum_size = Vector2(0, 44)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.clip_text = true
	# The number is its own label in a fixed column on the right, so it sits on one vertical line in every cell.
	var number := STYLE.label("%d" % (slot + 1) if slot >= 0 else "", 11)
	number.name = "SlotNumber"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.set_anchors_preset(Control.PRESET_FULL_RECT)
	number.anchor_left = 1.0
	number.offset_left = -SLOT_NUMBER_WIDTH
	number.offset_right = -8.0
	cell.add_child(number)
	cell.modulate = Color.WHITE if held else Color(1, 1, 1, 0.3)
	return cell


## Buttons 1-3 for the picked weapon; the slot it sits in is in brackets. Hidden when no weapon is picked.
func _slot_picker(profile: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.visible = SHOP.held(profile, _picked)
	var current: int = profile["slots"].find(_picked)
	for index in 3:
		var label := "%d" % (index + 1)
		row.add_child(_button("[%s]" % label if index == current else label, _assign.bind(profile, index, _picked), true))
	return row


func _pick(id: String) -> void:
	menu.play_click()
	_picked = id
	rebuild()


## Puts the picked weapon in a slot and closes the strip. Choosing the slot it is already in counts too.
func _assign(profile: Dictionary, slot: int, id: String) -> String:
	_picked = ""
	var problem := SHOP.assign_slot(profile, slot, id)
	if problem.is_empty():
		var scene := get_tree().current_scene
		if scene != null:
			ARENA.sync_slots(scene)
	return problem


## One framed card in `grid`; returns the column the card's buttons go into. Every card has the stock count in
## the same top-right box (`count` 0 or more; "-" for none, empty for a card without stock).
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
	title_label.custom_minimum_size.y = TITLE_HEIGHT
	head.add_child(title_label)
	var owned := STYLE.label("" if count < 0 else ("-" if count == 0 else str(count)), 12)
	owned.name = "Owned"
	owned.custom_minimum_size.x = 28.0
	owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	owned.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	owned.add_theme_color_override("font_color", STYLE.MUTED)
	head.add_child(owned)
	if ICONS.texture(icon_id) != null:
		column.add_child(ICONS.icon(icon_id, Vector2(0, 48)))
	var info := STYLE.label(detail, 11)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.y = INFO_HEIGHT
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
	var ad: Control = _ad_button(SHOP.claim_ammo_ad.bind(profile, pack)) if bool(offer["ad"]) and _rewarded else null
	_offer_buttons(column, _coin_button(int(offer["price"]), SHOP.buy_ammo.bind(profile, pack)), ad)


func _supply_card(grid: GridContainer, profile: Dictionary, id: String) -> void:
	var offer: Dictionary = SHOP.SUPPLIES[id]
	var column := _card(grid, menu.text("shopItem_" + id), menu.text("shopDesc_" + id), id, int(profile["supplies"].get(id, 0)))
	var ad: Control = _ad_button(SHOP.claim_supply_ad.bind(profile, id)) if bool(offer["ad"]) and _rewarded else null
	_offer_buttons(column, _coin_button(int(offer["price"]), SHOP.buy_supply.bind(profile, id)), ad)


func _weapon_card(grid: GridContainer, profile: Dictionary, id: String) -> void:
	var offer: Dictionary = SHOP.WEAPONS[id]
	var column := _card(grid, menu.text("shopItem_" + id), "", id)
	if id in profile["owned"]:
		column.add_child(STYLE.label("✓ " + menu.text("shopOwned"), 12))
		return
	var first: Control = _coin_button(int(offer["price"]), SHOP.buy_weapon.bind(profile, id))
	var second: Control = null
	if id in profile["rented"]:
		second = STYLE.label(menu.text("shopRented"), 12)
	elif bool(offer["rent_ad"]) and _rewarded:
		second = _ad_button(SHOP.rent_weapon.bind(profile, id, true))
	if int(offer["rent"]) > 0 and id not in profile["rented"]:
		# Rent takes the buy button's place now and then: both stacked in one place, one visible.
		var rent := _coin_button(int(offer["rent"]), SHOP.rent_weapon.bind(profile, id), menu.text("shopRent"))
		var swap := Control.new()
		swap.add_child(first)
		swap.add_child(rent)
		first.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_swap_buttons.append([first, rent])
		first = swap
	_offer_buttons(column, first, second)
	_apply_rent_phase()


## The card's button zone: two equal places side by side at the bottom, the purchase on the left, the second
## offer (ad) on the right. Without a second offer the purchase button fills the card's width; the height is
## fixed, so every button of a grid row is at the same height.
func _offer_buttons(column: Control, first: Control, second: Control) -> void:
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(filler)
	var stack := HBoxContainer.new() # both offers on one line, each in its own half of the card
	stack.add_theme_constant_override("separation", 4)
	column.add_child(stack)
	stack.add_child(_place(first))
	if second != null: # with no second offer the purchase button takes the whole card width
		stack.add_child(_place(second))


## A fixed-height place; the control (or nothing) fills it.
func _place(content: Control) -> Control:
	var place := Control.new()
	place.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if content != null:
		place.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return place


## A purchase price is the coin icon in front of the number; `suffix` (the rent button's caption) goes after it.
func _coin_button(price: int, buy: Callable, suffix := "") -> Button:
	var button := _button("", buy, price > 0)
	_icon_caption(button, "coin", COIN_ICON_WIDTH, str(price), suffix)
	return button


## The icon and the caption as one group in the middle of the button (a Button's own icon cannot be centred
## beside its text). The caption is kept in the "caption" meta for lookups.
func _icon_caption(button: Button, icon_id: String, icon_width: int, caption: String, sub := "") -> void:
	button.set_meta("caption", caption + (" " + sub if not sub.is_empty() else ""))
	var group := HBoxContainer.new()
	group.alignment = BoxContainer.ALIGNMENT_CENTER
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_theme_constant_override("separation", 6)
	var texture := ICONS.texture(icon_id)
	var icon := TextureRect.new()
	icon.texture = texture
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(icon_width, icon_width * texture.get_height() / float(texture.get_width()))
	group.add_child(icon)
	var label := STYLE.label(caption.to_upper(), 11)
	label.add_theme_color_override("font_color", Color.WHITE if icon_id == "ad" else STYLE.INK)
	group.add_child(label)
	var content: Control = group
	if not sub.is_empty():
		# The rent button: coin and price on the first line, the caption under them.
		var lines := VBoxContainer.new()
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_theme_constant_override("separation", 0)
		lines.add_child(group)
		var note := STYLE.label(sub.to_upper(), 9)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_color_override("font_color", STYLE.MUTED)
		lines.add_child(note)
		content = lines
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Buy and rent share one place on a rentable weapon's card; the rotation shows one of them.
func _toggle_rent() -> void:
	_rent_phase = not _rent_phase
	_apply_rent_phase()


func _apply_rent_phase() -> void:
	for pair in _swap_buttons:
		if is_instance_valid(pair[0]) and is_instance_valid(pair[1]):
			pair[0].visible = not _rent_phase
			pair[1].visible = _rent_phase


func _button(label: String, action: Callable, enabled: bool) -> Button:
	var button := STYLE.button(label, _run.bind(action), not enabled)
	_fit(button)
	return button


## The free-ad button: the atlas ad icon with the word "FREE" (shopAd). Red-framed, so it stands out from the coin purchase.
func _ad_button(grant: Callable) -> Button:
	var button := STYLE.button("", _watch_ad.bind(grant), false)
	_fit(button)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, _ad_box(state == "pressed"))
	_icon_caption(button, "ad", AD_ICON_WIDTH, menu.text("shopAd"))
	return button


func _ad_box(strong: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(RED, 0.55 if strong else 0.35)
	style.border_color = RED
	style.set_border_width_all(1)
	style.set_content_margin_all(4)
	return style


func _fit(button: Button) -> void:
	button.custom_minimum_size = Vector2(0, 30)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 11)
	STYLE.compact(button) # same height for every button, with or without an icon
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state: String in ["normal", "disabled", "hover", "focus", "pressed"]:
		var box := button.get_theme_stylebox(state)
		box.content_margin_left = 6 # equal margins, so the icon and price sit in the button's middle
		box.content_margin_right = 6


## Runs a shop action; a refusal (too few coins, stock full) changes nothing and the panel just redraws.
func _run(action: Callable) -> void:
	menu.play_click()
	var problem: String = action.call()
	if problem.is_empty():
		WALLET.mark_dirty()
		_sync_run()
	elif problem == "coins" and _payments:
		_topup.show()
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
	platform.call("show_rewarded")


func _ad_done(shown: bool) -> void:
	if shown and _pending_ad.is_valid() and _pending_ad.call().is_empty():
		WALLET.mark_dirty()
		_sync_run()
	_pending_ad = Callable()
	rebuild()
