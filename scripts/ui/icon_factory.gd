class_name IconFactory
extends RefCounted
## Procedural item icons: every icon is a handful of polygons, circles, rectangles and lines in a unit
## square, tinted by the item's material or kind. No image files are needed.
##
## Primitive formats (coordinates 0..1, tone = colour role):
##   ["poly", [x1, y1, x2, y2, ...], tone]   ["circle", cx, cy, r, tone]
##   ["rect", x, y, w, h, tone]              ["line", x1, y1, x2, y2, width, tone]
## Tones: 0 base colour, 1 darker, 2 lighter, 3 gold, 4 near black, 5 white.

const LOOT_SHAPES := {
	"herb": "leaf", "potion": "flask", "antidote": "vial", "coins": "coins", "gem": "gem",
	"dagger": "blade", "scrap": "cloth",
}
const LOOT_COLORS := {
	"herb": Color(0.35, 0.75, 0.35), "potion": Color(0.85, 0.2, 0.25), "antidote": Color(0.35, 0.8, 0.8),
	"coins": Color(0.95, 0.8, 0.25), "gem": Color(0.55, 0.45, 0.95), "dagger": Color(0.65, 0.68, 0.75),
	"scrap": Color(0.7, 0.65, 0.55),
}
const MATERIAL_COLORS := {
	"metal": Color(0.62, 0.66, 0.74), "leather": Color(0.58, 0.36, 0.2), "pvc": Color(0.2, 0.2, 0.28),
	"latex": Color(0.25, 0.22, 0.3), "denim": Color(0.28, 0.4, 0.68), "wool": Color(0.75, 0.62, 0.5),
}

static var _prims: Dictionary = {}


static func shapes() -> Array:
	return prims().keys()


