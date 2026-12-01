extends RefCounted
## Base platform adapter: no SDK, no advertisements, no payments. Subclasses override what the platform offers.

const AD_PENDING := ""
const AD_CLOSED := "closed"
const AD_FAILED := "failed"


func start() -> void:
	pass


## Begin a fullscreen advertisement. Platforms without ads leave it failed at once.
func request_ad() -> void:
	pass


## Returns AD_PENDING while the advertisement is open, then AD_CLOSED or AD_FAILED.
func poll_ad() -> String:
	return AD_FAILED


## Rewarded video shown on a "buy for ad" button; AD_CLOSED only when the player earned the reward.
func request_rewarded() -> void:
	request_ad()


func poll_rewarded() -> String:
	return poll_ad()


func supports_payments() -> bool:
	return false


## Opens the platform's payment terminal for a product id; poll_purchase reports the result.
func request_purchase(_product_id: String) -> void:
	pass


## Returns AD_PENDING while the terminal is open, then AD_CLOSED (paid) or AD_FAILED.
func poll_purchase() -> String:
	return AD_FAILED


## Tells the platform a consumable was granted, so the same product can be bought again.
func consume_purchase(_product_id: String) -> void:
	pass
