class_name TestSceneTree extends SceneTree
## Headless test runner. Run from the project folder:
##   godot --headless --path . --import          (once, so global class names are known)
##   godot --headless --path . -s res://tests/run_tests.gd
## Exit code 0 = all checks passed, 1 = at least one failed.

var passed := 0
var failed := 0
var section := ""
var msgs: Array[String] = []
var order: Array[String] = []   # used by the rulebook test


func _initialize() -> void:
	test_dirs()
	test_rulebook()
	test_generator()
	test_universe()
	test_actions()
	test_barriers()
	test_traps()
	test_monsters()
	test_save_load()
	test_item_catalog()
	test_wardrobe()
	test_fuzz()
	print("")
	print("%d checks passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------------ helpers

func begin(title: String) -> void:
	section = title
	print("== %s" % title)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL [%s] %s" % [section, msg])


func said(fragment: String) -> bool:
	for m in msgs:
		if m.contains(fragment):
			return true
	return false


func wire(w: GameWorld) -> void:
	w.message.connect(func(t: String): msgs.append(t))


func register_systems(w: GameWorld) -> void:
	DefaultRules.register(w)
	w.monster_templates = DemoContent.monster_templates()
	MonsterSystem.register(w)
	TrapSystem.register(w)
	Wardrobe.register(w)


## Small single-region world without monsters or traps.
func make_demo_world(seed_value: int) -> GameWorld:
	var w := GameWorld.new()
	w.rng.seed = seed_value
	var pieces := RoomPiece.load_json("res://data/demo_region.json")
	var builder := RegionBuilder.new()
	builder.build(pieces, w.rng)
	var start := ""
	for p in pieces:
		if p.pinned:
			start = p.id
	w.setup(pieces, start)
	w.start_room = start
	w.region_name = "Dungeon"
	register_systems(w)
	wire(w)
	return w


## Whole world as built by main.gd (without the capsule intro).
func make_universe(seed_value: int) -> GameWorld:
	var w := GameWorld.new()
	w.rng.seed = seed_value
	var ub := UniverseBuilder.new()
	if not ub.build(w.rng):
		return null
	w.region_name = "Dungeon"
	w.setup(ub.pieces, "Dungeon12")
	w.start_room = "Dungeon12"
	w.apply_links(ub.links)
	w.setup_portals(ub.portals)
	register_systems(w)
	DemoContent.populate(w)
	DemoContent.spawn_monsters(w)
	wire(w)
	return w


func first_exit(w: GameWorld, room_id: String) -> int:
	for d in Dirs.ALL:
		if w.rooms[room_id].exits.has(d):
			return d
	return 0


func reachable(w: GameWorld, start: String) -> Dictionary:
	var seen := {start: true}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for d in w.rooms[cur].exits:
			var nxt: String = w.rooms[cur].exits[d]
			if w.rooms.has(nxt) and not seen.has(nxt):
				seen[nxt] = true
				queue.append(nxt)
	return seen


func template(id: String) -> MonsterData:
	for t in DemoContent.monster_templates():
		if t.id == id:
			return t
	return null


func make_trap(w: GameWorld, kind: String, room_id: String, trig: int, dir := 0, container := "") -> TrapInstance:
	var data: TrapData = null
	for d in TrapCatalog.all():
		if d.id == kind:
			data = d
	var t := TrapInstance.new()
	w.trap_counter += 1
	t.id = "trap_%d" % w.trap_counter
	t.display_name = data.display_name
	t.aliases = data.aliases.duplicate()
	t.portable = false
	t.listed = false
	t.data = data
	t.room_id = room_id
	t.trigger = trig
	t.direction = dir
	t.container_id = container
	w.traps.append(t)
	return t


func make_chest(w: GameWorld, room_id: String, id := "t_chest") -> ItemData:
	var c := ItemData.new()
	c.id = id
	c.display_name = "Test Chest"
	c.aliases = ["chest"]
	c.portable = false
	c.is_container = true
	c.location = room_id
	w.add_item(c)
	return c


# ------------------------------------------------------------------- tests

func test_dirs() -> void:
	begin("directions")
	check(Dirs.opposite(Dirs.N) == Dirs.S and Dirs.opposite(Dirs.E) == Dirs.W, "opposite of compass directions")
	check(Dirs.opposite(Dirs.UP) == Dirs.DOWN, "opposite of up")
	check(Dirs.vec(Dirs.N) == Vector2i(0, 1) and Dirs.vec(Dirs.W) == Vector2i(-1, 0), "direction vectors")
	check(Dirs.parse("north") == Dirs.N and Dirs.parse("süd") == Dirs.S and Dirs.parse("hoch") == Dirs.UP, "English and German words")
	check(Dirs.parse("banana") == 0, "unknown word is no direction")
	check(Dirs.label(Dirs.E) == "east" and Dirs.label(Dirs.DOWN) == "down", "labels are English")


func test_rulebook() -> void:
	begin("rulebook")
	var rb := Rulebook.new()
	var noop := func(_c): return false
	rb.add("a", noop, 0)
	rb.add("b", noop, 10)
	rb.add("c", noop, 0)
	check(",".join(rb.rule_names()) == "b,a,c", "priority first, then registration order (got %s)" % [rb.rule_names()])
	rb.add_before("a", "x", noop)
	rb.add_after("a", "y", noop)
	check(",".join(rb.rule_names()) == "b,x,a,y,c", "add_before / add_after (got %s)" % [rb.rule_names()])
	check(rb.remove("x") and not rb.has_rule("x"), "remove")
	check(not rb.remove("nope"), "removing an unknown rule returns false")
	order.clear()
	var rb2 := Rulebook.new()
	rb2.add("first", rule_first, 5)
	rb2.add("stop", rule_stop, 1)
	rb2.add("never", rule_never, 0)
	var stopped := rb2.run({})
	check(stopped and ",".join(order) == "first,stop", "a rule returning true stops the run (got %s)" % [order])


func rule_first(_c) -> bool:
	order.append("first")
	return false


func rule_stop(_c) -> bool:
	order.append("stop")
	return true


func rule_never(_c) -> bool:
	order.append("never")
	return false


func test_generator() -> void:
	begin("region generator")
	for rname in ["dungeon", "woods", "hotel", "mansion"]:
		var failures := 0
		for s in 15:
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var pieces := RoomPiece.load_json("res://data/regions/%s_region.json" % rname)
			var b := RegionBuilder.new()
			if not b.build(pieces, rng):
				failures += 1
				continue
			for p in pieces:
				if p.mandatory and not p.placed:
					failures += 1
				if not p.placed:
					continue
				for d in p.exits:
					var other := ""
					for q in pieces:
						if q.id == p.exits[d]:
							other = q.id
							check(q.exits.get(Dirs.opposite(d), "") == p.id, "%s seed %d: exit %s->%s is symmetric" % [rname, s, p.id, q.id])
					check(other != "", "%s: exit target exists" % rname)
				for f in p.forbidden:
					check(not b.grid.has(RegionBuilder.step(p.pos, f)), "%s seed %d: %s respects forbidden directions" % [rname, s, p.id])
		check(failures == 0, "%s builds in 15/15 seeds with all mandatory rooms (%d failures)" % [rname, failures])


func test_universe() -> void:
	begin("whole world")
	for s in 5:
		var w := make_universe(s)
		check(w != null, "seed %d: universe builds" % s)
		if w == null:
			continue
		var seen := reachable(w, "Dungeon12")
		var unreachable: Array[String] = []
		for r: RoomPiece in w.rooms.values():
			if ["Dungeon", "Woods", "Hotel", "Mansion"].has(r.region) and r.puzzle and not seen.has(r.id):
				unreachable.append(r.id)
		check(unreachable.is_empty(), "seed %d: all procedural rooms reachable from Dungeon12 (missing %s)" % [s, unreachable])
		check(w.portals.size() == 4, "seed %d: four portals" % s)
		for p in w.portals:
			check(w.rooms.has(p["room"]) and seen.has(p["room"]) or p["region"] == "School", "seed %d: portal room %s exists and is reachable" % [s, p["room"]])
		check(w.rooms["Stairwell01"].exits.get(Dirs.UP, "") == "Woods01", "seed %d: stairs Dungeon -> Woods" % s)
		check(w.rooms["Hotel01"].exits.get(Dirs.DOWN, "") == "Stairwell02", "seed %d: stairs Hotel -> Woods" % s)


func test_actions() -> void:
	begin("actions and parser")
	var w := make_demo_world(1)
	var p := CommandParser.new()
	var start := w.player_room
	var d := first_exit(w, start)
	check(d != 0, "start room has an exit")
	var dest: String = w.rooms[start].exits[d]

	p.execute(w, Dirs.label(d))
	check(w.player_room == dest and w.turn == 1, "walking through an exit moves the player and costs a turn")
	p.execute(w, "go " + Dirs.label(Dirs.opposite(d)))
	check(w.player_room == start, "'go <dir>' walks back")

	var blocked := 0
	for dd in Dirs.ALL:
		if not w.rooms[start].exits.has(dd):
			blocked = dd
	if blocked != 0:
		msgs.clear()
		p.execute(w, Dirs.label(blocked))
		check(w.player_room == start and said("can't go"), "a wall blocks the way")

	var lamp := ItemData.new()
	lamp.id = "t_lamp"
	lamp.display_name = "Test Lamp"
	lamp.aliases = ["lampe"]
	lamp.location = start
	w.add_item(lamp)
	p.execute(w, "take lamp")
	check(lamp.location == "player", "take")
	p.execute(w, "drop lamp")
	check(lamp.location == start, "drop")
	p.execute(w, "nimm lampe")
	check(lamp.location == "player", "German verb and alias work")
	msgs.clear()
	p.execute(w, "inventory")
	check(said("Test Lamp"), "inventory lists the lamp")

	var chest := make_chest(w, start)
	var gem := ItemData.new()
	gem.id = "t_gem"
	gem.display_name = "Test Gem"
	gem.location = chest.id
	w.add_item(gem)
	check(w.find_item(["gem"]) == null, "items in a closed container are not visible")
	p.execute(w, "open chest")
	check(chest.is_open and w.find_item(["gem"]) == gem, "opening a container reveals its contents")
	msgs.clear()
	p.execute(w, "open chest")
	check(said("already open"), "opening twice is refused")

	var herb := LootCatalog.make(w, "herb", "player")
	w.hp = 5
	p.execute(w, "use herb")
	check(w.hp == 9 and not w.items.has(herb.id), "healing herb heals 4 and is consumed")
	var vial := LootCatalog.make(w, "antidote", "player")
	w.poison = 5
	p.execute(w, "use antidote")
	check(w.poison == 0 and not w.items.has(vial.id), "antidote cures poison")
	msgs.clear()
	p.execute(w, "use lamp")
	check(said("can't use"), "ordinary items cannot be used")

	msgs.clear()
	p.execute(w, "xyzzy")
	check(said("don't know"), "unknown verb")
	msgs.clear()
	p.execute(w, "")
	check(said("enter a command"), "empty input")

	w.stun = 2
	var room_before := w.player_room
	var turn_before := w.turn
	msgs.clear()
	p.execute(w, Dirs.label(first_exit(w, room_before)))
	check(w.player_room == room_before and said("stuck") and w.turn == turn_before + 1, "stun blocks movement but costs a turn")


func test_barriers() -> void:
	begin("barriers")
	var w := make_demo_world(2)
	var p := CommandParser.new()
	var start := w.player_room
	var d := first_exit(w, start)
	var dest: String = w.rooms[start].exits[d]
	w.hp = 1000

	var b := w.add_barrier("vine", start)
	b.condition = func(_w, _b): return false
	msgs.clear()
	p.execute(w, Dirs.label(d))
	check(w.player_room == start and said("blocks the exit"), "a barrier in the room blocks leaving")
	w.barriers.clear()

	var ahead := w.add_barrier("door", dest)
	ahead.condition = func(_w, _b): return false
	msgs.clear()
	p.execute(w, Dirs.label(d))
	check(w.player_room == start and said("blocks the way"), "a barrier ahead blocks entering")
	ahead.condition = func(_w, _b): return true
	p.execute(w, "wait")
	check(w.barriers.is_empty(), "barrier opens when its condition holds")

	# default rule: stays while a hostile active monster is in the room
	var guard := MonsterSystem.create(w, template("guard"), start)
	guard.sleep = 0
	guard.interested = true
	w.add_barrier("bars", start)
	check(w.dangerous_in(start) == 1, "danger source counts the hunting monster")
	p.execute(w, "wait")
	check(w.barriers.size() == 1, "barrier stays closed while the monster hunts you")
	w.remove_monster(guard)
	p.execute(w, "wait")
	check(w.barriers.is_empty(), "barrier opens once the room is free of enemies")

	var sleeper := MonsterSystem.create(w, template("guard"), start)
	sleeper.sleep = 5
	check(w.dangerous_in(start) == 0, "sleeping or uninterested monsters are not dangerous")


func test_traps() -> void:
	begin("traps: catalog and placement")
	var ids := {}
	for d in TrapCatalog.all():
		check(not ids.has(d.id), "trap id %s is unique" % d.id)
		ids[d.id] = true
		check(not d.potential_triggers.is_empty(), "%s has at least one trigger" % d.id)
	var w := make_universe(3)
	var seen_kinds := {}
	for t in w.traps:
		var room: RoomPiece = w.rooms[t.room_id]
		check(not room.has_flag("untrappable") and t.room_id != "Dungeon12", "trap %s not in an untrappable or start room" % t.id)
		var key := "%s/%s" % [t.room_id, t.data.id]
		check(not seen_kinds.has(key), "no duplicate kind per room (%s)" % key)
		seen_kinds[key] = true
		if t.trigger == TrapData.Trigger.CLICK:
			check(w.items.has(t.container_id), "click trap %s has a container" % t.id)
		if t.trigger == TrapData.Trigger.WIRE or t.trigger == TrapData.Trigger.PRESSURE:
			check(room.exits.has(t.direction), "wire/pressure trap %s lies across a real exit" % t.id)
	for d in TrapCatalog.all():
		var n := 0
		for t in w.traps:
			if t.data.id == d.id:
				n += 1
		if d.pool_size > 0:
			check(n <= d.pool_size, "pool limit of %s respected (%d/%d)" % [d.id, n, d.pool_size])
	check(w.traps.size() > 10, "a world has plenty of traps (%d)" % w.traps.size())

	begin("traps: effects")
	for data in TrapCatalog.all():
		var w2 := make_demo_world(4)
		w2.hp = 100
		var room := w2.player_room
		var d := first_exit(w2, room)
		var trig: int = data.potential_triggers[0]
		var chest_id := ""
		if trig == TrapData.Trigger.CLICK:
			chest_id = make_chest(w2, room).id
		var t := make_trap(w2, data.id, room, trig, d, chest_id)
		var rat_room: String = w2.rooms[room].exits[d]
		var rat := MonsterSystem.create(w2, template("rat"), rat_room)
		rat.sleep = 10
		var monsters_before := w2.monsters.size()
		TrapSystem.trigger(w2, t)
		check(t.revealed and w2.items.has(t.id), "%s: becomes revealed and examinable after triggering" % data.id)
		match data.effect:
			"damage":
				check(w2.hp == 100 - data.damage, "%s: damage applied" % data.id)
			"stun":
				check(w2.stun >= data.stun_turns, "%s: stun applied" % data.id)
			"trip":
				check(w2.stun >= 1, "%s: trip applied" % data.id)
			"summon", "ambush":
				check(w2.monsters.size() == monsters_before + data.amount, "%s: monster summoned" % data.id)
			"fling":
				check(w2.pending_teleport != "" and w2.hp == 100 - data.damage, "%s: fling queued" % data.id)
			"slippery":
				check(w2.room_effects.has(room), "%s: floor is wet" % data.id)
			"confuse":
				check(w2.confused == data.amount, "%s: confusion applied" % data.id)
			"poison":
				check(w2.poison == data.amount, "%s: poison applied" % data.id)
				var hp_before := w2.hp
				w2.advance_turn()
				check(w2.hp == hp_before - 1, "%s: poison ticks" % data.id)
			"alarm":
				check(rat.sleep == 0 and rat.interested, "%s: nearby sleeper wakes and hunts" % data.id)
			"teleport":
				check(w2.pending_teleport != "" and w2.pending_teleport != room, "%s: teleport queued elsewhere" % data.id)

	begin("traps: triggering rules")
	var w3 := make_demo_world(5)
	var p := CommandParser.new()
	w3.hp = 100
	var start := w3.player_room
	var dir := first_exit(w3, start)
	var dest: String = w3.rooms[start].exits[dir]

	# known tripwire is always avoided
	var wire_trap := make_trap(w3, "tripwire", start, TrapData.Trigger.WIRE, dir)
	TrapSystem.reveal(w3, wire_trap)
	wire_trap.memory = 30
	p.execute(w3, Dirs.label(dir))
	check(w3.hp == 100 and w3.player_room == dest and wire_trap.armed, "a remembered tripwire is stepped over")
	p.execute(w3, Dirs.label(Dirs.opposite(dir)))
	# unknown tripwire with intelligence 2 always springs; reusable keeps armed
	wire_trap.revealed = false
	wire_trap.memory = 0
	w3.intelligence = 2
	p.execute(w3, Dirs.label(dir))
	check(w3.stun >= 1 and wire_trap.armed and wire_trap.memory > 0, "tripwire trips, stays armed and is remembered")
	w3.stun = 0
	p.execute(w3, Dirs.label(Dirs.opposite(dir)))
	w3.traps.clear()

	# pressure plate: known = avoided, unknown with dexterity 1 = triggered
	var plate := make_trap(w3, "spikes", start, TrapData.Trigger.PRESSURE, dir)
	plate.triggered = true
	p.execute(w3, Dirs.label(dir))
	check(w3.hp == 100 and plate.armed, "a known pressure plate is avoided")
	p.execute(w3, Dirs.label(Dirs.opposite(dir)))
	plate.triggered = false
	w3.dexterity = 1
	p.execute(w3, Dirs.label(dir))
	check(w3.hp == 100 - plate.data.damage and not plate.armed, "an unknown plate springs")
	p.execute(w3, Dirs.label(Dirs.opposite(dir)))
	w3.traps.clear()

	# entering from the trap's side also triggers
	w3.hp = 100
	var entering := make_trap(w3, "dart", dest, TrapData.Trigger.WIRE, Dirs.opposite(dir))
	w3.intelligence = 2
	p.execute(w3, Dirs.label(dir))
	check(w3.hp == 100 - entering.data.damage, "a wire across the entrance triggers when entering")
	p.execute(w3, Dirs.label(Dirs.opposite(dir)))
	w3.traps.clear()

	# click trap on a container
	w3.hp = 100
	var chest := make_chest(w3, w3.player_room, "t_chest2")
	var click := make_trap(w3, "dart", w3.player_room, TrapData.Trigger.CLICK, 0, chest.id)
	p.execute(w3, "open chest")
	check(w3.hp == 100 - click.data.damage and not click.armed, "opening a trapped container springs the trap")

	# sticky trap on arrival
	w3.hp = 100
	w3.stun = 0
	var glue := make_trap(w3, "glue", dest, TrapData.Trigger.STICKY)
	p.execute(w3, Dirs.label(dir))
	check(w3.player_room == dest and w3.stun > 0 and not glue.armed, "a sticky trap sets off on arrival")

	# reset
	var w4 := make_demo_world(6)
	var rt := make_trap(w4, "dart", w4.player_room, TrapData.Trigger.PRESSURE, first_exit(w4, w4.player_room))
	rt.data.reset_turns = 3
	TrapSystem.trigger(w4, rt)
	check(not rt.armed and rt.reset_timer == 3 and rt.revealed, "triggered trap starts its reset timer")
	for i in 3:
		w4.advance_turn()
	check(rt.armed and not rt.revealed and not w4.items.has(rt.id), "trap is armed and hidden again after the reset time")


func test_monsters() -> void:
	begin("monsters")
	var w := make_demo_world(7)
	w.hp = 10000
	var room := w.player_room
	var other := ""
	for id in w.rooms:
		if id != room:
			other = id
	var p := CommandParser.new()

	# stationary never moves, wanderers stay in the region
	var golem := MonsterSystem.create(w, template("golem"), other)
	golem.sleep = 0
	var slime := MonsterSystem.create(w, template("slime"), other)
	slime.sleep = 0
	var moved := false
	for i in 200:
		MonsterSystem.compute(w)
		if slime.location != other:
			moved = true
		check(w.rooms.has(slime.location), "wanderer stays on the map")
	check(golem.location == other, "stationary monster never moves")
	check(moved or w.rooms[other].exits.is_empty(), "wanderer eventually moves")

	# perception and danger
	var guard := MonsterSystem.create(w, template("guard"), room)
	guard.sleep = 0
	MonsterSystem.compute(w)
	check(guard.interested, "an awake hostile monster in your room notices you")
	check(MonsterSystem.dangerous_count(w, room) >= 1, "it counts as dangerous")
	var peaceful := MonsterSystem.create(w, template("cat"), room)
	peaceful.sleep = 0
	for i in 20:
		MonsterSystem.compute(w)
	check(not peaceful.interested and MonsterSystem.dangerous_count(w, room) >= 1, "peaceful monsters never hunt you")
	w.remove_monster(guard)
	w.remove_monster(peaceful)

	# regeneration
	var troll := MonsterSystem.create(w, template("troll"), other)
	troll.sleep = 0
	troll.health = 1
	for i in 5:
		MonsterSystem.compute(w)
	check(troll.health > 1, "regenerating monster heals while not hunting")

	# thief steals and returns the loot when defeated
	var lamp := ItemData.new()
	lamp.id = "t_lamp"
	lamp.display_name = "Test Lamp"
	lamp.location = "player"
	w.add_item(lamp)
	var thief := MonsterSystem.create(w, template("cutpurse"), room)
	thief.sleep = 0
	thief.interested = true
	for i in 100:
		if lamp.location != "player":
			break
		MonsterSystem._attack(w, thief)
	check(lamp.location == thief.id and thief.scared > 0 and not thief.interested, "thief takes an item and flees")
	MonsterSystem._on_defeated(w, thief)
	check(lamp.location == thief.location, "stolen item drops when the thief is defeated")

	# fleeing when badly hurt
	var rat := MonsterSystem.create(w, template("rat"), room)
	rat.sleep = 0
	rat.health = 6
	var ctx := {"world": w, "noun": rat, "free": false}
	for i in 40:
		if rat.scared > 0 or not rat.alive:
			break
		MonsterSystem._attack_carry(ctx)
	check(rat.scared > 0 or not rat.alive, "a hurt cave rat flees or dies")

	# loot on defeat, via the parser
	var g2 := MonsterSystem.create(w, template("golem"), room)
	g2.sleep = 0
	g2.health = 1
	for i in 60:
		if not g2.alive:
			break
		p.execute(w, "attack golem")
	check(not g2.alive and w.defeated_count >= 1, "the golem can be defeated")
	var found_gem := false
	for it in w.items_at(room):
		if it.display_name == "Glittering Gem":
			found_gem = true
	check(found_gem, "defeated monsters drop their loot")
	check(not w.monsters.has(g2), "defeated monsters are removed after the turn")

	# pathfinding consistency
	var ids: Array = w.rooms.keys()
	var ok := true
	for i in 30:
		var a: String = ids[w.rng.randi_range(0, ids.size() - 1)]
		var b: String = ids[w.rng.randi_range(0, ids.size() - 1)]
		var n := MonsterSystem.path_length(w, a, b)
		var dir := MonsterSystem.best_route(w, a, b)
		if a == b:
			ok = ok and n == 0 and dir == 0
		elif n > 0:
			ok = ok and dir != 0 and MonsterSystem.path_length(w, w.rooms[a].exits[dir], b) == n - 1
	check(ok, "best_route and path_length agree")

	# monsters respect barriers
	var d := first_exit(w, room)
	w.add_barrier("door", w.rooms[room].exits[d])
	check(not MonsterSystem._can_step(w, room, d), "monsters cannot step into a barrier room")


func zones_text(w: GameWorld, it: ItemData) -> String:
	return ",".join(Wardrobe.zones_of(w, it))


func test_wardrobe() -> void:
	begin("wardrobe")
	var c := ItemCatalog.load_all()
	var w := make_demo_world(9)
	w.item_catalog = c
	w.hp = 1000
	var p := CommandParser.new()

	var shirt := c.make_item(w, "shirt", "player")
	var jacket := c.make_item(w, "jacket", "player")
	var jeans := c.make_item(w, "jeans", "player")
	var sneakers := c.make_item(w, "sneakers", "player")
	var boots := c.make_item(w, "boots", "player")
	var chain_top := c.make_item(w, "chainmail top", "player")
	var dress := c.make_item(w, "ribbon dress", "player")
	check(zones_text(w, shirt) == "torso" and zones_text(w, jeans) == "waist,legs", "zones by name: shirt, jeans")
	check(zones_text(w, dress) == "torso,waist,legs" and zones_text(w, sneakers) == "feet", "zones by name: dress, sneakers")
	check(zones_text(w, c.make_item(w, "sword", "player")) == "hands", "zones by group: equippables use the hands")
	check(zones_text(w, c.make_item(w, "backpack of holding", "player")) == "back", "zones by group: bags go on the back")
	check(not Wardrobe.is_wearable(w, c.make_item(w, "bottle", "player")), "a bottle is not wearable")

	# layering: later items go on top, the outer layer blocks taking off the inner one
	p.execute(w, "wear shirt")
	p.execute(w, "put on jacket")
	check(shirt.worn and jacket.worn, "wear and 'put on' both work")
	check(Wardrobe.layer_of(w, shirt, "torso") == 1 and Wardrobe.layer_of(w, jacket, "torso") == 2, "layers follow the order of putting on")
	msgs.clear()
	p.execute(w, "worn")
	check(said("Jacket") and said("Shirt (hidden)"), "a dense jacket hides the shirt in the list")
	msgs.clear()
	p.execute(w, "remove shirt")
	check(shirt.worn and said("take off the jacket first"), "the jacket blocks removing the shirt")
	msgs.clear()
	p.execute(w, "drop jacket")
	check(jacket.location == "player" and said("take it off first"), "worn items cannot be dropped")
	msgs.clear()
	p.execute(w, "examine jacket")
	check(said("You are wearing it"), "examine mentions that it is worn")
	msgs.clear()
	p.execute(w, "inventory")
	check(said("Jacket (worn)"), "inventory marks worn items")
	p.execute(w, "take off jacket")
	p.execute(w, "ziehe shirt aus")
	check(not jacket.worn and not shirt.worn, "'take off' and German 'ziehe ... aus' work")
	check(Wardrobe.layer_of(w, shirt, "torso") == 0, "layer is 0 when not worn")

	# transparency: a sheer item does not hide what is below it
	p.execute(w, "wear shirt")
	p.execute(w, "wear chainmail top")
	check(Wardrobe.transparency(w, chain_top) == "sheer" and Wardrobe.is_visible(w, shirt), "a sheer top does not hide the shirt")
	p.execute(w, "remove chainmail top")
	p.execute(w, "remove shirt")

	# single-slot zones and hands capacity
	p.execute(w, "wear sneakers")
	msgs.clear()
	p.execute(w, "wear boots")
	check(sneakers.worn and not boots.worn and said("already wearing the sneakers"), "only one pair of shoes")
	var swords: Array[ItemData] = []
	for i in 3:
		var sw := c.make_item(w, "sword", "player")
		swords.append(sw)
	for sw in swords:
		msgs.clear()
		w.try_action("wear", sw)      # by item: all three swords have the same name
	check(Wardrobe.worn_in_zone(w, "hands").size() == 2, "two hands hold at most two items")

	# not carried / not wearable / already worn
	var hood := c.make_item(w, "hood", w.player_room)
	msgs.clear()
	p.execute(w, "wear hood")
	check(not hood.worn and said("carrying it first"), "you have to carry it first")
	var bottle := c.make_item(w, "bottle", "player")
	msgs.clear()
	p.execute(w, "wear bottle")
	check(not bottle.worn and said("can't wear"), "non-clothing cannot be worn")
	msgs.clear()
	p.execute(w, "wear sneakers")
	check(said("already wearing that"), "wearing something twice is refused")

	# totally exclusive items need and block all body layers
	for it in Wardrobe.worn_items(w):
		it.worn = false
		it.worn_seq = 0
	check(Wardrobe._totally_exclusive(w, dress), "the ribbon dress is totally exclusive (from the data)")
	p.execute(w, "wear shirt")
	msgs.clear()
	p.execute(w, "wear ribbon dress")
	check(not dress.worn and said("take off the shirt first"), "an exclusive item needs an empty body")
	p.execute(w, "remove shirt")
	p.execute(w, "wear ribbon dress")
	msgs.clear()
	p.execute(w, "wear jeans")
	check(dress.worn and not jeans.worn and said("leaves no room"), "an exclusive item leaves no room for others")
	p.execute(w, "remove ribbon dress")

	# defense and attack bonus from materials
	for it in Wardrobe.worn_items(w):
		it.worn = false
		it.worn_seq = 0
	check(Wardrobe.defense(w) == 0 and Wardrobe.attack_bonus(w) == 0, "nothing worn: no bonuses")
	p.execute(w, "wear chainmail top")
	check(Wardrobe.defense(w) == 2, "a metal top gives defense 2 (got %d)" % Wardrobe.defense(w))
	p.execute(w, "wear boots")
	check(Wardrobe.defense(w) == 3, "leather boots add 1 (got %d)" % Wardrobe.defense(w))
	p.execute(w, "wear sword")
	check(Wardrobe.attack_bonus(w) == 3, "a metal melee item gives attack bonus 3 (got %d)" % Wardrobe.attack_bonus(w))

	# thieves cannot take worn items
	var only_worn := make_demo_world(10)
	only_worn.item_catalog = c
	only_worn.hp = 100000
	var t_shirt := c.make_item(only_worn, "shirt", "player")
	CommandParser.new().execute(only_worn, "wear shirt")
	var thief := MonsterSystem.create(only_worn, template("cutpurse"), only_worn.player_room)
	thief.sleep = 0
	thief.interested = true
	for i in 80:
		MonsterSystem._attack(only_worn, thief)
	check(t_shirt.worn and t_shirt.location == "player" and thief.scared == 0, "a thief cannot snatch a worn shirt")

	# save and load keep what is worn, in order
	var w2 := GameWorld.new()
	register_systems(w2)
	w2.item_catalog = c
	p.execute(w, "wear sneakers")
	var parsed = JSON.parse_string(JSON.stringify(SaveGame.capture(w, "Demo (neutral)", 1)))
	check(SaveGame.restore(w2, RoomPiece.load_json("res://data/demo_region.json"), parsed), "restore with worn items")
	var same := true
	for it in Wardrobe.worn_items(w):
		same = same and w2.items.has(it.id) and w2.items[it.id].worn and w2.items[it.id].worn_seq == it.worn_seq
	check(same and Wardrobe.worn_items(w2).size() == Wardrobe.worn_items(w).size(), "worn items and their order survive save and load")
	check(w2.wear_counter == w.wear_counter, "the wear counter survives")


func snapshot(w: GameWorld) -> Dictionary:
	var items := {}
	for it: ItemData in w.items.values():
		items[it.id] = [it.location, it.is_open, it.display_name]
	var mons := {}
	for m in w.monsters:
		mons[m.id] = [m.location, m.health, m.sleep, m.interested, m.alive, m.scared, m.difficulty]
	var traps := {}
	for t in w.traps:
		traps[t.id] = [t.armed, t.triggered, t.revealed, t.reset_timer, t.memory, t.room_id, t.direction, t.trigger]
	var exits := {}
	for r: RoomPiece in w.rooms.values():
		exits[r.id] = [r.exits.duplicate(), r.visited, r.pos]
	var barriers := []
	for b in w.barriers:
		barriers.append([b.kind, b.room_id])
	return {
		"room": w.player_room, "hp": w.hp, "turn": w.turn, "stun": w.stun, "poison": w.poison,
		"confused": w.confused, "items": items, "monsters": mons, "traps": traps, "exits": exits,
		"barriers": barriers, "effects": w.room_effects.duplicate(true), "flags": w.flags.duplicate(),
	}


func test_save_load() -> void:
	begin("save and load")
	check(SaveGame.sanitize("My Save/../x!") == "mysavex" and SaveGame.sanitize("") == SaveGame.DEFAULT_SLOT, "slot names are sanitised")
	for s in 3:
		var w := make_universe(100 + s)
		var p := CommandParser.new()
		var rn := RandomNumberGenerator.new()
		rn.seed = s
		w.hp = 1000
		for i in 60:
			var cmd: Array = ["north", "east", "south", "west", "look", "wait", "up", "down"]
			p.execute(w, cmd[rn.randi_range(0, cmd.size() - 1)])
			if i % 15 == 0:
				var ids: Array = w.rooms.keys()
				w.teleport(ids[rn.randi_range(0, ids.size() - 1)])
		w.add_barrier("vine", w.player_room)
		w.poison = 3
		var before := snapshot(w)

		var data := SaveGame.capture(w, "Whole World", 100 + s)
		var json := JSON.stringify(data)
		var parsed = JSON.parse_string(json)
		check(typeof(parsed) == TYPE_DICTIONARY, "seed %d: save data survives JSON" % s)

		var w2 := GameWorld.new()
		var ub := UniverseBuilder.new()
		ub.load_static()
		register_systems(w2)
		var ok := SaveGame.restore(w2, ub.pieces, parsed)
		check(ok, "seed %d: restore succeeds" % s)
		var after := snapshot(w2)
		for key in before:
			check(before[key] == after[key], "seed %d: '%s' is identical after load" % [s, key])
		var a := [w.rng.randi(), w.rng.randi(), w.rng.randi()]
		var b := [w2.rng.randi(), w2.rng.randi(), w2.rng.randi()]
		check(str(a) == str(b), "seed %d: random number generator continues identically" % s)

		var slot := "zz_test_slot"
		check(SaveGame.write(slot, data), "seed %d: write to disk" % s)
		check(not SaveGame.read(slot).is_empty() and SaveGame.list_slots().has(slot), "seed %d: read back and listed" % s)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.slot_path(slot)))
	check(SaveGame.read("zz_does_not_exist").is_empty(), "missing slot gives an empty result")


