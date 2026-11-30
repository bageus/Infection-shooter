extends Control
## Gold gift beside the tutorial button on store builds; it sways until the tutorial is beaten.

const SWAY := 3.0
const HALF_SWAY_SECONDS := 0.9
var lift := 0.0:
	set(value):
		lift = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(28, 28)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var sway := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sway.tween_property(self, "lift", -SWAY, HALF_SWAY_SECONDS)
	sway.tween_property(self, "lift", 0.0, HALF_SWAY_SECONDS)


func _draw() -> void:
	draw_set_transform(Vector2(0, lift))
	var gold := Color("e0b253")
	var shade := Color("8f6a1f")
	draw_rect(Rect2(3, 12, 22, 14), gold)
	draw_rect(Rect2(1, 8, 26, 5), gold.lightened(0.12))
	draw_rect(Rect2(12, 8, 4, 18), shade)
	draw_circle(Vector2(10, 6), 3.5, shade)
	draw_circle(Vector2(18, 6), 3.5, shade)
