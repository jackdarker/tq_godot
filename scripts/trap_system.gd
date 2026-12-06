class_name TrapSystem
extends RefCounted
## Trap mechanics after Trap Framework, Going.i7x ("Test A Wire Trap", "Test A Pressure Trap")
## and Periodic Effects (reset).
##
## Triggering:
##   CLICK     when opening a container in the room (DefaultRules._open_carry)
##   WIRE      when crossing the trap's exit, after a dexterity roll:
##             R = d(2..INT) + d(2..INT); if the trap is revealed, d10 + memory is added.
##             R > 15 = avoided.
##   PRESSURE  same spot. Known (triggered) plates are avoided safely, otherwise
##             R = d(1..DEX) + d(1..DEX), R > 13 = avoided (the plate is then known).
##   STICKY    when entering the room.
## "Crossing" works in both directions: leaving the room through trap-direction or
## entering it from there ("relevant").
##
## Reset: reset_timer counts down each turn; at 0 the trap is armed again,
## unrevealed, and click containers are closed again.

const WIRE_THRESHOLD := 15
const PRESSURE_THRESHOLD := 13
const TRIPWIRE_MEMORY := 30
const SLIP_CHANCE := 30        ## % per move on wet floor
const CONFUSION_CHANCE := 70   ## % wrong direction under confusion


static func register(w: GameWorld) -> void:
	w.turn_rules.add("trap timers", _every_turn, 70)
	w.rb("check", "go").add("confusion", _confused, 9)
	w.rb("check", "go").add("slippery floor", _slippery, 7)
	w.rb("report", "go").add("flung", _apply_pending, 100)


# ------------------------------------------------------------------ Triggering

## Player leaves from_id in direction dir.
static func on_leave(w: GameWorld, from_id: String, dir: int) -> void:
	_cross_first(w, _crossing(w, from_id, dir))


## Player has entered a room by going in direction dir
## (relevant are traps with the opposite direction as their exit).
static func on_enter(w: GameWorld, room_id: String, dir: int) -> void:
	_cross_first(w, _crossing(w, room_id, Dirs.opposite(dir)))


static func on_arrive_sticky(w: GameWorld, room_id: String) -> void:
	for t in w.traps:
		if t.armed and t.room_id == room_id and t.trigger == TrapData.Trigger.STICKY:
			trigger(w, t)
			return


static func _crossing(w: GameWorld, room_id: String, dir: int) -> Array[TrapInstance]:
	var out: Array[TrapInstance] = []
	for t in w.traps:
		if t.armed and t.room_id == room_id and t.direction == dir \
				and (t.trigger == TrapData.Trigger.WIRE or t.trigger == TrapData.Trigger.PRESSURE):
			out.append(t)
	return out


static func _cross_first(w: GameWorld, list: Array[TrapInstance]) -> void:
	if list.is_empty() or w.hp <= 0:
		return
	var t := list[0]
	if t.trigger == TrapData.Trigger.WIRE:
		var r := w.rng.randi_range(2, maxi(2, w.intelligence)) + w.rng.randi_range(2, maxi(2, w.intelligence))
		if t.revealed:                   # known wire: much easier
			r += w.rng.randi_range(1, 10) + t.memory
		if r > WIRE_THRESHOLD:
			w.say("You nimbly step over a thin wire.")
			return
	else:
		if t.triggered:                  # known, still armed plate
			w.say("You remember the loose plate and carefully step around it.")
			return
		var r := w.rng.randi_range(1, maxi(1, w.dexterity)) + w.rng.randi_range(1, maxi(1, w.dexterity))
		if r > PRESSURE_THRESHOLD:
			w.say("You feel a stone slab give way and pull your foot away with quick reflexes!")
			t.triggered = true           # known from now on
			return
		w.say("You feel a stone slab give way under your foot ...")
	trigger(w, t)


static func trigger(w: GameWorld, t: TrapInstance) -> void:
	if not t.armed:
		return
	w.say("[color=orange]%s[/color]" % t.data.effect_text)
	if t.data.reusable:
		t.memory = TRIPWIRE_MEMORY
	else:
		t.armed = false
		t.expired = true
		t.reset_timer = t.data.reset_turns
	t.triggered = true
	reveal(w, t)
	_apply(w, t)