func test_item_catalog() -> void:
	begin("item catalog")
	var c := ItemCatalog.load_all()
	check(c.kinds.size() > 300, "catalog has plenty of kinds (%d)" % c.kinds.size())
	for g in ["Skirts", "Equippables", "Dresses", "Clothing", "Bags of Holding", "Drinks"]:
		check(c.groups.has(g) and not c.groups[g].is_empty(), "group %s is loaded" % g)

	var bad := 0
	for k in c.kinds:
		var chain := c.ancestors(k)
		if chain.size() >= ItemCatalog.MAX_DEPTH or chain.has(k):
			bad += 1
		for a in c.aliases_of(k):
			if a != a.to_lower():
				bad += 1
	check(bad == 0, "parent chains are acyclic and aliases are lower case (%d problems)" % bad)

	# inheritance (values taken from the converted Inform sources)
	check(c.has_kind("sword") and c.is_a("sword", "equippable") and c.is_a("sword", "clothing"), "sword -> equippable -> clothing")
	check(",".join(c.ancestors("sword").slice(0, 3)) == "equippable,clothing,wearthing", "ancestor order is nearest first (%s)" % [c.ancestors("sword")])
	check(c.number("sword", "default-soak-limit") == 5, "a number is inherited from the nearest ancestor (equippable: 5, not clothing: 10)")
	check(c.number("clothing", "default-soak-limit") == 10, "the base kind keeps its own value")
	check(c.number("miniskirt", "skirt-length") == 4 and c.number("skirt", "skirt-length") == 5, "a specific value overrides the inherited one")
	check(c.field_names("sword").has("charge"), "number fields are listed")
	check(c.has_adjective("sword", "metal") and c.has_adjective("sword", "dense"), "own and inherited adjectives")
	check(c.enum_values("sword", "clothing-material").has("metal"), "enumerated properties are inherited")
	check(c.number("can", "doses") == 1, "numbers on a concrete kind")
	check(not c.concrete_kinds().is_empty(), "concrete kinds exist")
	check(c.number("no such kind", "x", 7) == 7 and not c.flag("no such kind", "x") and c.ancestors("no such kind").is_empty(), "unknown kinds fall back to defaults")
	check(c.find_by_word("sword").has("sword"), "find_by_word finds kinds by name")

	# explicit words must not appear anywhere in the exported names
	var leaks: Array[String] = []
	for k in c.kinds:
		var text := JSON.stringify(c.kinds[k]).to_lower()
		for word in ["fuck", "slut", "dildo", "diaper", "semen", "condom", "tentacle", "bondage"]:
			if text.contains(word):
				leaks.append("%s:%s" % [k, word])
	check(leaks.is_empty(), "no explicit words in the exported data (%s)" % [leaks.slice(0, 5)])

	# creating items, typing their names, save/load keeps the kind
	var w := make_demo_world(8)
	w.item_catalog = c
	var sword := c.make_item(w, "sword", w.player_room)
	check(sword != null and sword.kind == "sword" and sword.display_name != "", "make_item creates a thing of the kind")
	check(c.make_item(w, "no such kind", "player") == null, "make_item refuses unknown kinds")
	var p := CommandParser.new()
	p.execute(w, "take sword")
	check(sword.location == "player", "catalog items can be taken by their typed word")
	var data := SaveGame.capture(w, "Demo (neutral)", 1)
	var parsed = JSON.parse_string(JSON.stringify(data))
	var w2 := GameWorld.new()
	register_systems(w2)
	var pieces := RoomPiece.load_json("res://data/demo_region.json")
	check(SaveGame.restore(w2, pieces, parsed), "restore with catalog items")
	check(w2.items.has(sword.id) and w2.items[sword.id].kind == "sword", "the kind of an item survives save and load")


