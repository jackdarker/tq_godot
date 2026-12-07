class_name MonsterSystem
extends RefCounted
## Neutral core of the monster framework (Compute Monsters, Motion,
## Perception, Set Up Monsters). All content-specific
## interactions are left out; hooks are provided instead (rulebooks, danger_sources).
##
## Per turn (rule "compute monsters"):
##   1. Simulated are monsters that are interested, stand in the player's room
##      or live in the player's region ("simulated"/"regional").
##   2. Random order. Sleepers wait, everyone else gets a turn:
##        perception -> (frightened: flee | interested: attack or chase
##        | otherwise: wander). Whoever just became alert does not act this turn.
##   3. Chasers lose interest at 1:15 per turn ("chase boredom").

const WANDER_CHANCE := 45     ## % per turn (original: random number 1-100 > 55)
const SEEK_SUCCESS_ROLL := 3  ## roll 0..3, success if > 0 (75 %)
const CHASE_BOREDOM := 15     ## 1 in 15 per turn
const FLEE_CHANCE := 60       ## % (original: > 40)
const HIT_CHANCE := 60        ## % hit chance of monsters (own assumption)
const PLAYER_HIT_CHANCE := 80 ## % hit chance of the player (own assumption)
const START_DIFFICULTY := {"Hotel": 11, "Mansion": 10, "Woods": 8, "Dungeon": 6}


static func register(w: GameWorld) -> void:
	w.turn_rules.add("compute monsters", _every_turn, 60)   # before "barriers raising"
	w.danger_sources.append(dangerous_count)

	w.rb("check", "attack").add("needs noun", DefaultRules._needs_noun, 10)
	w.rb("check", "attack").add("attackable", _attack_check, 0)
	w.rb("carry_out", "attack").add("attack", _attack_carry)
	w.rb("carry_out", "flee").add("flee", _flee_carry)


# ---------------------------------------------------------------- Turn loop

static func _every_turn(ctx: Dictionary) -> bool:
	compute(ctx["world"])
	return false


static func compute(w: GameWorld) -> void:
	var player_region := w.current_room().region
	var list: Array[MonsterInstance] = []
	for m in w.monsters:
		m.moved = false
		m.seeked = false
		if m.alive and _simulated(w, m, player_region):
			list.append(m)
	_shuffle(list, w.rng)
	for m in list:
		if m.alive:
			m.time_alive += 1
			_monster_turn(w, m)
	for m in w.monsters.duplicate():
		if not m.alive:
			w.remove_monster(m)


static func _simulated(w: GameWorld, m: MonsterInstance, player_region: String) -> bool:
	return m.interested or m.location == w.player_room or w.rooms[m.location].region == player_region


static func _monster_turn(w: GameWorld, m: MonsterInstance) -> void:
	if m.sleep > 0:                      # sleepers do nothing
		m.sleep -= 1
		return
	if m.boredom > 0:
		m.boredom -= 1
	var was_interested := m.interested
	_perceive(w, m)
	if m.interested and not was_interested:
		return                           # just became alert: no further action this turn
	if m.data.regen > 0 and not m.interested:
		m.health = mini(m.max_health(w.combat_speed), m.health + m.data.regen)
	var here := m.location == w.player_room
	if m.scared > 0:
		m.scared -= 1
		_flee(w, m)
		if m.scared <= 0:
			m.interested = false
	elif m.interested:
		if here:
			_attack(w, m)
		elif m.hostile and not m.data.stationary:
			for _i in maxi(1, m.data.speed):       # fast monsters move several times
				if m.location != w.player_room:
					_seek(w, m)
			if m.location != w.player_room:
				_chase_boredom(w, m)
		elif m.data.stationary:
			m.interested = false                   # it stays at its post
	else:
		for _i in maxi(1, m.data.speed):
			_wander(w, m)


# ------------------------------------------------------------- Perception

static func notice_chance(w: GameWorld) -> int:
	return clampi(100 - w.player_stealth * 20, 10, 100)


## "check perception": only monsters in the player's room with boredom <= 0 pay attention.
static func _perceive(w: GameWorld, m: MonsterInstance) -> void:
	if m.interested or not m.hostile or m.location != w.player_room or m.boredom > 0:
		return
	if w.rng.randi_range(1, 100) <= notice_chance(w):
		m.interested = true
		w.say("[color=orange]%s notices you![/color]" % _cap(m.nom()))
	else:
		m.boredom = 3
		if w.player_stealth > 0:
			w.say("%s doesn't notice you." % _cap(m.nom()))


# ----------------------------------------------------------------- Movement

## "compute room leaving": random exit, only with 45 % chance, never into
## boss rooms and never through barriers.
static func _wander(w: GameWorld, m: MonsterInstance) -> void:
	if m.data.stationary:
		return
	var d := _random_compass_exit(w, m)
	if d == 0 or w.rng.randi_range(1, 100) <= 100 - WANDER_CHANCE:
		return
	if _can_step(w, m.location, d):
		_move(w, m, d)


