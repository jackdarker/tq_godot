class_name ItemSlot
extends Control
## One square of the inventory grid. Click selects, double click performs the default action.

signal clicked(slot: ItemSlot)
signal activated(slot: ItemSlot)

var item: ItemData = null
var shape := ""
var color := Color.WHITE
var selected := false


func _init() -> void:
	custom_minimum_size = Vector2(60, 60)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_item(w: GameWorld, it: ItemData) -> void:
	item = it
	if it != null:
		shape = IconFactory.shape_of(w, it)
		color = IconFactory.color_of(w, it)
		tooltip_text = it.display_name + (" (worn)" if it.worn else "")
	else:
		tooltip_text = ""
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.12, 0.13, 0.17))
	draw_rect(r, Color(0.95, 0.8, 0.3) if selected else Color(0.3, 0.32, 0.4), false, 2.0)
	if item != null:
		IconFactory.draw_icon(self, shape, Rect2(Vector2(7, 7), size - Vector2(14, 14)), color)
		if item.worn:
			draw_circle(Vector2(size.x - 9.0, 9.0), 5.0, Color(0.3, 0.9, 0.4))


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.double_click:
			activated.emit(self)
		else:
			clicked.emit(self)
