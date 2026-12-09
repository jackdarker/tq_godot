class_name DemoContent
extends RefCounted
## Neutral sample content to test the generator, traps and rules.
## Hook the real content (objects, monsters, traps) in here later.


static func _item(id: String, label: String, desc: String, loc: String, aliases: Array[String] = [],
		portable := true, container := false) -> ItemData:
	var it := ItemData.new()
	it.id = id
	it.display_name = label
	it.description = desc
	it.location = loc
	it.aliases = aliases
	it.portable = portable
	it.is_container = container
	return it


## Start room of the capsule (Static Rooms.i7x): one button, nothing else.
static func add_capsule(w: GameWorld) -> void:
	w.rooms["Capsule"].description = "A small metal chamber with nothing but a big red button."
	w.add_item(_item("big_red_button", "Big Red Button",
			"Above the button it says \"Power On\". There seems to be only one thing to do ...",
			"Capsule", ["knopf", "button", "taste"], false))


static func _monster(id: String, label: String, desc: String, regions: Array[String],
		aliases: Array[String] = [], airborne := false, max_sleep := 0, hostile := true) -> MonsterData:
	var d := MonsterData.new()
	d.id = id
	d.display_name = label
	d.description = desc
	d.regions = regions
	d.aliases = aliases
	d.airborne = airborne
	d.max_sleep = max_sleep
	d.hostile = hostile
	return d


## Neutral sample monsters. Real monsters from Monster/*.i7x will go here later.
static func monster_templates() -> Array[MonsterData]:
	var out: Array[MonsterData] = []
	out.append(_monster("guard", "Guard", "A heavily armored guard with tired eyes.", ["Dungeon"], ["guard", "sentry", "posten", "wache"], false, 8))
	out.append(_monster("slime", "Slime", "A wobbling lump of green goo.", ["Dungeon", "Woods"], ["slime", "goo", "blob", "schleim", "klumpen"]))
	out.append(_monster("bat", "Giant Bat", "A bat with the wingspan of a dining table.", ["Dungeon", "Woods"], ["bat", "giant", "fledermaus"], true, 4))
	out.append(_monster("strangler", "Vine Strangler", "A tangle of twitching vines.", ["Woods"], ["vines", "vine", "strangler", "ranken", "würger"]))
	out.append(_monster("poltergeist", "Poltergeist", "A flickering shape that shifts the furniture around.", ["Mansion"], ["ghost", "spirit", "geist", "schemen"], true, 6))
	out.append(_monster("security", "Security Guard", "A broad-shouldered man in a suit with an earpiece.", ["Hotel"], ["security", "suit", "mann"], false, 6))
	out.append(_monster("hermit", "Hermit", "An old man muttering peacefully to himself.", ["Dungeon", "Woods", "Hotel", "Mansion"], ["hermit", "man", "old", "mann", "alter"], false, 0, false))

	var golem := _monster("golem", "Stone Golem", "A hulking figure of fitted stone blocks.", ["Dungeon"], ["golem", "statue", "stone"], false, 10)
	golem.raw_difficulty = 9
	golem.stationary = true
	golem.armor = 3
	golem.power = 2
	golem.loot = ["gem"]
	out.append(golem)

	var rat := _monster("rat", "Cave Rat", "A rat the size of a terrier, all teeth and twitching whiskers.", ["Dungeon", "Woods"], ["rat", "rats", "ratte"])
	rat.raw_difficulty = 3
	rat.speed = 2
	rat.flee_below = 0.4
	rat.loot = ["scrap"]
	out.append(rat)

	var thief := _monster("cutpurse", "Cutpurse", "A hooded figure with quick fingers and quicker feet.", ["Dungeon", "Hotel", "Mansion"], ["thief", "cutpurse", "dieb"])
	thief.raw_difficulty = 5
	thief.steals = true
	thief.loot = ["coins"]
	out.append(thief)

	var troll := _monster("troll", "Moss Troll", "A lumbering heap of moss-covered muscle.", ["Woods"], ["troll", "moss"])
	troll.raw_difficulty = 10
	troll.regen = 2
	troll.armor = 1
	troll.power = 1
	troll.loot = ["herb"]
	out.append(troll)

	var wisp := _monster("wisp", "Will-o'-Wisp", "A bobbing ball of pale light.", ["Woods", "Mansion"], ["wisp", "light", "irrlicht"], true)
	wisp.raw_difficulty = 4
	wisp.speed = 2
	wisp.flee_below = 0.3
	wisp.loot = ["antidote"]
	out.append(wisp)

	var armor := _monster("armor", "Animated Armor", "An empty suit of armor that creaks whenever you look away.", ["Mansion"], ["armor", "armour", "suit", "rüstung"], false, 20)
	armor.raw_difficulty = 8
	armor.stationary = true
	armor.armor = 2
	armor.loot = ["dagger"]
	out.append(armor)

	var bouncer := _monster("bouncer", "Bouncer", "A mountain of a man in a tight black shirt.", ["Hotel"], ["bouncer", "man", "türsteher"], false, 4)
	bouncer.power = 2
	bouncer.armor = 1
	bouncer.loot = ["potion"]
	out.append(bouncer)

	var cat := _monster("cat", "Stray Cat", "A scruffy cat that watches you with one half-closed eye.", ["Dungeon", "Hotel", "Mansion"], ["cat", "katze"], false, 0, false)
	cat.raw_difficulty = 2
	cat.speed = 2
	out.append(cat)

	# Only appears through the Mimic Chest trap, never by random spawning.
	var mimic := _monster("mimic", "Mimic", "A chest with far too many teeth.", ["Dungeon", "Mansion"], ["mimic", "teeth"])
	mimic.raw_difficulty = 8
	mimic.stationary = true
	mimic.power = 3
	mimic.armor = 1
	mimic.random_spawn = false
	mimic.loot = ["gem", "coins"]
	out.append(mimic)

	return out


