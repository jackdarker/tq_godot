class_name ItemIcon
extends Control
## A small procedural icon for one item (see IconFactory).

var shape := "box"
var color := Color.WHITE
var dim := false
var item: ItemData = null


func setup(w: GameWorld, it: ItemData, size_px := 32) -> void:
	item = it
	shape = IconFactory.shape_of(w, it)
	color = IconFactory.color_of(w, it)
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	IconFactory.draw_icon(self, shape, Rect2(Vector2(2, 2), size - Vector2(4, 4)), color, dim)