static func prims() -> Dictionary:
	if not _prims.is_empty():
		return _prims
	_prims = {
		"shirt": [["poly", [0.2, 0.1, 0.38, 0.1, 0.5, 0.22, 0.62, 0.1, 0.8, 0.1, 0.98, 0.36, 0.82, 0.5, 0.74, 0.42, 0.74, 0.95, 0.26, 0.95, 0.26, 0.42, 0.18, 0.5, 0.02, 0.36], 0],
				["poly", [0.38, 0.1, 0.5, 0.22, 0.62, 0.1, 0.55, 0.1, 0.5, 0.16, 0.45, 0.1], 1]],
		"pants": [["poly", [0.25, 0.05, 0.75, 0.05, 0.82, 0.95, 0.57, 0.95, 0.5, 0.4, 0.43, 0.95, 0.18, 0.95], 0], ["rect", 0.25, 0.05, 0.5, 0.1, 1]],
		"skirt": [["poly", [0.28, 0.1, 0.72, 0.1, 0.96, 0.9, 0.04, 0.9], 0], ["rect", 0.28, 0.1, 0.44, 0.08, 1]],
		"dress": [["poly", [0.36, 0.05, 0.64, 0.05, 0.68, 0.35, 0.96, 0.95, 0.04, 0.95, 0.32, 0.35], 0], ["rect", 0.34, 0.32, 0.32, 0.07, 1]],
		"corset": [["poly", [0.25, 0.08, 0.75, 0.08, 0.68, 0.5, 0.78, 0.92, 0.22, 0.92, 0.32, 0.5], 0], ["line", 0.5, 0.12, 0.5, 0.88, 0.03, 1]],
		"stockings": [["poly", [0.38, 0.04, 0.62, 0.04, 0.6, 0.72, 0.92, 0.86, 0.92, 0.97, 0.38, 0.97], 0], ["rect", 0.38, 0.04, 0.24, 0.07, 1]],
		"belt": [["rect", 0.04, 0.4, 0.92, 0.2, 0], ["rect", 0.4, 0.36, 0.2, 0.28, 3]],
		"boot": [["poly", [0.3, 0.05, 0.62, 0.05, 0.62, 0.58, 0.94, 0.74, 0.94, 0.95, 0.3, 0.95], 0], ["rect", 0.3, 0.88, 0.64, 0.07, 1]],
		"hat": [["poly", [0.26, 0.56, 0.3, 0.3, 0.5, 0.14, 0.7, 0.3, 0.74, 0.56], 0], ["rect", 0.08, 0.54, 0.84, 0.14, 1]],
		"glove": [["poly", [0.25, 0.55, 0.25, 0.18, 0.35, 0.18, 0.35, 0.42, 0.4, 0.1, 0.5, 0.1, 0.5, 0.4, 0.55, 0.08, 0.65, 0.08, 0.65, 0.42, 0.7, 0.16, 0.8, 0.16, 0.78, 0.62, 0.7, 0.95, 0.3, 0.95], 0]],
		"backpack": [["poly", [0.22, 0.2, 0.78, 0.2, 0.86, 0.95, 0.14, 0.95], 0], ["rect", 0.3, 0.06, 0.4, 0.16, 1], ["rect", 0.3, 0.6, 0.4, 0.25, 1]],
		"blade": [["poly", [0.46, 0.02, 0.54, 0.02, 0.57, 0.68, 0.43, 0.68], 2], ["rect", 0.28, 0.68, 0.44, 0.08, 0], ["rect", 0.46, 0.76, 0.08, 0.2, 1]],
		"wand": [["line", 0.2, 0.9, 0.75, 0.25, 0.07, 1], ["circle", 0.78, 0.2, 0.1, 3]],
		"ring": [["circle", 0.5, 0.6, 0.3, 0], ["circle", 0.5, 0.6, 0.18, 4], ["circle", 0.5, 0.28, 0.12, 3]],
		"flask": [["poly", [0.4, 0.05, 0.6, 0.05, 0.6, 0.3, 0.88, 0.92, 0.12, 0.92, 0.4, 0.3], 2], ["poly", [0.28, 0.62, 0.72, 0.62, 0.88, 0.92, 0.12, 0.92], 0], ["rect", 0.38, 0.02, 0.24, 0.06, 4]],
		"vial": [["poly", [0.42, 0.06, 0.58, 0.06, 0.58, 0.3, 0.7, 0.9, 0.3, 0.9, 0.42, 0.3], 2], ["poly", [0.36, 0.6, 0.64, 0.6, 0.7, 0.9, 0.3, 0.9], 0], ["rect", 0.4, 0.02, 0.2, 0.06, 4]],
		"leaf": [["poly", [0.5, 0.05, 0.86, 0.4, 0.72, 0.85, 0.5, 0.95, 0.28, 0.85, 0.14, 0.4], 0], ["line", 0.5, 0.15, 0.5, 0.9, 0.03, 1]],
		"coins": [["circle", 0.35, 0.65, 0.22, 3], ["circle", 0.62, 0.6, 0.22, 3], ["circle", 0.5, 0.35, 0.22, 3], ["circle", 0.5, 0.35, 0.12, 1]],
		"gem": [["poly", [0.5, 0.1, 0.9, 0.4, 0.5, 0.92, 0.1, 0.4], 0], ["poly", [0.5, 0.1, 0.9, 0.4, 0.1, 0.4], 2]],
		"cloth": [["poly", [0.1, 0.2, 0.5, 0.1, 0.9, 0.25, 0.8, 0.55, 0.92, 0.85, 0.5, 0.78, 0.12, 0.9, 0.22, 0.55], 0]],
		"key": [["circle", 0.3, 0.3, 0.2, 3], ["circle", 0.3, 0.3, 0.09, 4], ["rect", 0.4, 0.28, 0.5, 0.08, 3], ["rect", 0.72, 0.36, 0.07, 0.16, 3], ["rect", 0.84, 0.36, 0.07, 0.12, 3]],
		"lantern": [["rect", 0.3, 0.25, 0.4, 0.6, 0], ["rect", 0.34, 0.3, 0.32, 0.5, 3], ["rect", 0.25, 0.2, 0.5, 0.07, 1], ["rect", 0.25, 0.85, 0.5, 0.07, 1], ["line", 0.35, 0.2, 0.5, 0.06, 0.03, 1], ["line", 0.65, 0.2, 0.5, 0.06, 0.03, 1]],
		"chest": [["rect", 0.08, 0.3, 0.84, 0.6, 0], ["rect", 0.08, 0.3, 0.84, 0.18, 1], ["rect", 0.44, 0.42, 0.12, 0.16, 3]],
		"portal": [["circle", 0.5, 0.5, 0.45, 0], ["circle", 0.5, 0.5, 0.32, 4], ["circle", 0.5, 0.5, 0.22, 2], ["circle", 0.5, 0.5, 0.1, 4]],
		"button": [["circle", 0.5, 0.55, 0.42, 4], ["circle", 0.5, 0.5, 0.34, 0], ["circle", 0.42, 0.4, 0.1, 2]],
		"trap": [["poly", [0.5, 0.08, 0.95, 0.9, 0.05, 0.9], 0], ["rect", 0.46, 0.38, 0.08, 0.28, 4], ["circle", 0.5, 0.77, 0.05, 4]],
		"monster": [["circle", 0.5, 0.55, 0.4, 0], ["poly", [0.2, 0.3, 0.3, 0.05, 0.4, 0.28], 1], ["poly", [0.8, 0.3, 0.7, 0.05, 0.6, 0.28], 1],
				["circle", 0.37, 0.5, 0.08, 5], ["circle", 0.63, 0.5, 0.08, 5], ["circle", 0.37, 0.5, 0.035, 4], ["circle", 0.63, 0.5, 0.035, 4], ["rect", 0.35, 0.72, 0.3, 0.05, 4]],
		"box": [["rect", 0.12, 0.25, 0.76, 0.6, 0], ["rect", 0.12, 0.25, 0.76, 0.12, 1]],
		"can": [["rect", 0.28, 0.2, 0.44, 0.7, 0], ["rect", 0.28, 0.2, 0.44, 0.1, 2], ["rect", 0.28, 0.8, 0.44, 0.1, 1]],
	}
	return _prims


