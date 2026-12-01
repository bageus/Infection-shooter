extends SceneTree
## Playgama store profile: rewarded ads and payments per platform, coin packs, and the Platform purchase and ad flows.

const CONFIG := preload("res://game/bootstrap/app/campaign_config.gd")
const TOPUP := preload("res://game/bootstrap/app/menu/web_topup_panel.gd")
const BASE := preload("res://game/infrastructure/platform/public/platform_adapter.gd")
const MOCK := preload("res://game/infrastructure/platform/public/mock_platform_adapter.gd")
const PLATFORM := preload("res://game/infrastructure/platform/public/platform.gd")
var failures := 0


## Pays every purchase after one poll, and records what was consumed.
class PaidAdapter extends BASE:
	var consumed: Array[String] = []
	var result := AD_CLOSED
	var _pending := false

	func supports_payments() -> bool:
		return true

	func request_purchase(_product_id: String) -> void:
		_pending = true

	func poll_purchase() -> String:
		if not _pending:
			return AD_FAILED
		_pending = false
		return result

	func consume_purchase(product_id: String) -> void:
		consumed.append(product_id)


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)


func _run() -> void:
	var config := CONFIG.new()
	config.load_file()
	_check(config.shows_ads("playgama") and config.shows_rewarded_ads("playgama") and config.has_payments("playgama"), "playgama shows rewarded ads and takes payments")
	_check(config.mode("playgama") == "endless" and config.levels("playgama") == config.levels("yandex"), "playgama has the yandex profile")
	_check(config.shows_rewarded_ads("yandex") and not config.has_payments("yandex"), "yandex keeps rewarded ads, no payments")
	_check(not config.shows_rewarded_ads("itch") and config.shows_ads("itch"), "itch has no rewarded ads (no shop ad buttons)")
	_check(config.mode("itch") == config.mode("yandex") and config.steam_promo_url("itch") == config.steam_promo_url("yandex"), "itch keeps the shared store profile")
	_check(TOPUP.coins_for("coins_2000") == 2000 and TOPUP.coins_for("coins_5000") == 5000, "coin packs grant 2000 and 5000")
	_check(TOPUP.coins_for("coins_15000") == 15000 and TOPUP.coins_for("coins_28000") == 28000, "coin packs grant 15000 and 28000")
	_check(TOPUP.coins_for("unknown") == 0, "an unknown product grants nothing")
	_check(TOPUP.PACKS.size() == 4, "four top-up cards")
	var platform: Node = root.get_node("Platform")
	var paid := PaidAdapter.new()
	platform.setup("playgama", paid)
	var bought: Array = []
	platform.purchase_finished.connect(func(product: String, ok: bool) -> void: bought.append([product, ok]))
	platform.buy("coins_5000")
	for i in 10:
		await process_frame
	_check(bought == [["coins_5000", true]], "a paid purchase reports success once")
	platform.consume("coins_5000")
	_check(paid.consumed == ["coins_5000"], "a consumed product is passed to the store")
	platform.setup("desktop", BASE.new())
	bought.clear()
	platform.buy("coins_2000")
	_check(bought == [["coins_2000", false]], "a platform without payments reports failure at once")
	var mock := MOCK.new()
	mock.result = MOCK.AD_CLOSED
	mock.polls_until_done = 2
	platform.setup("yandex", mock)
	var shown: Array = []
	platform.ad_finished.connect(func(ok: bool) -> void: shown.append(ok))
	platform.show_rewarded()
	for i in 10:
		await process_frame
	_check(shown == [true] and mock.requests == 1, "a rewarded video that closes with the reward is shown")
	platform.setup("desktop", BASE.new())
	if failures > 0:
		quit(1)
	quit(0)