func check_invariants(w: GameWorld, label: String) -> void:
	check(w.rooms.has(w.player_room), "%s: player is in a real room" % label)
	check(w.hp <= w.max_hp and w.stun >= 0 and w.poison >= 0, "%s: sane player values" % label)
	for r: RoomPiece in w.rooms.values():
		for d in r.exits:
			check(w.rooms.has(r.exits[d]), "%s: exit of %s points to a real room" % [label, r.id])
	for it: ItemData in w.items.values():
		var loc := it.location
		check(loc == "player" or w.rooms.has(loc) or w.items.has(loc), "%s: item %s has a valid location (%s)" % [label, it.id, loc])
	for m in w.monsters:
		check(w.rooms.has(m.location) and w.items.has(m.id), "%s: monster %s is on the map" % [label, m.id])
	if w.item_catalog != null:
		var seqs := {}
		for it in Wardrobe.worn_items(w):
			check(it.location == "player", "%s: worn item %s is carried" % [label, it.id])
			check(not seqs.has(it.worn_seq), "%s: worn order is unique" % label)
			seqs[it.worn_seq] = true
		for z in Wardrobe.CAPACITY:
			check(Wardrobe.worn_in_zone(w, z).size() <= int(Wardrobe.CAPACITY[z]), "%s: capacity of %s respected" % [label, z])
		for z in Wardrobe.LAYERED:
			check(Wardrobe.worn_in_zone(w, z).size() <= Wardrobe.MAX_LAYERS, "%s: layers in %s limited" % [label, z])