static func prims_of(shape: String) -> Array:
	return prims().get(shape, prims()["box"])


## Returns a list of problems in the icon data (empty = fine). Used by the tests.
static func validate() -> Array[String]:
	var problems: Array[String] = []
	for shape in prims():
		for p in prims()[shape]:
			var kind: String = p[0]
			match kind:
				"poly":
					var pts: Array = p[1]
					if pts.size() < 6 or pts.size() % 2 != 0:
						problems.append("%s: polygon needs an even number of values, at least 3 points" % shape)
					for v in pts:
						if float(v) < -0.001 or float(v) > 1.001:
							problems.append("%s: polygon value %s outside the unit square" % [shape, v])
					if int(p[2]) < 0 or int(p[2]) > 5:
						problems.append("%s: bad tone" % shape)
				"circle":
					if p.size() != 5 or float(p[3]) <= 0.0 or int(p[4]) < 0 or int(p[4]) > 5:
						problems.append("%s: bad circle" % shape)
				"rect":
					if p.size() != 6 or float(p[3]) <= 0.0 or float(p[4]) <= 0.0 or int(p[5]) < 0 or int(p[5]) > 5:
						problems.append("%s: bad rect" % shape)
					elif float(p[1]) < 0.0 or float(p[2]) < 0.0 or float(p[1]) + float(p[3]) > 1.001 or float(p[2]) + float(p[4]) > 1.001:
						problems.append("%s: rect outside the unit square" % shape)
				"line":
					if p.size() != 7 or float(p[5]) <= 0.0 or int(p[6]) < 0 or int(p[6]) > 5:
						problems.append("%s: bad line" % shape)
				_:
					problems.append("%s: unknown primitive '%s'" % [shape, kind])
	return problems


# ---------------------------------------------------------------- choosing shape and colour

static func loot_kind(it: ItemData) -> String:
	var base := it.id.rsplit("_", true, 1)[0]
	return base if LOOT_SHAPES.has(base) else ""


static func shape_of(w: GameWorld, it: ItemData) -> String:
	if it is MonsterInstance:
		return "monster"
	if it is TrapInstance:
		return "trap"
	if it.id.begins_with("portal_"):
		return "portal"
	if it.id == "big_red_button":
		return "button"
	if it.is_container:
		return "chest"
	var loot := loot_kind(it)
	if loot != "":
		return LOOT_SHAPES[loot]
	if it.id == "lantern":
		return "lantern"
	if it.id == "key":
		return "key"
	if w != null and w.item_catalog != null and it.kind != "":
		var zones := Wardrobe.zones_of(w, it)
		if not zones.is_empty():
			return _clothing_shape(w, it, zones)
		var tokens := Wardrobe._tokens(it.kind)
		if tokens.has("bottle") or tokens.has("flask"):
			return "flask"
		if tokens.has("can"):
			return "can"
	return "box"