static func _apply(w: GameWorld, t: TrapInstance) -> void:
	var d := t.data
	match d.effect:
		"damage":
			w.hp -= d.damage
		"stun":
			w.hp -= d.damage
			w.stun += d.stun_turns
		"trip":
			w.stun += maxi(1, d.stun_turns)
		"summon":
			_summon(w, t)
		"fling":
			w.hp -= d.damage
			var dirs: Array[int] = []
			for dd in Dirs.ALL:
				if w.rooms[t.room_id].exits.has(dd):
					dirs.append(dd)
			if not dirs.is_empty():
				w.pending_teleport = w.rooms[t.room_id].exits[dirs[w.rng.randi_range(0, dirs.size() - 1)]]
		"slippery":
			w.room_effects[t.room_id] = {"slippery": d.amount}
		"confuse":
			w.confused = d.amount
		"poison":
			w.hp -= d.damage
			w.poison = maxi(w.poison, d.amount)
		"alarm":
			_alarm(w, t)
		"teleport":
			_teleport_random(w, t)
		"ambush":
			_summon(w, t)


const ALARM_RADIUS := 6        ## rooms within this path length come running


## Wakes every sleeper in the region; hostile monsters within ALARM_RADIUS start hunting.
static func _alarm(w: GameWorld, t: TrapInstance) -> void:
	var region: String = w.rooms[t.room_id].region
	var coming := 0
	for m in w.monsters:
		if not m.alive or w.rooms[m.location].region != region:
			continue
		m.sleep = 0
		if m.hostile and not m.data.stationary:
			var dist := MonsterSystem.path_length(w, m.location, t.room_id)
			if dist >= 0 and dist <= ALARM_RADIUS:
				m.interested = true
				coming += 1
	if coming > 0:
		w.say("You hear growls and hurried footsteps approaching.")


## Rune: pushes the player to a random other room of the same region.
static func _teleport_random(w: GameWorld, t: TrapInstance) -> void:
	var region: String = w.rooms[t.room_id].region
	var pool: Array[String] = []
	for r: RoomPiece in w.rooms.values():
		if r.region == region and r.puzzle and not r.has_flag("bossed") and r.id != t.room_id:
			pool.append(r.id)
	if not pool.is_empty():
		w.pending_teleport = pool[w.rng.randi_range(0, pool.size() - 1)]


static func _summon(w: GameWorld, t: TrapInstance) -> void:
	var region: String = w.rooms[t.room_id].region
	var usable: Array[MonsterData] = []
	for m in w.monster_templates:
		if t.data.monster_id != "":
			if m.id == t.data.monster_id:
				usable.append(m)
		elif m.hostile and m.random_spawn and (m.regions.has(region) or m.regions.has(w.region_name)):
			usable.append(m)
	if usable.is_empty():
		return
	for _i in t.data.amount:
		var tpl := usable[w.rng.randi_range(0, usable.size() - 1)]
		var m := MonsterSystem.create(w, tpl, t.room_id)
		m.interested = true
		m.sleep = 0
		w.say("[b]%s appears out of nowhere![/b]" % m.nom())


# ---------------------------------------------------------- Reveal, reset

static func reveal(w: GameWorld, t: TrapInstance) -> void:
	t.revealed = true
	if not w.items.has(t.id):
		t.location = t.room_id
		t.description = t.examine_line()
		w.add_item(t)


static func unreveal(w: GameWorld, t: TrapInstance) -> void:
	t.revealed = false
	w.items.erase(t.id)


## "compute default reset": armed again, unrevealed, close containers.
static func reset(w: GameWorld, t: TrapInstance) -> void:
	t.armed = true
	t.expired = false
	t.reset_timer = 0
	if t.trigger != TrapData.Trigger.PRESSURE:
		t.triggered = false              # known pressure plates stay known
	unreveal(w, t)
	if t.trigger == TrapData.Trigger.CLICK:
		for c in w.containers_in(t.room_id):
			c.is_open = false


