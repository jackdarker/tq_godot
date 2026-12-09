class_name DollView
extends Control
## The paper doll: a body silhouette with a slot for every wardrobe zone. Worn items are drawn into
## their slots; layered zones (torso, waist, legs) show the stack with the outermost item in front and
## hidden layers dimmed. Click a slot to select its outermost item; click again to cycle inwards.

signal item_clicked(item: ItemData)

## Slot rectangles in unit coordinates (x, y, w, h). Hands have two slots, accessories four.
const UNIT_ZONES := {
	"head": [Rect2(0.38, 0.02, 0.24, 0.15)],
	"neck": [Rect2(0.43, 0.18, 0.14, 0.06)],
	"torso": [Rect2(0.30, 0.25, 0.40, 0.24)],
	"waist": [Rect2(0.32, 0.50, 0.36, 0.09)],
	"legs": [Rect2(0.32, 0.60, 0.36, 0.24)],
	"feet": [Rect2(0.30, 0.86, 0.40, 0.12)],
	"hands": [Rect2(0.04, 0.38, 0.20, 0.20), Rect2(0.76, 0.38, 0.20, 0.20)],
	"back": [Rect2(0.74, 0.08, 0.22, 0.22)],
	"accessory": [Rect2(0.02, 0.62, 0.14, 0.11), Rect2(0.02, 0.75, 0.14, 0.11), Rect2(0.84, 0.62, 0.14, 0.11), Rect2(0.84, 0.75, 0.14, 0.11)],
}
const LAYER_STEP := 7.0

var world: GameWorld = null
var selected: ItemData = null
var _hits: Array[Dictionary] = []   # {rect: Rect2, zone: String, items: Array[ItemData]} (items outermost first)


func _init() -> void:
	custom_minimum_size = Vector2(260, 340)
	mouse_filter = Control.MOUSE_FILTER_STOP


static func zone_rects(area: Vector2) -> Dictionary:
	var out := {}
	for zone in UNIT_ZONES:
		var list: Array[Rect2] = []
		for u in UNIT_ZONES[zone]:
			list.append(Rect2(u.position * area, u.size * area))
		out[zone] = list
	return out


func set_state(w: GameWorld, sel: ItemData) -> void:
	world = w
	selected = sel
	queue_redraw()


func _draw() -> void:
	_hits.clear()
	_draw_body()
	if world == null:
		return
	var rects := zone_rects(size)
	var font := ThemeDB.fallback_font
	for zone in Wardrobe.ZONE_ORDER:
		var slots: Array = rects.get(zone, [])
		var items := Wardrobe.worn_in_zone(world, zone)      # innermost first
		var layered := Wardrobe.LAYERED.has(zone)
		for i in slots.size():
			var r: Rect2 = slots[i]
			var shown: Array[ItemData] = []
			if layered:
				if i == 0:
					shown = items
			elif i < items.size():
				shown = [items[i]]
			draw_rect(r, Color(0.14, 0.16, 0.21, 0.9))
			if shown.is_empty():
				draw_string(font, r.position + Vector2(3.0, r.size.y * 0.55), zone, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 4.0, 10, Color(1, 1, 1, 0.3))
			else:
				_draw_stack(r, shown)
			var is_selected := selected != null and shown.has(selected)
			draw_rect(r, Color(0.95, 0.8, 0.3) if is_selected else Color(0.34, 0.37, 0.46), false, 2.0 if is_selected else 1.0)
			var outer: Array[ItemData] = shown.duplicate()
			outer.reverse()
			_hits.append({"rect": r, "zone": zone, "items": outer})


func _draw_stack(r: Rect2, shown: Array[ItemData]) -> void:
	var n := shown.size()
	var step := minf(LAYER_STEP, r.size.x * 0.12)
	var icon_size := Vector2(maxf(8.0, r.size.x - 6.0 - step * (n - 1)), maxf(8.0, r.size.y - 6.0 - step * (n - 1)))
	for k in n:                                              # innermost first, outermost drawn last (in front)
		var it := shown[k]
		var off := Vector2(n - 1 - k, n - 1 - k) * step
		IconFactory.draw_icon(self, IconFactory.shape_of(world, it), Rect2(r.position + Vector2(3, 3) + off, icon_size),
				IconFactory.color_of(world, it), not Wardrobe.is_visible(world, it))


func _draw_body() -> void:
	var w := size.x
	var h := size.y
	var col := Color(0.22, 0.24, 0.31)
	draw_circle(Vector2(0.5 * w, 0.095 * h), 0.075 * h, col)
	draw_colored_polygon(PackedVector2Array([Vector2(0.28 * w, 0.25 * h), Vector2(0.72 * w, 0.25 * h), Vector2(0.66 * w, 0.58 * h), Vector2(0.34 * w, 0.58 * h)]), col)
	draw_line(Vector2(0.28 * w, 0.27 * h), Vector2(0.14 * w, 0.52 * h), col, 0.07 * w)
	draw_line(Vector2(0.72 * w, 0.27 * h), Vector2(0.86 * w, 0.52 * h), col, 0.07 * w)
	draw_rect(Rect2(0.34 * w, 0.58 * h, 0.14 * w, 0.3 * h), col)
	draw_rect(Rect2(0.52 * w, 0.58 * h, 0.14 * w, 0.3 * h), col)


func _hit_at(pos: Vector2) -> Dictionary:
	for h in _hits:
		if h["rect"].has_point(pos):
			return h
	return {}


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var h := _hit_at(mb.position)
		if h.is_empty() or h["items"].is_empty():
			return
		var list: Array = h["items"]
		var idx := list.find(selected)
		var next: ItemData = list[0] if idx == -1 else list[(idx + 1) % list.size()]
		item_clicked.emit(next)


func _get_tooltip(at_position: Vector2) -> String:
	var h := _hit_at(at_position)
	if h.is_empty():
		return ""
	var names: Array[String] = []
	for it in h["items"]:
		names.append(it.display_name)
	return "%s: %s" % [str(h["zone"]).capitalize(), ", ".join(names) if not names.is_empty() else "empty"]
