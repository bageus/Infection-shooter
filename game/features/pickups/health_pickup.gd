extends Area3D

const TALLY := preload("res://game/features/pickups/public/pickup_tally.gd")

@export var heal_amount: float = 35.0
var _consumed := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null or not body.has_method("heal"):
		return
	# Keep the latch during collector signals to prevent a second award.
	_consumed = true
	var store: Callable = body.get_meta(&"medkit_store", Callable()) # set by the run while active medkit use is on
	if store.is_valid() and bool(store.call()):
		TALLY.note_item("medkit")
		queue_free()
		return
	var accepted := float(body.call("heal", heal_amount, &"medkit")) > 0.0
	if not accepted:
		_consumed = false
		return
	TALLY.note_item("medkit")
	if body.has_method("play_item_sound"):
		body.call("play_item_sound", &"medkit_pickup")
		body.call("play_item_sound", &"medkit_use")
	queue_free()
