extends CanvasLayer
## Medkit cell right of the HUD's antidote cell: a copy of its frame, with the medkit key and count.
## Hidden unless active medkit use is on, and while planning. The key is the "medkit" action (settings).
const MEDKITS := preload("res://game/bootstrap/app/web_medkits.gd")
const ICONS := preload("res://game/bootstrap/app/menu/web_shop_icons.gd")

var main: Node
var cell: Panel
var _key: Button
var _count: Label
var _hud: Node


func setup(owner_main: Node) -> void:
	main = owner_main
	layer = 50


func _process(_delta: float) -> void:
	if _hud == null:
		_hud = main.get_node_or_null("PrototypeHUD")
	if cell == null and _hud != null and _hud.get("antidote_panel") != null:
		_build_cell()
	if cell == null:
		return
	var planning: Node = main.get("planning_mode")
	cell.visible = bool(main.get_meta(&"active_medkits", false)) and int(main.get_meta(MEDKITS.META, 0)) > 0 and not bool(planning != null and planning.get("active"))
	if not cell.visible:
		return
	_count.text = str(int(main.get_meta(MEDKITS.META)))
	_key.text = _hud.action_label("medkit")
	var rect: Rect2 = _hud.antidote_panel.get_global_rect()
	cell.position = Vector2(rect.end.x + 8.0, rect.position.y)


# A copy of the antidote cell keeps its frame, tint and label styling; its signals and icon are replaced.
func _build_cell() -> void:
	cell = (_hud.antidote_panel as Panel).duplicate() as Panel
	cell.name = "MedkitCell"
	_key = cell.get_node("KeyHint") as Button
	for connection in _key.pressed.get_connections():
		_key.pressed.disconnect(connection["callable"])
	_key.pressed.connect(func() -> void: MEDKITS.use(main))
	(cell.get_node("Symbol") as TextureRect).texture = ICONS.texture("health")
	_count = cell.get_node("AntidoteCount") as Label
	add_child(cell)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("medkit") and bool(main.get_meta(&"active_medkits", false)):
		MEDKITS.use(main)
