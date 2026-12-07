extends SceneTree
## Balance bot: plays many games automatically with a simple policy and reports how long the
## player survives and what hurts most. Run from the project folder:
##
##   godot --headless --path . -s res://tests/balance_bot.gd -- games=200 turns=600 seed=1
##
## Options (key=value, after the "--"):
##   games=N      number of games (default 100)
##   turns=N      turn cap per game (default 600)
##   seed=N       first seed; game i uses seed+i (default 1)
##   maxhp=N      starting and maximum health (default: the game's value)
##   kit=a,b,c    item kinds the player starts with, e.g. kit="shirt,jeans,sneakers" or
##                kit="chainmail top,boots,sword" (the bot wears what it can)
##   caution=P    flee/heal thresholds as a percentage of max health (default 40)
##
## The bot: heals when hurt, cures poison, fights hostile monsters in its room (flees when low),
## picks up and opens everything, wears what it can, explores unvisited rooms (stairs included)
## and uses portals once its region is explored. It does not avoid traps; it does not know about them.
## Output: a text report, plus user://balance_report.json (path printed at the end).

var msgs: Array[String] = []
var catalog: ItemCatalog
var trap_texts := {}
var hit_rx := RegEx.new()
var miss_rx := RegEx.new()
var heal_rx := RegEx.new()
var portal_words := {"Dungeon": "dungeon", "Hotel": "hotel", "Mansion": "mansion", "School": "school", "Predicament": "extra"}


func _initialize() -> void:
	var opts := parse_args()
	var games := int(opts.get("games", 100))
	var max_turns := int(opts.get("turns", 600))
	var seed0 := int(opts.get("seed", 1))
	var maxhp := int(opts.get("maxhp", 0))
	var caution := int(opts.get("caution", 40))
	var kit: Array[String] = []
	for k in str(opts.get("kit", "")).split(",", false):
		kit.append(k.strip_edges())

	catalog = ItemCatalog.load_all()
	for d in TrapCatalog.all():
		trap_texts[d.effect_text] = d
	hit_rx.compile("(.+?) hits you! \\(-(\\d+)\\)")
	miss_rx.compile("(.+?) misses you\\.")
	heal_rx.compile("\\(\\+(\\d+) HP")

	var results: Array[Dictionary] = []
	for g in games:
		var r := play_game(seed0 + g, max_turns, maxhp, kit, caution)
		if not r.is_empty():
			results.append(r)
	report(results, games, max_turns, kit, maxhp, caution)
	quit()


func parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var parts := a.split("=", true, 1)
		if parts.size() == 2:
			out[parts[0]] = parts[1]
	return out


# --------------------------------------------------------------------- one game

func play_game(seed_value: int, max_turns: int, maxhp: int, kit: Array[String], caution: int) -> Dictionary:
	var w := GameWorld.new()
	w.rng.seed = seed_value
	var ub := UniverseBuilder.new()
	if not ub.build(w.rng):
		return {}
	w.region_name = "Dungeon"
	w.setup(ub.pieces, "Dungeon12")
	w.start_room = "Dungeon12"
	w.apply_links(ub.links)
	w.setup_portals(ub.portals)
	w.item_catalog = catalog
	DefaultRules.register(w)
	w.monster_templates = DemoContent.monster_templates()
	MonsterSystem.register(w)
	TrapSystem.register(w)
	Wardrobe.register(w)
	DemoContent.populate(w)
	DemoContent.spawn_monsters(w)
	if maxhp > 0:
		w.hp = maxhp
		w.max_hp = maxhp
	w.message.connect(func(t: String): msgs.append(t))
	for k in kit:
		if catalog.make_item(w, k, "player") == null:
			push_warning("balance bot: unknown kit kind '%s'" % k)

	var st := {
		"seed": seed_value, "turns": 0, "died": false, "cause": "", "region": "", "kills": 0, "rooms": 0,
		"regions": 0, "dmg_monster": {}, "dmg_trap": {}, "dmg_poison": 0, "hits": {}, "misses": {},
		"traps": {}, "healed": 0, "items": 0, "first_damage": -1, "notices": 0, "steals": 0, "defense": 0,
	}
	var tried_wear := {}
	var last_cause := ""
	var iters := 0
	while w.turn < max_turns and not w.game_over and iters < max_turns * 6:
		iters += 1
		var hp_before := w.hp
		msgs.clear()
		bot_step(w, st, tried_wear, caution)
		var cause := attribute(st, msgs)
		if cause != "":
			last_cause = cause
		if w.hp < hp_before and int(st["first_damage"]) < 0:
			st["first_damage"] = w.turn

	st["turns"] = w.turn
	st["died"] = w.hp <= 0
	st["cause"] = last_cause if w.hp <= 0 else ""
	st["region"] = w.current_room().region if w.hp <= 0 else ""
	st["kills"] = w.defeated_count
	st["defense"] = Wardrobe.defense(w)
	var seen_regions := {}
	for r: RoomPiece in w.rooms.values():
		if r.visited:
			st["rooms"] += 1
			seen_regions[r.region] = true
	st["regions"] = seen_regions.size()
	return st