## "check forced seeking": shortest path to the player within the region, 75 % success.
static func _seek(w: GameWorld, m: MonsterInstance) -> void:
	if w.current_room().region != w.rooms[m.location].region:
		m.interested = false             # "non-regional seeking": give up
		return
	if w.current_room().has_flag("bossed"):
		return
	var d := best_route(w, m.location, w.player_room)
	if d != 0 and w.rng.randi_range(0, SEEK_SUCCESS_ROLL) > 0 and _can_step(w, m.location, d):
		_move(w, m, d)
	m.seeked = true


static func _flee(w: GameWorld, m: MonsterInstance) -> void:
	var d := _random_compass_exit(w, m)
	if d == 0 or w.rng.randi_range(1, 100) <= 100 - FLEE_CHANCE:
		return
	var dest: String = w.rooms[m.location].exits[d]
	if dest != w.player_room and _can_step(w, m.location, d):
		_move(w, m, d)


static func _chase_boredom(w: GameWorld, m: MonsterInstance) -> void:
	if w.rng.randi_range(1, CHASE_BOREDOM) == 1:
		m.interested = false
		w.say("You sense that %s has lost interest in you." % m.nom())


static func _random_compass_exit(w: GameWorld, m: MonsterInstance) -> int:
	var dirs: Array[int] = []
	for d in Dirs.ALL:               # "N-viable": compass exits only, no stairs
		if w.rooms[m.location].exits.has(d):
			dirs.append(d)
	if dirs.is_empty():
		return 0
	return dirs[w.rng.randi_range(0, dirs.size() - 1)]


static func _can_step(w: GameWorld, from_id: String, d: int) -> bool:
	if not w.rooms[from_id].exits.has(d):
		return false
	var dest: String = w.rooms[from_id].exits[d]
	return not w.rooms[dest].has_flag("bossed") \
			and w.barrier_in(dest) == null and w.barrier_in(from_id) == null


static func _move(w: GameWorld, m: MonsterInstance, d: int) -> void:
	var from_id := m.location
	var to_id: String = w.rooms[from_id].exits[d]
	m.location = to_id
	m.moved = true
	if from_id == w.player_room:
		w.say("%s leaves to the %s." % [_cap(m.nom()), Dirs.label(d)])
	if to_id == w.player_room:
		w.say("%s arrives from the %s." % [_cap(m.nom()), Dirs.label(Dirs.opposite(d))])
		_perceive(w, m)                  # walks into the player


