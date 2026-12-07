class_name SaveGame
extends RefCounted
## Saves and restores the dynamic world state as JSON (user://saves/<slot>.json).
## Static data (doors, descriptions, flags, trap and monster templates) is NOT saved;
## it is reloaded from the region files and the catalogs, so saves stay small and
## survive content edits. Not saved: barrier `condition` callables (debug barriers
## fall back to the normal enemy rule after loading).

const VERSION := 1
const SAVE_DIR := "user://saves"
const DEFAULT_SLOT := "quicksave"


static func sanitize(slot: String) -> String:
	var out := ""
	for c in slot.to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-":
			out += c
	return out if out != "" else DEFAULT_SLOT


static func slot_path(slot: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, sanitize(slot)]


static func list_slots() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".json"):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


static func write(slot: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	return true


## Returns an empty dictionary if the slot is missing or unreadable.
static func read(slot: String) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or int(parsed.get("version", 0)) != VERSION:
		return {}
	return parsed


# ------------------------------------------------------------------ capture

static func capture(w: GameWorld, region_key: String, seed_value: int) -> Dictionary:
	var rooms := {}
	for id in w.rooms:
		var r: RoomPiece = w.rooms[id]
		var ex := {}
		for d in r.exits:
			ex[str(d)] = r.exits[d]
		rooms[id] = {"pos": [r.pos.x, r.pos.y, r.pos.z], "visited": r.visited, "exits": ex}

	var items: Array = []
	for it: ItemData in w.items.values():
		if it is MonsterInstance or it is TrapInstance:
			continue                       # saved separately
		items.append({
			"id": it.id, "name": it.display_name, "description": it.description,
			"aliases": it.aliases, "portable": it.portable, "container": it.is_container,
			"open": it.is_open, "location": it.location, "listed": it.listed,
			"heal": it.heal, "cures": it.cures, "kind": it.kind, "worn": it.worn, "worn_seq": it.worn_seq,
		})

	var monsters: Array = []
	for m in w.monsters:
		monsters.append({
			"id": m.id, "template": m.data.id, "location": m.location, "difficulty": m.difficulty,
			"health": m.health, "sleep": m.sleep, "boredom": m.boredom, "scared": m.scared,
			"interested": m.interested, "hostile": m.hostile, "alive": m.alive, "time_alive": m.time_alive,
		})

	var traps: Array = []
	for t in w.traps:
		traps.append({
			"id": t.id, "kind": t.data.id, "room": t.room_id, "trigger": t.trigger, "direction": t.direction,
			"container": t.container_id, "armed": t.armed, "triggered": t.triggered, "expired": t.expired,
			"revealed": t.revealed, "reset_timer": t.reset_timer, "memory": t.memory,
		})

	var barriers: Array = []
	for b in w.barriers:
		barriers.append({"kind": b.kind, "room": b.room_id})

	return {
		"version": VERSION,
		"region_key": region_key,
		"seed_value": seed_value,
		"rng": {"seed": str(w.rng.seed), "state": str(w.rng.state)},
		"world": {
			"player_room": w.player_room, "start_room": w.start_room, "region_name": w.region_name,
			"hp": w.hp, "max_hp": w.max_hp, "stun": w.stun, "turn": w.turn, "game_over": w.game_over,
			"flags": w.flags, "intelligence": w.intelligence, "dexterity": w.dexterity,
			"confused": w.confused, "room_effects": w.room_effects, "pending_teleport": w.pending_teleport,
			"player_stealth": w.player_stealth, "combat_speed": w.combat_speed,
			"defeated_count": w.defeated_count, "monster_counter": w.monster_counter,
			"poison": w.poison, "item_counter": w.item_counter, "wear_counter": w.wear_counter,
			"trap_counter": w.trap_counter, "hidden_links": w.hidden_links, "portals": w.portals,
		},
		"rooms": rooms, "items": items, "monsters": monsters, "traps": traps, "barriers": barriers,
	}


# ------------------------------------------------------------------ restore

## `pieces` are freshly loaded (static data only, nothing placed yet). The rule
## systems (DefaultRules, MonsterSystem, TrapSystem) must already be registered
## and `w.monster_templates` must be filled.
static func restore(w: GameWorld, pieces: Array[RoomPiece], data: Dictionary) -> bool:
	var saved_rooms: Dictionary = data.get("rooms", {})
	if saved_rooms.is_empty():
		return false

	w.rooms.clear()
	for p in pieces:
		if not saved_rooms.has(p.id):
			p.placed = false
			continue
		var s: Dictionary = saved_rooms[p.id]
		var pos: Array = s["pos"]
		p.placed = true
		p.pos = Vector3i(int(pos[0]), int(pos[1]), int(pos[2]))
		p.visited = bool(s["visited"])
		p.exits.clear()
		for k in s["exits"]:
			p.exits[int(k)] = str(s["exits"][k])
		w.rooms[p.id] = p

	var sw: Dictionary = data["world"]
	w.player_room = sw["player_room"]
	if not w.rooms.has(w.player_room):
		return false
	w.start_room = sw["start_room"]
	w.region_name = sw["region_name"]
	w.hp = int(sw["hp"])
	w.max_hp = int(sw["max_hp"])
	w.stun = int(sw["stun"])
	w.turn = int(sw["turn"])
	w.game_over = bool(sw["game_over"])
	w.flags = sw["flags"]
	w.intelligence = int(sw["intelligence"])
	w.dexterity = int(sw["dexterity"])
	w.confused = int(sw["confused"])
	w.room_effects.clear()
	for room_id in sw["room_effects"]:
		var eff := {}
		for k in sw["room_effects"][room_id]:
			eff[k] = int(sw["room_effects"][room_id][k])
		w.room_effects[room_id] = eff
	w.pending_teleport = sw["pending_teleport"]
	w.player_stealth = int(sw["player_stealth"])
	w.combat_speed = float(sw["combat_speed"])
	w.defeated_count = int(sw["defeated_count"])
	w.poison = int(sw.get("poison", 0))
	w.item_counter = int(sw.get("item_counter", 0))
	w.wear_counter = int(sw.get("wear_counter", 0))
	w.monster_counter = int(sw["monster_counter"])
	w.trap_counter = int(sw["trap_counter"])
	w.hidden_links.clear()
	for l in sw["hidden_links"]:
		w.hidden_links.append(l)
	w.portals.clear()
	for p in sw["portals"]:
		w.portals.append(p)

	w.items.clear()
	w.monsters.clear()
	w.traps.clear()
	w.barriers.clear()

	for e in data.get("items", []):
		var it := ItemData.new()
		it.id = e["id"]
		it.display_name = e["name"]
		it.description = e["description"]
		for a in e["aliases"]:
			it.aliases.append(str(a))
		it.portable = bool(e["portable"])
		it.is_container = bool(e["container"])
		it.is_open = bool(e["open"])
		it.location = e["location"]
		it.listed = bool(e["listed"])
		it.heal = int(e.get("heal", 0))
		it.cures = str(e.get("cures", ""))
		it.kind = str(e.get("kind", ""))
		it.worn = bool(e.get("worn", false))
		it.worn_seq = int(e.get("worn_seq", 0))
		w.add_item(it)

	var templates := {}
	for t in w.monster_templates:
		templates[t.id] = t
	for e in data.get("monsters", []):
		if not templates.has(e["template"]):
			continue                       # template no longer exists: skip the monster
		var tpl: MonsterData = templates[e["template"]]
		var m := MonsterInstance.new()
		m.id = e["id"]
		m.data = tpl
		m.display_name = tpl.display_name
		m.description = tpl.description
		m.aliases = tpl.aliases.duplicate()
		m.portable = false
		m.location = e["location"]
		m.difficulty = int(e["difficulty"])
		m.health = int(e["health"])
		m.sleep = int(e["sleep"])
		m.boredom = int(e["boredom"])
		m.scared = int(e["scared"])
		m.interested = bool(e["interested"])
		m.hostile = bool(e["hostile"])
		m.alive = bool(e["alive"])
		m.time_alive = int(e["time_alive"])
		w.add_monster(m)

	var catalog := {}
	for td in TrapCatalog.all():
		catalog[td.id] = td
	for e in data.get("traps", []):
		if not catalog.has(e["kind"]):
			continue
		var td: TrapData = catalog[e["kind"]]
		var t := TrapInstance.new()
		t.id = e["id"]
		t.display_name = td.display_name
		t.aliases = td.aliases.duplicate()
		t.portable = false
		t.listed = false
		t.data = td
		t.room_id = e["room"]
		t.trigger = int(e["trigger"])
		t.direction = int(e["direction"])
		t.container_id = e["container"]
		t.armed = bool(e["armed"])
		t.triggered = bool(e["triggered"])
		t.expired = bool(e["expired"])
		t.reset_timer = int(e["reset_timer"])
		t.memory = int(e["memory"])
		w.traps.append(t)
		if bool(e["revealed"]):
			TrapSystem.reveal(w, t)

	for e in data.get("barriers", []):
		w.add_barrier(e["kind"], e["room"])

	# 64-bit values are stored as strings because JSON numbers lose precision.
	var rng: Dictionary = data.get("rng", {})
	if rng.has("seed"):
		w.rng.seed = int(str(rng["seed"]))
		w.rng.state = int(str(rng["state"]))
	return true
