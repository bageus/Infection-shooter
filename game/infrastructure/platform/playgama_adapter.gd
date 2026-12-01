extends "res://game/infrastructure/platform/public/platform_adapter.gd"
## Playgama Bridge through JavaScriptBridge. The page loads the bridge script in its head (Web Playgama preset).
## State lives in window variables that are polled, so no JavaScript callback has to outlive this object.
## Rewarded video: the game is muted while the ad is open, as the platform requires.


func start() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.pgAd = 'failed'; window.pgPay = 'failed'; window.pgListen = false;")


## Interstitials are not wired yet (their API is unverified), so the death-screen ad is skipped on Playgama.
func request_ad() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.pgAd = 'failed';")


func poll_ad() -> String:
	return poll_rewarded()


func request_rewarded() -> void:
	if not OS.has_feature("web"):
		return
	AudioServer.set_bus_mute(0, true)
	JavaScriptBridge.eval("window.pgAd = 'open'; var b = window.bridge; if (b && b.advertisement && b.advertisement.isRewardedSupported) { if (!window.pgListen) { window.pgListen = true; b.advertisement.on(b.EVENT_NAME.REWARDED_STATE_CHANGED, function (s) { if (s === 'rewarded') window.pgAd = 'rewarded'; else if (s === 'failed' && window.pgAd === 'open') window.pgAd = 'failed'; else if (s === 'closed' && window.pgAd !== 'rewarded') window.pgAd = 'closed'; }); } b.advertisement.showRewarded(); } else { window.pgAd = 'failed'; }")


func poll_rewarded() -> String:
	if not OS.has_feature("web"):
		return AD_FAILED
	var state := str(JavaScriptBridge.eval("window.pgAd || 'failed'"))
	if state == "open":
		return AD_PENDING
	AudioServer.set_bus_mute(0, false)
	return AD_CLOSED if state == "rewarded" else AD_FAILED


func supports_payments() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("!!(window.bridge && window.bridge.payments && window.bridge.payments.isSupported)"))


func request_purchase(product_id: String) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.pgPay = 'open'; window.bridge.payments.purchase(%s).then(function () { window.pgPay = 'paid'; }).catch(function () { window.pgPay = 'failed'; });" % JSON.stringify(product_id))


func poll_purchase() -> String:
	if not OS.has_feature("web"):
		return AD_FAILED
	var state := str(JavaScriptBridge.eval("window.pgPay || 'failed'"))
	if state == "open":
		return AD_PENDING
	return AD_CLOSED if state == "paid" else AD_FAILED


func consume_purchase(product_id: String) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.bridge.payments.consumePurchase(%s);" % JSON.stringify(product_id))