# --------------------------------------------------------------------- the bot

func carried(w: GameWorld) -> Array[ItemData]:
	return w.items_at("player")


func foes_here(w: GameWorld) -> Array[MonsterInstance]:
	var out: Array[MonsterInstance] = []
	for m in w.monsters:
		if m.alive and m.interested and m.hostile and m.location == w.player_room:
			out.append(m)
	return out


func best_heal(w: GameWorld) -> ItemData:
	var best: ItemData = null
	for it in carried(w):
		if it.heal > 0 and (best == null or it.heal > best.heal):
			best = it
	return best


func bot_step(w: GameWorld, st: Dictionary, tried_wear: Dictionary, caution: int) -> void:
	var low := w.hp * 100 <= w.max_hp * caution
	var hurt := w.hp * 100 <= w.max_hp * 70

	# 1. cure poison
	if w.poison > 0:
		for it in carried(w):
			if it.cures == "poison":
				w.try_action("use", it)
				return

	var foes := foes_here(w)
	var heal := best_heal(w)

	# 2. fight or flight
	if not foes.is_empty():
		if low and heal != null:
			w.try_action("use", heal)
			return
		if low:
			w.try_action("flee")
			return
		var target: MonsterInstance = foes[0]
		for f in foes:
			if f.health < target.health:
				target = f
		w.try_action("attack", target)
		return

	# 3. heal when hurt and safe
	if hurt and heal != null:
		w.try_action("use", heal)
		return

	# 4. pick up and open things
	if pick_up_or_open(w, st):
		return

	# 5. wear what can be worn
	for it in carried(w):
		if it.kind != "" and not it.worn and not tried_wear.has(it.id) and Wardrobe.is_wearable(w, it):
			tried_wear[it.id] = true
			w.try_action("wear", it)
			return

	# 6. explore
	var d := explore_dir(w)
	if d != 0:
		w.try_action("go", null, d)
		return
	if use_portal_or_walk_to_it(w):
		return
	var dirs: Array[int] = []
	for dd in Dirs.ALL:
		if w.current_room().exits.has(dd):
			dirs.append(dd)
	if dirs.is_empty():
		w.try_action("wait")
	else:
		w.try_action("go", null, dirs[w.rng.randi_range(0, dirs.size() - 1)])


func pick_up_or_open(w: GameWorld, st: Dictionary) -> bool:
	for it in w.items_at(w.player_room):
		if it is MonsterInstance or it is TrapInstance:
			continue
		if it.is_container:
			if not it.is_open:
				w.try_action("open", it)
				return true
			for inner in w.items_at(it.id):
				w.try_action("take", inner)
				st["items"] += 1
				return true
		elif it.portable and it.listed:
			w.try_action("take", it)
			st["items"] += 1
			return true
	return false


## First step towards the nearest room that has not been visited (stairs included).
func explore_dir(w: GameWorld) -> int:
	return route_first_step(w, "")


## target = "" means "nearest unvisited room"; otherwise the first step towards that room ID.
func route_first_step(w: GameWorld, target: String) -> int:
	var start := w.player_room
	var first := {}
	var seen := {start: true}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for d in Dirs.ALL_EXITS:
			if not w.rooms[cur].exits.has(d):
				continue
			var nxt: String = w.rooms[cur].exits[d]
			if seen.has(nxt) or not w.rooms.has(nxt) or w.barrier_in(nxt) != null:
				continue
			seen[nxt] = true
			first[nxt] = first[cur] if cur != start else d
			if (target == "" and not w.rooms[nxt].visited) or (target != "" and nxt == target):
				return first[nxt]
			queue.append(nxt)
	return 0