static func _clothing_shape(w: GameWorld, it: ItemData, zones: Array[String]) -> String:
	var tokens := Wardrobe._tokens(it.kind)
	if zones.has("hands"):
		if w.item_catalog.has_adjective(it.kind, "slap ready"):
			return "blade"
		if tokens.has("glove") or tokens.has("gloves") or tokens.has("mittens"):
			return "glove"
		return "wand"
	if zones.has("head"):
		return "hat"
	if zones.has("feet"):
		return "boot"
	if zones.has("back"):
		return "backpack"
	if zones.has("accessory"):
		return "ring"
	var key := ",".join(zones)
	match key:
		"torso,waist,legs":
			return "dress"
		"torso,waist":
			return "corset"
		"waist,legs":
			return "skirt" if tokens.has("skirt") else "pants"
		"legs":
			return "stockings"
		"waist":
			return "belt"
	return "shirt"


static func color_of(w: GameWorld, it: ItemData) -> Color:
	if it is MonsterInstance:
		return Color(0.82, 0.26, 0.26) if (it as MonsterInstance).hostile else Color(0.38, 0.72, 0.45)
	if it is TrapInstance:
		return Color(0.95, 0.55, 0.12)
	if it.id.begins_with("portal_"):
		return Color(0.3, 0.9, 0.5)
	if it.id == "big_red_button":
		return Color(0.85, 0.15, 0.15)
	if it.is_container:
		return Color(0.6, 0.4, 0.2)
	var loot := loot_kind(it)
	if loot != "":
		return LOOT_COLORS[loot]
	if it.id == "lantern" or it.id == "key":
		return Color(0.95, 0.8, 0.3)
	if w != null and w.item_catalog != null and it.kind != "":
		var material := Wardrobe.material_of(w, it)
		if MATERIAL_COLORS.has(material):
			return MATERIAL_COLORS[material]
		return Color.from_hsv(float(absi(hash(it.kind)) % 360) / 360.0, 0.45, 0.85)
	return Color(0.7, 0.7, 0.75)


# ----------------------------------------------------------------------------- drawing

static func _tone(base: Color, t: int) -> Color:
	match t:
		0: return base
		1: return base.darkened(0.3)
		2: return base.lightened(0.35)
		3: return Color(0.95, 0.8, 0.25)
		4: return Color(0.13, 0.13, 0.17)
	return Color(0.95, 0.95, 0.95)


static func _points(flat: Array, rect: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		pts.append(Vector2(rect.position.x + float(flat[i]) * rect.size.x, rect.position.y + float(flat[i + 1]) * rect.size.y))
	return pts


## Draws an icon inside rect. Call from a CanvasItem's _draw(). `dim` darkens it (hidden layers).
static func draw_icon(ci: CanvasItem, shape: String, rect: Rect2, color: Color, dim := false) -> void:
	var base := color.darkened(0.45) if dim else color
	var sx := rect.size.x
	var sy := rect.size.y
	var sm := minf(sx, sy)
	for p in prims_of(shape):
		match str(p[0]):
			"poly":
				var pts := _points(p[1], rect)
				ci.draw_colored_polygon(pts, _tone(base, int(p[2])))
				var closed := pts.duplicate()
				closed.append(pts[0])
				ci.draw_polyline(closed, base.darkened(0.6), 1.0)
			"circle":
				ci.draw_circle(rect.position + Vector2(float(p[1]) * sx, float(p[2]) * sy), float(p[3]) * sm, _tone(base, int(p[4])))
			"rect":
				ci.draw_rect(Rect2(rect.position + Vector2(float(p[1]) * sx, float(p[2]) * sy), Vector2(float(p[3]) * sx, float(p[4]) * sy)), _tone(base, int(p[5])))
			"line":
				ci.draw_line(rect.position + Vector2(float(p[1]) * sx, float(p[2]) * sy), rect.position + Vector2(float(p[3]) * sx, float(p[4]) * sy),
						_tone(base, int(p[6])), maxf(1.0, float(p[5]) * sm))