## "Set Up Monsters": distribute a few monsters per region that are allowed to live there.
static func spawn_monsters(w: GameWorld) -> void:
	var counts := {"Dungeon": 5, "Woods": 4, "Hotel": 5, "Mansion": 5}
	var regions := {}
	for r: RoomPiece in w.rooms.values():
		if r.puzzle and not ["School", "Predicament", "Static"].has(r.region):
			regions[r.region] = true
	var templates := monster_templates()
	for region in regions:
		var key: String = region if region != "" else w.region_name
		var usable: Array[MonsterData] = []
		for t in templates:
			if t.regions.has(key) and t.random_spawn:
				usable.append(t)
		if usable.is_empty():
			continue
		for _i in counts.get(key, 3):
			MonsterSystem.spawn(w, usable[w.rng.randi_range(0, usable.size() - 1)], region)


static func populate(w: GameWorld) -> void:
	var start: RoomPiece = w.current_room()
	# Traps and chests only in real play rooms of the random regions, not in
	# special rooms, the school, the Predicament world or "untrappable" rooms.
	var others: Array[RoomPiece] = []
	for r: RoomPiece in w.rooms.values():
		if r == start or not r.puzzle:
			continue
		if ["School", "Predicament", "Static"].has(r.region) or r.has_flag("untrappable"):
			continue
		others.append(r)

	var lantern_room: String = w.start_room if w.start_room != "" else start.id
	w.add_item(_item("lantern", "Lantern", "A small oil lantern.", lantern_room, ["lamp", "lampe"]))

	# Every third chamber gets a chest.
	var chests: Array[ItemData] = []
	for i in others.size():
		if i % 3 == 0:
			var c := _item("chest_" + others[i].id, "Wooden Chest", "A heavy chest with iron fittings.",
					others[i].id, ["chest", "truhe"], false, true)
			w.add_item(c)
			chests.append(c)
			var kinds := LootCatalog.kinds()
			for _j in w.rng.randi_range(0, 2):
				LootCatalog.make(w, kinds[w.rng.randi_range(0, kinds.size() - 1)], c.id)
	if not chests.is_empty():
		var host: ItemData = chests[w.rng.randi_range(0, chests.size() - 1)]
		w.add_item(_item("key", "Brass Key", "A small key.", host.id, ["key", "schlüssel"]))

	# Clothing, equipment and bags from the item catalog: some in chests, some on the floor, plus a
	# wardrobe chest in the first room so there is something to try on right away.
	if w.item_catalog != null:
		var wearable: Array[String] = []
		for k in w.item_catalog.kinds:
			if not ["clothing", "equippable", "wearthing"].has(k) and not Wardrobe.zones_for_kind(w.item_catalog, k).is_empty():
				wearable.append(k)
		wearable.sort()
		if not wearable.is_empty():
			for c in chests:
				if w.rng.randi_range(0, 1) == 0:
					w.item_catalog.make_item(w, wearable[w.rng.randi_range(0, wearable.size() - 1)], c.id)
			for r in others:
				if w.rng.randi_range(1, 6) == 1:
					w.item_catalog.make_item(w, wearable[w.rng.randi_range(0, wearable.size() - 1)], r.id)
			var wardrobe := _item("starter_chest", "Wardrobe Chest", "A sturdy chest holding some clothes and a sword.",
					lantern_room, ["chest", "wardrobe"], false, true)
			w.add_item(wardrobe)
			for kind_name in ["shirt", "jacket", "jeans", "sneakers", "sword"]:
				if w.item_catalog.has_kind(kind_name):
					w.item_catalog.make_item(w, kind_name, wardrobe.id)

	# Distribute traps (Deploying, "set up <region> traps rules").
	TrapSystem.setup_all(w, TrapCatalog.all())
