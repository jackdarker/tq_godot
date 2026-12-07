class_name GameWorld
extends RefCounted
## World state + action pipeline (Inform: check -> carry out -> report, then
## "every turn"). All rules hang on rulebooks so that systems (traps,
## monsters, status effects ...) can plug in modularly later.

signal message(text: String)
signal save_requested(slot: String)
signal load_requested(slot: String)

var rng := RandomNumberGenerator.new()
var debug := false
var region_name := "Dungeon"
var rooms: Dictionary = {}        ## id -> RoomPiece (placed only)
var items: Dictionary = {}        ## id -> ItemData
var traps: Array[TrapInstance] = []
var player_room := ""
var hp := 10
var max_hp := 10
var stun := 0                     ## turns the player remains stuck
var turn := 0
var game_over := false
var start_room := ""                       ## target of the capsule button (first play room)
var flags: Dictionary = {"school_open": true, "extra_zone_open": false}
var portals: Array[Dictionary] = []        ## {id, room, region, covered}

const PORTAL_WORDS := {
	"dungeon": "Dungeon", "kerker": "Dungeon", "hotel": "Hotel",
	"mansion": "Mansion", "villa": "Mansion",
	"school": "School", "schule": "School", "akademie": "School", "academy": "School",
	"extra": "Predicament", "zone": "Predicament",
}
const REGION_LABELS := {
	"Dungeon": "Dungeon", "Hotel": "Hotel", "Mansion": "Mansion",
	"School": "Academy", "Predicament": "Extra Credit Zone",
}

var monsters: Array[MonsterInstance] = []
var monster_counter := 0
var player_stealth := 0                    ## lowers the chance of being noticed (20 % each)
var combat_speed := 1.0                    ## scales monster health (original: combatSpeed)
var defeated_count := 0
var poison := 0                            ## turns of poison left (1 damage per turn)
var item_catalog: ItemCatalog = null       ## optional: kinds converted from the Inform extensions
var wear_counter := 0                      ## counts put-on actions (layer order)
var item_counter := 0                      ## for unique IDs of generated items

var trap_counter := 0
var intelligence := 10                     ## roll attributes for trap tests (original: attributes of the player)
var dexterity := 10
var confused := 0                          ## turns in which movement often goes in the wrong direction
var room_effects: Dictionary = {}          ## room ID -> {"slippery": turns}
var pending_teleport := ""                 ## applied after the action (e.g. catapult trap)
var monster_templates: Array[MonsterData] = []

var barriers: Array[Barrier] = []
var danger_sources: Array[Callable] = []   ## (world, room_id) -> number of dangerous enemies
var hidden_links: Array[Dictionary] = []   ## connections that only come into being when a room is entered

var rulebooks: Dictionary = {}
var turn_rules := Rulebook.new()  ## "Every turn" rules


func say(text: String) -> void:
	message.emit(text)


func setup(pieces: Array[RoomPiece], start_id: String) -> void:
	rooms.clear()
	for p in pieces:
		if p.placed:
			rooms[p.id] = p
	player_room = start_id
	rooms[start_id].visited = true


func rb(kind: String, action: String) -> Rulebook:
	var key := kind + ":" + action
	if not rulebooks.has(key):
		rulebooks[key] = Rulebook.new()
	return rulebooks[key]


func current_room() -> RoomPiece:
	return rooms[player_room]


# ------------------------------------------------------------- Portals

func setup_portals(data: Array) -> void:
	for p in data:
		if not rooms.has(p["room"]):
			continue
		portals.append(p)
		var it := ItemData.new()
		it.id = "portal_" + str(p["id"])
		it.display_name = "Warp Portal"
		var wall: String = {"north": "north wall", "east": "east wall", "south": "south wall", "west": "west wall"}.get(str(p["covered"]), "Wand")
		it.description = "A huge, swirling green portal in the %s. It takes you to another part of the world. (Command: portal)" % wall
		it.aliases = ["portal", "wpo"]
		it.portable = false
		it.location = p["room"]
		add_item(it)


func portal_here() -> Dictionary:
	for p in portals:
		if p["room"] == player_room:
			return p
	return {}


## Region -> {label, room}. Hotel and Mansion are only usable after their
## portal room has been discovered (like "location of hotel portal is discovered").
func portal_options() -> Dictionary:
	var out := {}
	var here := portal_here()
	if here.is_empty():
		return out
	var cur := current_room().region
	for p in portals:
		var region: String = p["region"]
		if region == cur:
			continue
		var open := true
		match region:
			"School": open = bool(flags.get("school_open", true))
			"Hotel", "Mansion": open = rooms[p["room"]].visited
		if open:
			out[region] = {"label": REGION_LABELS.get(region, region), "room": p["room"]}
	if here["region"] == "School" and bool(flags.get("extra_zone_open", false)) and rooms.has("Predicament01"):
		out["Predicament"] = {"label": REGION_LABELS["Predicament"], "room": "Predicament01"}
	return out


func teleport(room_id: String) -> void:
	player_room = room_id
	rooms[room_id].visited = true
	on_enter(room_id)


# ------------------------------------------------------------- Monsters

func add_monster(m: MonsterInstance) -> void:
	monsters.append(m)
	add_item(m)


func remove_monster(m: MonsterInstance) -> void:
	monsters.erase(m)
	items.erase(m.id)


# ------------------------------------------------- Barriers, links

func dangerous_in(room_id: String) -> int:
	var n := 0
	for c in danger_sources:
		n += int(c.call(self, room_id))
	return n