static func _every_turn(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	for t in w.traps:
		if t.memory > 0:
			t.memory -= 1
		if t.reset_timer > 0:
			if t.reset_timer <= 1:
				reset(w, t)
			else:
				t.reset_timer -= 1
	for room_id in w.room_effects.keys():
		var eff: Dictionary = w.room_effects[room_id]
		if eff.get("slippery", 0) > 0:
			eff["slippery"] -= 1
			if eff["slippery"] <= 0:
				eff.erase("slippery")
				if room_id == w.player_room:
					w.say("The floor is dry again.")
		if eff.is_empty():
			w.room_effects.erase(room_id)
	if w.confused > 0:
		w.confused -= 1
		if w.confused == 0:
			w.say("Your head clears.")
	if w.poison > 0:
		w.poison -= 1
		w.hp -= 1
		w.say("[color=orange]Poison burns in your veins. (-1)[/color]")
		if w.poison == 0:
			w.say("The poison has run its course.")
	return false


# ------------------------------------------------------------- Movement rules

static func _confused(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.confused > 0 and w.rng.randi_range(1, 100) <= CONFUSION_CHANCE:
		var dirs: Array[int] = []
		for d in Dirs.ALL:
			if w.current_room().exits.has(d):
				dirs.append(d)
		if not dirs.is_empty():
			var d: int = dirs[w.rng.randi_range(0, dirs.size() - 1)]
			if d != ctx["dir"]:
				w.say("Everything spins, and you stumble %s!" % Dirs.label(d))
				ctx["dir"] = d
	return false


static func _slippery(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.room_effects.get(w.player_room, {}).get("slippery", 0) > 0 \
			and w.rng.randi_range(1, 100) <= SLIP_CHANCE:
		w.say("You slip on the wet floor!")
		w.stun += 1
		ctx["cost"] = true
		return true
	return false


## Catapult trap: the player lands in a neighbouring room.
static func _apply_pending(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.pending_teleport == "":
		return false
	w.teleport(w.pending_teleport)
	w.pending_teleport = ""
	w.say(w.describe_room())
	return true                          # replaces the normal room description


# ---------------------------------------------------------------- Setup

## "set up <region> traps rules": distribute the number provided in the catalog per region.
static func setup_all(w: GameWorld, catalog: Array[TrapData]) -> void:
	var regions := {}
	for r: RoomPiece in w.rooms.values():
		if r.puzzle and not ["School", "Predicament", "Static"].has(r.region):
			regions[r.region] = true
	for region in regions:
		var key: String = region if region != "" else w.region_name
		for data in catalog:
			for _i in int(data.spawn_counts.get(key, 0)):
				_deploy_somewhere(w, data, region)


static func _deploy_somewhere(w: GameWorld, data: TrapData, region: String) -> void:
	if data.pool_size > 0 and _count_of(w, data) >= data.pool_size:
		return
	var untrapped: Array[RoomPiece] = []
	var anyroom: Array[RoomPiece] = []
	for r: RoomPiece in w.rooms.values():
		if r.region != region or not r.puzzle or r.has_flag("untrappable") or r.has_flag("bossed"):
			continue
		if r.id == w.start_room or r.id == w.player_room or _has_kind(w, r.id, data.id):
			continue
		anyroom.append(r)
		if not _is_trapped(w, r.id):
			untrapped.append(r)
	for pool in [untrapped, anyroom]:     # unoccupied rooms first ("untrapped"), then any
		var tries := 0
		while not pool.is_empty() and tries < 12:
			tries += 1
			var room: RoomPiece = pool[w.rng.randi_range(0, pool.size() - 1)]
			if TrapDeployer.deploy(w, data, room) != null:
				return


static func _count_of(w: GameWorld, data: TrapData) -> int:
	var n := 0
	for t in w.traps:
		if t.data.id == data.id:
			n += 1
	return n


static func _has_kind(w: GameWorld, room_id: String, kind_id: String) -> bool:
	for t in w.traps:
		if t.room_id == room_id and t.data.id == kind_id:
			return true
	return false


static func _is_trapped(w: GameWorld, room_id: String) -> bool:
	for t in w.traps:
		if t.room_id == room_id:
			return true
	return false