## Everything reachable is explored: hop to another region through a portal when one is unexplored.
func use_portal_or_walk_to_it(w: GameWorld) -> bool:
	if not w.portal_here().is_empty():
		var opts := w.portal_options()
		for region in opts:
			if not w.rooms[opts[region]["room"]].visited:
				w.try_action("portal", null, 0, null, portal_words.get(region, ""))
				return true
	var region_here := w.current_room().region
	for p in w.portals:
		if p["region"] == region_here and p["room"] != w.player_room:
			var d := route_first_step(w, p["room"])
			if d != 0:
				w.try_action("go", null, d)
				return true
	return false


# ------------------------------------------------------------------- bookkeeping

## Reads the messages of one step and updates the statistics. Returns the cause of the last damage.
func attribute(st: Dictionary, lines: Array[String]) -> String:
	var cause := ""
	for line in lines:
		var plain := line.replace("[color=orange]", "").replace("[/color]", "").replace("[b]", "").replace("[/b]", "")
		if plain.contains("Poison burns"):
			st["dmg_poison"] += 1
			cause = "poison"
		var m := hit_rx.search(line)
		if m != null:
			var mname := m.get_string(1).replace("[color=orange]", "")
			var dmg := int(m.get_string(2))
			st["dmg_monster"][mname] = int(st["dmg_monster"].get(mname, 0)) + dmg
			st["hits"][mname] = int(st["hits"].get(mname, 0)) + 1
			cause = "monster: " + mname
		var miss := miss_rx.search(line)
		if miss != null:
			var n2 := miss.get_string(1).replace("[color=orange]", "")
			st["misses"][n2] = int(st["misses"].get(n2, 0)) + 1
		if plain.contains("notices you"):
			st["notices"] += 1
		if plain.contains("snatches your"):
			st["steals"] += 1
		var heal := heal_rx.search(line)
		if heal != null:
			st["healed"] += int(heal.get_string(1))
		if trap_texts.has(plain):
			var data: TrapData = trap_texts[plain]
			st["traps"][data.id] = int(st["traps"].get(data.id, 0)) + 1
			if data.effect in ["damage", "stun", "poison", "fling"] and data.damage > 0:
				st["dmg_trap"][data.id] = int(st["dmg_trap"].get(data.id, 0)) + data.damage
				cause = "trap: " + data.id
	return cause


# ------------------------------------------------------------------------ report

func percentile(sorted_values: Array, p: float) -> int:
	if sorted_values.is_empty():
		return 0
	var idx := clampi(int(floor(p * (sorted_values.size() - 1))), 0, sorted_values.size() - 1)
	return int(sorted_values[idx])


func add_to(target: Dictionary, source: Dictionary) -> void:
	for k in source:
		target[k] = int(target.get(k, 0)) + int(source[k])


func top_lines(d: Dictionary, per: float, limit := 8) -> Array[String]:
	var keys: Array = d.keys()
	keys.sort_custom(func(a, b): return d[a] > d[b])
	var out: Array[String] = []
	for k in keys.slice(0, limit):
		out.append("    %s %6.2f per game" % [str(k).rpad(26), float(d[k]) * per])
	return out