func add_barrier(kind: String, room_id: String) -> Barrier:
	var b := Barrier.create(kind, room_id)
	barriers.append(b)
	return b


func barrier_in(room_id: String) -> Barrier:
	for b in barriers:
		if b.room_id == room_id:
			return b
	return null


## Entries: {from, dir, to, reveal_on_enter?}. Without reveal_on_enter the
## exit is set immediately (one-way; the counterpart is its own entry).
func apply_links(links: Array) -> void:
	for l in links:
		if l.get("reveal_on_enter", "") != "":
			hidden_links.append(l)
		else:
			_apply_link(l)


func _apply_link(l: Dictionary) -> void:
	var d := Dirs.parse(str(l["dir"]))
	if d == 0 or not rooms.has(l["from"]) or not rooms.has(l["to"]):
		return
	rooms[l["from"]].exits[d] = l["to"]


## Called after the player has entered a room.
func on_enter(room_id: String) -> void:
	for l in hidden_links.duplicate():
		if l["reveal_on_enter"] == room_id:
			_apply_link(l)
			hidden_links.erase(l)


# ---------------------------------------------------------------- Objects

func next_item_id(prefix: String) -> String:
	item_counter += 1
	return "%s_%d" % [prefix, item_counter]


func add_item(it: ItemData) -> void:
	items[it.id] = it


func items_at(loc: String) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it: ItemData in items.values():
		if it.location == loc:
			out.append(it)
	return out


func containers_in(room_id: String) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it in items_at(room_id):
		if it.is_container:
			out.append(it)
	return out


func is_trapped_container(item_id: String) -> bool:
	for t in traps:
		if t.trigger == TrapData.Trigger.CLICK and t.container_id == item_id:
			return true
	return false


## Everything the player may refer to (room, open containers, inventory).
func visible_items() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it in items_at(player_room):
		out.append(it)
		if it.is_container and it.is_open:
			out.append_array(items_at(it.id))
	out.append_array(items_at("player"))
	return out


func find_item(words: Array[String]) -> ItemData:
	for it in visible_items():
		var nw := it.name_words()
		var ok := true
		for w in words:
			if not nw.has(w):
				ok = false
				break
		if ok:
			return it
	return null


# ---------------------------------------------------------------- Actions

func try_action(action: String, noun: ItemData = null, dir: int = 0, second: ItemData = null, arg := "") -> void:
	if game_over:
		return
	var ctx := {
		"world": self, "action": action, "noun": noun, "dir": dir,
		"second": second, "arg": arg, "free": false, "cost": false,
	}
	if rb("check", action).run(ctx):
		if ctx["cost"]:
			advance_turn()
		return
	rb("carry_out", action).run(ctx)
	rb("report", action).run(ctx)
	if not ctx["free"]:
		advance_turn()


func advance_turn() -> void:
	if game_over:
		return
	if pending_teleport != "":
		teleport(pending_teleport)
		pending_teleport = ""
		say(describe_room())
	turn += 1
	turn_rules.run({"world": self})
	if hp <= 0:
		game_over = true
		say("[color=red]Your strength fails. The game is over.[/color]")


func trigger_trap(t: TrapInstance) -> void:
	TrapSystem.trigger(self, t)


# ---------------------------------------------------------------- Output

func describe_room() -> String:
	var r := current_room()
	var s := "[b]%s[/b]" % r.display_name
	if r.description != "":
		s += "\n" + r.description
	var ex: Array[String] = []
	for d in Dirs.ALL_EXITS:
		if r.exits.has(d):
			ex.append(Dirs.label(d))
	s += "\n[color=gray]Exits: %s[/color]" % (", ".join(ex) if not ex.is_empty() else "none")
	for t in traps:                          # revealed traps describe the surroundings
		if t.revealed and t.room_id == player_room and t.environment_line() != "":
			s += "\n" + t.environment_line()
	var names: Array[String] = []
	for it in items_at(player_room):
		if it.listed:
			names.append(it.display_name)
	if not names.is_empty():
		s += "\nHere: " + ", ".join(names)
	return s


func map_ascii() -> String:
	var cells := {}     # Vector2i -> character
	var link_e := {}    # connection to the east
	var link_s := {}    # connection to the south
	var level := current_room().pos.z
	for r: RoomPiece in rooms.values():
		if r.visited and r.pos.z == level:
			cells[r.cell()] = "@" if r.id == player_room else "o"
	for r: RoomPiece in rooms.values():
		if not r.visited or r.pos.z != level:
			continue
		var c := r.cell()
		for d in r.exits:
			var nb: RoomPiece = rooms[r.exits[d]]
			var nc := nb.cell()
			if not cells.has(nc):
				cells[nc] = "·"
			match d:
				Dirs.E: link_e[c] = true
				Dirs.W: link_e[nc] = true
				Dirs.S: link_s[c] = true
				Dirs.N: link_s[nc] = true
	if cells.is_empty():
		return ""
	var minx := 999
	var maxx := -999
	var miny := 999
	var maxy := -999
	for c: Vector2i in cells:
		minx = mini(minx, c.x)
		maxx = maxi(maxx, c.x)
		miny = mini(miny, c.y)
		maxy = maxi(maxy, c.y)
	var lines: Array[String] = []
	for y in range(maxy, miny - 1, -1):
		var l1 := ""
		var l2 := ""
		for x in range(minx, maxx + 1):
			var c := Vector2i(x, y)
			l1 += str(cells.get(c, " ")) + ("-" if link_e.has(c) else " ")
			l2 += ("|" if link_s.has(c) else " ") + " "
		lines.append(l1)
		lines.append(l2)
	return "\n".join(lines)
