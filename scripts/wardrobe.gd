class_name Wardrobe
extends RefCounted
## Neutral clothing and equipment model on top of the ItemCatalog.
##
## Body zones. LAYERED zones stack: each item you put on goes on top of the items already worn there
## (layer 1 = innermost), as in the original layering rules (top/mid/bottom layer numbers). Single-slot
## zones hold a limited number of items (CAPACITY) and do not layer.
##   torso / waist / legs   layered, up to MAX_LAYERS
##   head, neck, feet, back one item;  hands two;  accessory four
## Which zones an item covers: first by words in its kind name (NAME_RULES), otherwise by its group
## (GROUP_DEFAULT). Items of kinds that are not clothing cannot be worn.
##
## From the original data: "layer-blocking" (an outer item that blocks taking off the ones below it),
## "clothing-transparency" (dense hides what is below; sheer/see-through do not; sheer-when-wet is sheer
## on a wet floor), "clothing-exclusivity" (only "totally-exclusive" has an effect here: it needs and
## blocks all of torso/waist/legs), "clothing-material" (defense/attack values below, own tuning).

const LAYERED: Array[String] = ["torso", "waist", "legs"]
const ZONE_ORDER: Array[String] = ["head", "neck", "torso", "waist", "legs", "feet", "hands", "back", "accessory"]
const CAPACITY := {"head": 1, "neck": 1, "feet": 1, "back": 1, "hands": 2, "accessory": 4}
const MAX_LAYERS := 4
const DEFENSE_ZONES: Array[String] = ["head", "torso", "waist", "legs", "feet"]
const MATERIAL_DEFENSE := {"metal": 2, "leather": 1, "pvc": 1, "denim": 1, "wool": 1, "latex": 1}
const MAX_DEFENSE := 5

const NAME_RULES: Array = [
	[["torso", "waist", "legs"], ["dress", "gown", "jumpsuit", "romper", "onesie", "catsuit", "bodysuit", "leotard",
			"swimsuit", "monokini", "outfit", "nightie", "nightgown", "kimono", "dungarees", "overdress", "underdress"]],
	[["torso", "waist"], ["corset", "basque", "bodice"]],
	[["torso"], ["shirt", "top", "jacket", "vest", "chestpiece", "sweater", "coat"]],
	[["waist", "legs"], ["skirt", "pants", "trousers", "jeans", "leggings", "shorts", "bottoms"]],
	[["legs"], ["stockings", "socks", "pantyhose", "tights"]],
	[["waist"], ["belt", "suspenders"]],
	[["feet"], ["shoes", "boots", "heels", "sandals", "sneakers", "rollerskates", "janes"]],
	[["head"], ["hat", "hood", "headgear", "headband", "scrunchie", "tiara", "veil", "ears", "mask", "headdress"]],
	[["hands"], ["glove", "gloves", "mittens", "wand", "sword", "tanto", "club", "wrench", "sceptre", "dagger"]],
]
const GROUP_DEFAULT := {
	"Skirts": ["waist", "legs"], "Trousers": ["waist", "legs"], "Stockings": ["legs"], "Shoes": ["feet"],
	"Headgear": ["head"], "Dresses": ["torso", "waist", "legs"], "Corsets": ["torso", "waist"],
	"Belts Suspenders": ["waist"], "Accessories": ["accessory"], "Equippables": ["hands"], "Bags of Holding": ["back"],
}


static func register(w: GameWorld) -> void:
	w.rb("check", "wear").add("needs noun", DefaultRules._needs_noun, 10)
	w.rb("check", "wear").add("wearable", _wear_check, 0)
	w.rb("carry_out", "wear").add("wear", _wear_carry)
	w.rb("check", "remove").add("needs noun", DefaultRules._needs_noun, 10)
	w.rb("check", "remove").add("removable", _remove_check, 0)
	w.rb("carry_out", "remove").add("remove", _remove_carry)
	w.rb("carry_out", "worn").add("worn", _worn_list)


# ------------------------------------------------------------------ queries

static func _tokens(kind_name: String) -> Array[String]:
	var out: Array[String] = []
	for t in kind_name.to_lower().replace("-", " ").replace("'", " ").split(" ", false):
		out.append(t)
	return out


static func is_wearable(w: GameWorld, it: ItemData) -> bool:
	return w.item_catalog != null and it.kind != "" and w.item_catalog.is_a(it.kind, "clothing") \
			and not zones_of(w, it).is_empty()


## Zones a kind of item covers, without needing an item (used for spawning). Empty = not wearable.
static func zones_for_kind(cat: ItemCatalog, kind_name: String) -> Array[String]:
	var out: Array[String] = []
	if cat == null or kind_name == "" or not cat.is_a(kind_name, "clothing"):
		return out
	var tokens := _tokens(kind_name)
	for rule in NAME_RULES:
		for word in rule[1]:
			if tokens.has(word):
				for z in rule[0]:
					out.append(z)
				return out
	for z in GROUP_DEFAULT.get(cat.group_of(kind_name), []):
		out.append(z)
	return out


static func zones_of(w: GameWorld, it: ItemData) -> Array[String]:
	if it.kind == "":
		var none: Array[String] = []
		return none
	return zones_for_kind(w.item_catalog, it.kind)


static func worn_items(w: GameWorld) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it: ItemData in w.items.values():
		if it.worn:
			out.append(it)
	return out


## Worn items covering a zone, innermost first.
static func worn_in_zone(w: GameWorld, zone: String) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it in worn_items(w):
		if zones_of(w, it).has(zone):
			out.append(it)
	out.sort_custom(func(a, b): return a.worn_seq < b.worn_seq)
	return out


