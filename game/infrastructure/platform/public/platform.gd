extends Node
## Autoload "Platform": which store the build is for and what that store offers.
## The id comes from the export preset custom feature tag, so a fix in shared code reaches every build.

signal ad_finished(shown: bool)
signal purchase_finished(product_id: String, paid: bool)

const BASE := preload("res://game/infrastructure/platform/public/platform_adapter.gd")
const YANDEX := preload("res://game/infrastructure/platform/yandex_adapter.gd")
const PLAYGAMA := preload("res://game/infrastructure/platform/playgama_adapter.gd")

var id := "desktop"
var adapter: RefCounted = BASE.new()
var _ad_open := false
var _buying := "" ## product id of the open payment terminal, "" when none


## Debug builds only: the main menu sets this to check the web and desktop menus without a rebuild.
static var debug_id := ""


static func detect_id() -> String:
	if OS.is_debug_build() and not debug_id.is_empty():
		return debug_id
	if OS.has_feature("yandex"):
		return "yandex"
	if OS.has_feature("playgama"):
		return "playgama"
	return "itch" if OS.has_feature("itch") else "desktop"


static func adapter_for(platform_id: String) -> RefCounted:
	match platform_id:
		"yandex":
			return YANDEX.new()
		"playgama":
			return PLAYGAMA.new()
	return BASE.new()


func _ready() -> void:
	setup(detect_id(), adapter_for(detect_id()))


func setup(platform_id: String, platform_adapter: RefCounted) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # ads end while the defeat screen holds the tree paused
	id = platform_id
	adapter = platform_adapter
	adapter.start()
	set_process(false)


func is_yandex() -> bool:
	return id == "yandex"


## Fullscreen advertisement; ad_finished fires once with whether the player saw it.
func show_ad() -> void:
	if _ad_open:
		return
	_ad_open = true
	adapter.request_ad()
	set_process(true)


## Rewarded video for a "buy for ad" button; ad_finished fires once, shown only when the reward was earned.
func show_rewarded() -> void:
	if _ad_open:
		return
	_ad_open = true
	adapter.request_rewarded()
	set_process(true)


## Opens the platform payment terminal for a product; purchase_finished fires once with the result.
func buy(product_id: String) -> void:
	if not _buying.is_empty() or not adapter.supports_payments():
		purchase_finished.emit(product_id, false)
		return
	_buying = product_id
	adapter.request_purchase(product_id)
	set_process(true)


func supports_payments() -> bool:
	return adapter.supports_payments()


## Tells the store a bought consumable was granted, so the product can be bought again.
func consume(product_id: String) -> void:
	adapter.consume_purchase(product_id)


func _process(_delta: float) -> void:
	if _ad_open:
		var ad_state: String = adapter.poll_rewarded()
		if ad_state != BASE.AD_PENDING:
			_ad_open = false
			ad_finished.emit(ad_state == BASE.AD_CLOSED)
	if not _buying.is_empty():
		var pay_state: String = adapter.poll_purchase()
		if pay_state != BASE.AD_PENDING:
			var product := _buying
			_buying = ""
			purchase_finished.emit(product, pay_state == BASE.AD_CLOSED)
	if not _ad_open and _buying.is_empty():
		set_process(false)