func test_fuzz() -> void:
	begin("random play (invariants)")
	var verbs := ["north", "east", "south", "west", "up", "down", "look", "wait", "map", "inventory", "flee", "portal",
		"portal hotel", "portal dungeon", "take", "open", "use", "attack", "drop", "examine", "wear", "remove", "worn"]
	for s in 4:
		var w := make_universe(200 + s)
		var p := CommandParser.new()
		var rn := RandomNumberGenerator.new()
		rn.seed = 900 + s
		w.item_catalog = ItemCatalog.load_all()
		for kind_name in ["shirt", "jacket", "jeans", "sneakers", "boots", "sword", "tanto", "hood", "dress", "chainmail top", "ribbon dress", "backpack of holding"]:
			w.item_catalog.make_item(w, kind_name, "player")
		var steps := 0
		for i in 400:
			if w.game_over:
				break
			steps += 1
			var verb: String = verbs[rn.randi_range(0, verbs.size() - 1)]
			if ["take", "open", "use", "attack", "drop", "examine", "wear", "remove"].has(verb):
				var vis := w.visible_items()
				if not vis.is_empty():
					verb += " " + vis[rn.randi_range(0, vis.size() - 1)].display_name.to_lower()
			p.execute(w, verb)
			if i % 40 == 0:
				var ids: Array = w.rooms.keys()
				w.teleport(ids[rn.randi_range(0, ids.size() - 1)])
			if i % 10 == 0:
				check_invariants(w, "seed %d step %d" % [200 + s, i])
		check_invariants(w, "seed %d end" % (200 + s))
		check(steps > 20, "seed %d: ran %d steps (game over: %s)" % [200 + s, steps, w.game_over])