## 1 = innermost. 0 if the item is not worn in that zone.
static func layer_of(w: GameWorld, it: ItemData, zone: String) -> int:
	return worn_in_zone(w, zone).find(it) + 1


static func _totally_exclusive(w: GameWorld, it: ItemData) -> bool:
	return w.item_catalog.enum_value_of(it.kind, "clothing-exclusivity") == "totally-exclusive"


static func _covers_layered(w: GameWorld, it: ItemData) -> bool:
	for z in zones_of(w, it):
		if LAYERED.has(z):
			return true
	return false


## Empty string = the item can be put on, otherwise the reason it cannot.
static func can_wear(w: GameWorld, it: ItemData) -> String:
	var zones := zones_of(w, it)
	if zones.is_empty():
		return "That doesn't fit anywhere on your body."
	if _totally_exclusive(w, it):
		for o in worn_items(w):
			if _covers_layered(w, o):
				return "You would have to take off the %s first." % o.display_name.to_lower()
	if _covers_layered(w, it):
		for o in worn_items(w):
			if _totally_exclusive(w, o) and _covers_layered(w, o):
				return "The %s leaves no room for it." % o.display_name.to_lower()
	for z in zones:
		var present := worn_in_zone(w, z)
		if CAPACITY.has(z):
			if present.size() >= int(CAPACITY[z]):
				return "You are already wearing the %s." % present[0].display_name.to_lower()
		elif present.size() >= MAX_LAYERS:
			return "You can't layer that many items over each other."
	return ""


## The outer "layer-blocking" item that stops you from taking this item off, or null.
static func blocked_by(w: GameWorld, it: ItemData) -> ItemData:
	for z in zones_of(w, it):
		if not LAYERED.has(z):
			continue
		var mine := layer_of(w, it, z)
		for o in worn_in_zone(w, z):
			if layer_of(w, o, z) > mine and w.item_catalog.flag(o.kind, "layer-blocking", true):
				return o
	return null


static func transparency(w: GameWorld, it: ItemData) -> String:
	var t := w.item_catalog.enum_value_of(it.kind, "clothing-transparency")
	if t == "sheer-when-wet":
		return "sheer" if w.room_effects.get(w.player_room, {}).get("slippery", 0) > 0 else "dense"
	return t if t != "" else "dense"


## Visible = not completely hidden under a dense item in every zone it covers.
static func is_visible(w: GameWorld, it: ItemData) -> bool:
	var layered := false
	for z in zones_of(w, it):
		if not LAYERED.has(z):
			return true
		layered = true
		var mine := layer_of(w, it, z)
		var hidden := false
		for o in worn_in_zone(w, z):
			if layer_of(w, o, z) > mine and transparency(w, o) == "dense":
				hidden = true
		if not hidden:
			return true
	return not layered


static func material_of(w: GameWorld, it: ItemData) -> String:
	return w.item_catalog.enum_value_of(it.kind, "clothing-material")


## Damage taken is reduced by this much (own tuning: metal 2, leather/pvc/denim/wool/latex 1; max 5).
static func defense(w: GameWorld) -> int:
	if w.item_catalog == null:
		return 0
	var total := 0
	for it in worn_items(w):
		for z in zones_of(w, it):
			if DEFENSE_ZONES.has(z):
				total += int(MATERIAL_DEFENSE.get(material_of(w, it), 0))
				break
	return mini(total, MAX_DEFENSE)


## Extra damage from the best worn melee item ("slap ready"): 1, +2 if made of metal.
static func attack_bonus(w: GameWorld) -> int:
	if w.item_catalog == null:
		return 0
	var best := 0
	for it in worn_items(w):
		if zones_of(w, it).has("hands") and w.item_catalog.has_adjective(it.kind, "slap ready"):
			best = maxi(best, 1 + (2 if material_of(w, it) == "metal" else 0))
	return best


# -------------------------------------------------------------------- rules

static func _wear_check(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	ctx["free"] = true
	if it.worn:
		w.say("You are already wearing that.")
		return true
	if it.location != "player":
		w.say("You need to be carrying it first.")
		return true
	if not is_wearable(w, it):
		w.say("You can't wear that.")
		return true
	var reason := can_wear(w, it)
	if reason != "":
		w.say(reason)
		return true
	ctx["free"] = false
	return false


static func _wear_carry(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	w.wear_counter += 1
	it.worn = true
	it.worn_seq = w.wear_counter
	w.say("You put on the %s." % it.display_name.to_lower())
	return false


static func _remove_check(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	ctx["free"] = true
	if not it.worn:
		w.say("You aren't wearing that.")
		return true
	var blocker := blocked_by(w, it)
	if blocker != null:
		w.say("You would have to take off the %s first." % blocker.display_name.to_lower())
		return true
	ctx["free"] = false
	return false


static func _remove_carry(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	it.worn = false
	it.worn_seq = 0
	w.say("You take off the %s." % it.display_name.to_lower())
	return false


static func _worn_list(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	ctx["free"] = true
	var lines: Array[String] = []
	for z in ZONE_ORDER:
		var list := worn_in_zone(w, z)
		if list.is_empty():
			continue
		list.reverse()                      # outermost first
		var parts: Array[String] = []
		for it in list:
			parts.append(it.display_name + ("" if is_visible(w, it) else " (hidden)"))
		lines.append("%s: %s" % [z.capitalize(), ", ".join(parts)])
	if lines.is_empty():
		w.say("You aren't wearing anything.")
	else:
		w.say("You are wearing:\n%s\nDefense %d, attack bonus %d." % ["\n".join(lines), defense(w), attack_bonus(w)])
	return false