func report(results: Array[Dictionary], games: int, max_turns: int, kit: Array[String], maxhp: int, caution: int) -> void:
	var n := results.size()
	if n == 0:
		print("No games could be played.")
		return
	var per := 1.0 / float(n)
	var turns: Array = []
	var deaths := 0
	var rooms := 0
	var regions := 0
	var kills := 0
	var healed := 0
	var items := 0
	var notices := 0
	var steals := 0
	var firsts: Array = []
	var dmg_monster := {}
	var dmg_trap := {}
	var dmg_poison := 0
	var hits := {}
	var misses := {}
	var traps := {}
	var causes := {}
	var death_regions := {}
	var defense_sum := 0
	for r in results:
		turns.append(int(r["turns"]))
		if r["died"]:
			deaths += 1
			causes[r["cause"] if r["cause"] != "" else "unknown"] = int(causes.get(r["cause"] if r["cause"] != "" else "unknown", 0)) + 1
			death_regions[r["region"]] = int(death_regions.get(r["region"], 0)) + 1
		rooms += int(r["rooms"])
		regions += int(r["regions"])
		kills += int(r["kills"])
		healed += int(r["healed"])
		items += int(r["items"])
		notices += int(r["notices"])
		steals += int(r["steals"])
		defense_sum += int(r["defense"])
		if int(r["first_damage"]) >= 0:
			firsts.append(int(r["first_damage"]))
		dmg_poison += int(r["dmg_poison"])
		add_to(dmg_monster, r["dmg_monster"])
		add_to(dmg_trap, r["dmg_trap"])
		add_to(hits, r["hits"])
		add_to(misses, r["misses"])
		add_to(traps, r["traps"])
	turns.sort()
	firsts.sort()
	var mean_turns := 0.0
	for t in turns:
		mean_turns += float(t)
	mean_turns /= float(n)
	var total_monster := 0
	for k in dmg_monster:
		total_monster += int(dmg_monster[k])
	var total_trap := 0
	for k in dmg_trap:
		total_trap += int(dmg_trap[k])
	var total := total_monster + total_trap + dmg_poison

	var lines: Array[String] = []
	lines.append("")
	lines.append("==== Balance report: %d games, turn cap %d, max HP %s, kit [%s], caution %d%% ====" % [
		n, max_turns, str(maxhp) if maxhp > 0 else "default", ", ".join(kit), caution])
	lines.append("Deaths: %d (%.1f%%), survived to the turn cap: %d" % [deaths, 100.0 * deaths / n, n - deaths])
	lines.append("Survival in turns: median %d, mean %.0f, p10 %d, p90 %d" % [
		percentile(turns, 0.5), mean_turns, percentile(turns, 0.1), percentile(turns, 0.9)])
	lines.append("First damage after: median %d turns" % percentile(firsts, 0.5))
	lines.append("Per game: rooms visited %.1f, regions visited %.2f, kills %.2f, items picked up %.1f, HP healed %.1f, monsters noticed you %.1f times, thefts %.2f" % [
		rooms * per, regions * per, kills * per, items * per, healed * per, notices * per, steals * per])
	lines.append("Average defense at the end: %.2f" % (defense_sum * per))
	lines.append("Damage taken per game: %.2f (monsters %.0f%%, traps %.0f%%, poison %.0f%%)" % [
		total * per, 100.0 * total_monster / maxf(1.0, total), 100.0 * total_trap / maxf(1.0, total), 100.0 * dmg_poison / maxf(1.0, total)])
	lines.append("  by monster:")
	lines.append_array(top_lines(dmg_monster, per))
	lines.append("  monster hit rates (hits / attacks):")
	var names: Array = hits.keys()
	for k in misses:
		if not names.has(k):
			names.append(k)
	for k in names:
		var h := int(hits.get(k, 0))
		var m := int(misses.get(k, 0))
		lines.append("    %s %5.1f%% of %d attacks" % [str(k).rpad(26), 100.0 * h / maxf(1.0, float(h + m)), h + m])
	lines.append("  by trap (damage / triggers per game):")
	var trap_keys: Array = traps.keys()
	trap_keys.sort_custom(func(a, b): return int(traps[a]) > int(traps[b]))
	for k in trap_keys:
		lines.append("    %s dmg %5.2f, triggered %5.2f times" % [str(k).rpad(26), int(dmg_trap.get(k, 0)) * per, int(traps[k]) * per])
	lines.append("Deaths by cause:")
	var cause_keys: Array = causes.keys()
	cause_keys.sort_custom(func(a, b): return int(causes[a]) > int(causes[b]))
	for k in cause_keys:
		lines.append("    %s %4d (%.0f%% of deaths)" % [str(k).rpad(26), int(causes[k]), 100.0 * int(causes[k]) / maxf(1.0, float(deaths))])
	lines.append("Deaths by region:")
	for k in death_regions:
		lines.append("    %s %4d" % [str(k).rpad(26), int(death_regions[k])])

	lines.append("Observations (rules of thumb, adjust to taste):")
	var median := percentile(turns, 0.5)
	if deaths * 100 >= n * 90 and median < 100:
		lines.append("  - Very deadly: most games end before turn 100. Consider more max HP, less monster damage or fewer early monsters.")
	elif deaths * 100 <= n * 10:
		lines.append("  - Very forgiving: almost nobody dies within the cap. Consider stronger monsters or fewer healing items.")
	else:
		lines.append("  - Death rate and survival time are in a moderate range.")
	if total > 0 and total_monster * 100 > total * 75:
		lines.append("  - Monsters cause over 75% of all damage; traps barely matter.")
	if total > 0 and total_trap * 100 > total * 50:
		lines.append("  - Traps cause over half of all damage; consider lowering trap damage or counts.")
	for k in hits:
		var h2 := int(hits[k])
		var m2 := int(misses.get(k, 0))
		if h2 + m2 > 20 and float(h2) / float(h2 + m2) > 0.8:
			lines.append("  - %s hits more than 80%% of the time." % k)
	lines.append("")
	for line in lines:
		print(line)

	var path := "user://balance_report.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"games": n, "results": results}, "\t"))
		print("Raw results: %s" % ProjectSettings.globalize_path(path))