## Number of steps of the shortest path within the region, -1 if unreachable.
static func path_length(w: GameWorld, from_id: String, to_id: String) -> int:
	if from_id == to_id:
		return 0
	var region: String = w.rooms[from_id].region
	var dist := {from_id: 0}
	var queue: Array[String] = [from_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for d in Dirs.ALL:
			if not w.rooms[cur].exits.has(d):
				continue
			var nxt: String = w.rooms[cur].exits[d]
			if dist.has(nxt) or w.rooms[nxt].region != region:
				continue
			dist[nxt] = dist[cur] + 1
			if nxt == to_id:
				return dist[nxt]
			queue.append(nxt)
	return -1


## First direction of the shortest path (breadth-first search over compass exits, same region).
static func best_route(w: GameWorld, from_id: String, to_id: String) -> int:
	if from_id == to_id:
		return 0
	var region: String = w.rooms[from_id].region
	var first := {}                      # room ID -> first direction
	var queue: Array[String] = [from_id]
	var seen := {from_id: true}
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for d in Dirs.ALL:
			if not w.rooms[cur].exits.has(d):
				continue
			var nxt: String = w.rooms[cur].exits[d]
			if seen.has(nxt) or w.rooms[nxt].region != region:
				continue
			seen[nxt] = true
			first[nxt] = first[cur] if cur != from_id else d
			if nxt == to_id:
				return first[nxt]
			queue.append(nxt)
	return 0


# --------------------------------------------------------------------- Combat

static func _attack(w: GameWorld, m: MonsterInstance) -> void:
	if not m.hostile:
		return
	if w.rng.randi_range(1, 100) <= HIT_CHANCE:
		if m.data.steals and _steal(w, m):
			return
		var dmg := maxi(1, int(m.difficulty / 3.0) + w.rng.randi_range(0, 2)) + m.data.power
		dmg = maxi(1, dmg - Wardrobe.defense(w))
		w.hp -= dmg
		w.say("[color=orange]%s hits you! (-%d)[/color]" % [_cap(m.nom()), dmg])
	else:
		w.say("%s misses you." % _cap(m.nom()))


## Thief: takes a random carried item (it keeps it until defeated) and runs away.
static func _steal(w: GameWorld, m: MonsterInstance) -> bool:
	var carried: Array[ItemData] = []
	for it in w.items_at("player"):
		if not it.worn:               # worn items cannot be snatched
			carried.append(it)
	if carried.is_empty():
		return false
	var it: ItemData = carried[w.rng.randi_range(0, carried.size() - 1)]
	it.location = m.id
	m.scared = 8
	m.interested = false
	w.say("[color=orange]%s snatches your %s and bolts![/color]" % [_cap(m.nom()), it.display_name.to_lower()])
	return true


static func _attack_check(ctx: Dictionary) -> bool:
	if not (ctx["noun"] is MonsterInstance):
		ctx["world"].say("You can't attack that.")
		ctx["free"] = true
		return true
	return false


static func _attack_carry(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var m: MonsterInstance = ctx["noun"]
	m.sleep = 0                          # attacks wake it up
	if w.rng.randi_range(1, 100) <= PLAYER_HIT_CHANCE:
		var dmg := maxi(1, 4 + w.rng.randi_range(0, 4) - int(m.difficulty / 4.0) - m.data.armor + Wardrobe.attack_bonus(w))
		m.health -= dmg
		if m.health <= 0:
			m.alive = false
			w.defeated_count += 1
			w.say("[b]%s is defeated![/b]" % _cap(m.nom()))
			_on_defeated(w, m)
			return false
		w.say("You hit %s. (-%d)" % [m.acc(), dmg])
		var ratio := float(m.health) / float(maxi(1, m.max_health(w.combat_speed)))
		if m.data.flee_below > 0.0 and ratio < m.data.flee_below and m.scared <= 0:
			m.scared = 6
			m.interested = false
			w.say("%s turns to flee!" % _cap(m.nom()))
			return false
	else:
		w.say("You miss %s." % m.acc())
	if m.hostile and not m.interested:
		m.interested = true
	return false


## Drops loot and returns stolen items to the floor.
static func _on_defeated(w: GameWorld, m: MonsterInstance) -> void:
	var drops: Array[String] = []
	for kind in m.data.loot:
		var it := LootCatalog.make(w, kind, m.location)
		if it != null:
			drops.append(it.display_name)
	for it in w.items_at(m.id):          # stolen goods
		it.location = m.location
		drops.append(it.display_name)
	if not drops.is_empty():
		w.say("It drops: %s." % ", ".join(drops))


## "flee": the chance drops with the difficulty of the pursuers (original: higher
## difficulty makes fleeing harder).
static func _flee_carry(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var worst := 0
	var any := false
	for m in w.monsters:
		if m.alive and m.interested and m.hostile and m.location == w.player_room:
			any = true
			worst = maxi(worst, m.difficulty)
	if not any:
		w.say("There is nothing here to flee from.")
		ctx["free"] = true
		return false
	var room := w.current_room()
	var dirs: Array[int] = []
	for d in Dirs.ALL:
		if room.exits.has(d) and w.barrier_in(room.exits[d]) == null and w.barrier_in(room.id) == null:
			dirs.append(d)
	if dirs.is_empty() or w.rng.randi_range(1, 100) > clampi(70 - worst * 3, 15, 90):
		w.say("You can't get away!")
		return false
	var d: int = dirs[w.rng.randi_range(0, dirs.size() - 1)]
	w.say("You flee %s." % Dirs.label(d))
	w.teleport(room.exits[d])
	w.say(w.describe_room())
	return false


# ------------------------------------------------------------ Danger, setup

## For barriers ("dangerous monsters in the location"): alive, actively after
## the player and hostile.
static func dangerous_count(w: GameWorld, room_id: String) -> int:
	var n := 0
	for m in w.monsters:
		if m.alive and m.interested and m.hostile and m.location == room_id:
			n += 1
	return n


static func starting_difficulty(data: MonsterData) -> int:
	if data.raw_difficulty >= 0:
		return data.raw_difficulty
	for region in ["Hotel", "Mansion", "Woods", "Dungeon"]:
		if data.regions.has(region):
			return START_DIFFICULTY[region]
	return 5


## "set up": set difficulty, refill health.
static func create(w: GameWorld, data: MonsterData, room_id: String) -> MonsterInstance:
	var m := MonsterInstance.new()
	w.monster_counter += 1
	m.id = "monster_%d" % w.monster_counter
	m.data = data
	m.display_name = data.display_name
	m.description = data.description
	m.aliases = data.aliases.duplicate()
	m.portable = false
	m.location = room_id
	m.difficulty = starting_difficulty(data)
	m.health = m.max_health(w.combat_speed)
	m.hostile = data.hostile
	m.sleep = w.rng.randi_range(0, data.max_sleep) if data.max_sleep > 0 else 0
	w.add_monster(m)
	return m


## "regionally place": random room of the region, not at the player and not next to it.
static func place_in_region(w: GameWorld, m: MonsterInstance, region: String) -> bool:
	var pool: Array[RoomPiece] = []
	for r: RoomPiece in w.rooms.values():
		if r.region != region or not r.puzzle or r.has_flag("bossed"):
			continue
		if r.id == w.player_room or r.exits.values().has(w.player_room):
			continue
		pool.append(r)
	if pool.is_empty():
		return false
	m.location = pool[w.rng.randi_range(0, pool.size() - 1)].id
	m.interested = false
	m.health = m.max_health(w.combat_speed)
	return true


static func spawn(w: GameWorld, data: MonsterData, region: String) -> MonsterInstance:
	var m := create(w, data, w.player_room)
	if not place_in_region(w, m, region):
		w.remove_monster(m)
		return null
	return m


# ------------------------------------------------------------------ Helpers

static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
