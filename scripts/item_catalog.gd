class_name ItemCatalog
extends RefCounted
## Object kinds converted from the Inform extensions (tools/convert_items.py, data/items/*.json).
## Kinds form an inheritance tree ("miniskirt" -> "skirt" -> "clothing" -> ...). Properties are
## looked up along that chain; the nearest definition wins (like "usually"/specific values in Inform).
## Only structure is stored: parent, adjectives, enumerated properties, number fields, fixed numbers,
## yes/no flags, how many exist, typed words, shortcut, image and a short name.

var kinds: Dictionary = {}    ## kind name -> entry (Dictionary as stored in the JSON)
var groups: Dictionary = {}   ## group name -> Array[String] of kind names
var kind_group: Dictionary = {}   ## kind name -> group name

const MAX_DEPTH := 32


static func load_all(dir := "res://data/items") -> ItemCatalog:
	var c := ItemCatalog.new()
	var index = JSON.parse_string(FileAccess.get_file_as_string(dir + "/index.json"))
	if typeof(index) != TYPE_DICTIONARY:
		push_error("ItemCatalog: could not read %s/index.json" % dir)
		return c
	for group in index["groups"]:
		var info: Dictionary = index["groups"][group]
		var data = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [dir, info["file"]]))
		if typeof(data) != TYPE_DICTIONARY:
			continue
		var names: Array[String] = []
		for k in data["kinds"]:
			var kind_name: String = k["name"]
			c.kinds[kind_name] = k
			c.kind_group[kind_name] = group
			names.append(kind_name)
		c.groups[group] = names
	return c


func has_kind(kind_name: String) -> bool:
	return kinds.has(kind_name)


func parent_of(kind_name: String) -> String:
	return str(kinds[kind_name].get("parent", "")) if kinds.has(kind_name) else ""


## Parents, nearest first. The last entry may be a base kind that is not in the catalog
## (for example "thing"); the chain stops there.
func ancestors(kind_name: String) -> Array[String]:
	var out: Array[String] = []
	var cur := parent_of(kind_name)
	while cur != "" and not out.has(cur) and out.size() < MAX_DEPTH:
		out.append(cur)
		cur = parent_of(cur)
	return out


func is_a(kind_name: String, ancestor: String) -> bool:
	return kind_name == ancestor or ancestors(kind_name).has(ancestor)


func _chain(kind_name: String) -> Array[String]:
	var out: Array[String] = [kind_name]
	out.append_array(ancestors(kind_name))
	return out


## Fixed number ("skirt-length", "initial outrage", "default-soak-limit" ...), inherited.
func number(kind_name: String, prop: String, default_value := 0) -> int:
	for k in _chain(kind_name):
		var e: Dictionary = kinds.get(k, {})
		if e.has("numbers") and e["numbers"].has(prop):
			return int(e["numbers"][prop])
	return default_value


## Yes/no flag from "Definition: ... decide yes/no", inherited.
func flag(kind_name: String, prop: String, default_value := false) -> bool:
	for k in _chain(kind_name):
		var e: Dictionary = kinds.get(k, {})
		if e.has("flags") and e["flags"].has(prop):
			return bool(e["flags"][prop])
	return default_value


## True if the adjective is a certain or a default ("usually") adjective of the kind or an ancestor.
func has_adjective(kind_name: String, adjective: String) -> bool:
	for k in _chain(kind_name):
		var e: Dictionary = kinds.get(k, {})
		if e.get("adjectives", []).has(adjective) or e.get("adjectives_usually", []).has(adjective):
			return true
	return false


func field_names(kind_name: String) -> Array[String]:
	var out: Array[String] = []
	for k in _chain(kind_name):
		var e: Dictionary = kinds.get(k, {})
		for f in e.get("fields", {}):
			if not out.has(f):
				out.append(f)
	return out


## Allowed values of an enumerated property ("clothing-material" ...), nearest definition wins.
func enum_values(kind_name: String, prop: String) -> Array[String]:
	for k in _chain(kind_name):
		var e: Dictionary = kinds.get(k, {})
		if e.has("enums") and e["enums"].has(prop):
			var out: Array[String] = []
			for v in e["enums"][prop]:
				out.append(str(v))
			return out
	return []


func group_of(kind_name: String) -> String:
	return str(kind_group.get(kind_name, ""))


## The value an enumerated property has for a kind: the nearest kind (own first) whose adjectives or
## "usually" adjectives contain one of the allowed values; "" if none.
func enum_value_of(kind_name: String, prop: String) -> String:
	var allowed := enum_values(kind_name, prop)
	if allowed.is_empty():
		return ""
	for k in _chain(kind_name):
		var e: Dictionary = kinds.get(k, {})
		var adjectives: Array = []
		adjectives.append_array(e.get("adjectives", []))
		adjectives.append_array(e.get("adjectives_usually", []))
		for a in adjectives:
			if allowed.has(str(a)):
				return str(a)
	return ""


func aliases_of(kind_name: String) -> Array[String]:
	var out: Array[String] = []
	for a in kinds.get(kind_name, {}).get("aliases", []):
		out.append(str(a))
	return out


## Kinds whose name or typed words contain the word.
func find_by_word(word: String) -> Array[String]:
	var w := word.to_lower()
	var out: Array[String] = []
	for k in kinds:
		if k == w or k.contains(w) or aliases_of(k).has(w):
			out.append(k)
	out.sort()
	return out


## Kinds that exist as concrete things ("There is 1 pink backpack of holding.").
func concrete_kinds() -> Array[String]:
	var out: Array[String] = []
	for k in kinds:
		if int(kinds[k].get("count", 0)) > 0:
			out.append(k)
	out.sort()
	return out


func display_name_of(kind_name: String) -> String:
	var e: Dictionary = kinds.get(kind_name, {})
	var n: String = str(e.get("short_name", e.get("print_name", kind_name)))
	return n.substr(0, 1).to_upper() + n.substr(1)


## Creates a thing of this kind in `location` (room ID, container ID or "player").
func make_item(w: GameWorld, kind_name: String, location: String) -> ItemData:
	if not kinds.has(kind_name):
		return null
	var it := ItemData.new()
	it.id = w.next_item_id(kind_name.replace(" ", "_"))
	it.kind = kind_name
	it.display_name = display_name_of(kind_name)
	it.description = "A %s." % it.display_name.to_lower()
	for a in aliases_of(kind_name):
		it.aliases.append(a)
	it.location = location
	w.add_item(it)
	return it
